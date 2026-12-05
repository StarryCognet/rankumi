import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../core/errors.dart';
import '../../core/system_proxy.dart';
import '../models/anime_ref.dart';
import '../models/bangumi_client.dart';

/// 登录需要图形验证码时抛出，携带 GIF/PNG 图片字节。
class BangumiCaptchaRequired implements Exception {
  BangumiCaptchaRequired(this.imageBytes);

  final Uint8List imageBytes;
}

/// Bangumi 网页收藏状态 → 页面路径。
class BangumiWebStatus {
  static const wish = 'wish';
  static const collect = 'collect';
  static const doing = 'do';
  static const onHold = 'on_hold';
  static const dropped = 'dropped';

  static const Map<String, String> labels = {
    wish: '想看',
    collect: '看过',
    doing: '在看',
    onHold: '搁置',
    dropped: '抛弃',
  };

  static const List<String> all = [wish, collect, doing, onHold, dropped];

  /// 旧版 API 的 type 值 → 网页路径。
  static String fromApiType(int type) => switch (type) {
    1 => wish,
    2 => collect,
    3 => doing,
    4 => onHold,
    5 => dropped,
    _ => collect,
  };
}

/// Bgm.tv 网页会话：邮箱密码登录、cookie 保持、收藏页解析。
///
/// 只保存 cookies，不保存密码。用于「登录后更快导入自己的收藏」；
/// 未登录时仍可使用用户名读取公开收藏。
class BangumiWebSession {
  BangumiWebSession({
    HttpClient? client,
    Uri? baseUri,
    Duration requestTimeout = const Duration(seconds: 20),
  }) : _client = client ?? SystemProxy.createHttpClient(),
       _baseUri = baseUri ?? Uri.parse('https://bgm.tv'),
       _requestTimeout = requestTimeout {
    _client.connectionTimeout = requestTimeout;
  }

  final Uri _baseUri;
  final Duration _requestTimeout;
  String get _base => _baseUri.toString().replaceFirst(RegExp(r'/$'), '');
  static const String _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36';

  HttpClient _client;
  final Map<String, String> _cookies = {};
  final Map<String, _CollectionCache> _collectionCache = {};
  final Map<String, (DateTime, BangumiProfile)> _profileCache = {};
  final Map<String, (DateTime, BangumiWebCollectionPage)> _webPageCache = {};
  final Map<String, (DateTime, BangumiTimelinePage)> _timelineCache = {};
  static const Duration _cacheTtl = Duration(minutes: 10);
  String? _username;
  String? _pendingFormhash;

  static const List<String> subjectTypes = [
    'anime',
    'book',
    'game',
    'music',
    'real',
  ];

  static const Map<String, String> subjectTypeLabels = {
    'anime': '动画',
    'book': '书籍',
    'game': '游戏',
    'music': '音乐',
    'real': '三次元',
  };

  String? get username => _username;

  bool get isLoggedIn =>
      _cookies.containsKey('chii_auth') && _cookies['chii_auth']!.isNotEmpty;

  Map<String, String> get cookieSnapshot => Map.unmodifiable(_cookies);

  void restore({required Map<String, String> cookies, String? username}) {
    _cookies
      ..clear()
      ..addAll(cookies);
    _clearCaches();
    _username = username;
  }

  void clear() {
    _cookies.clear();
    _clearCaches();
    _username = null;
  }

  void _clearCaches() {
    _collectionCache.clear();
    _profileCache.clear();
    _webPageCache.clear();
    _timelineCache.clear();
  }

  /// 代理变化后重建底层 HttpClient。
  void refreshClient() {
    _client.close(force: true);
    _client = SystemProxy.createHttpClient()
      ..connectionTimeout = _requestTimeout;
    _clearCaches();
  }

  // ------------------------------------------------------------------ 登录

  /// 邮箱 + 密码登录；成功后 cookies 里会有 chii_auth。
  /// 密码只在本次请求里使用，不会保存。
  Future<String> login({
    required String email,
    required String password,
    String? captcha,
  }) async {
    final account = email.trim();
    if (account.isEmpty || password.isEmpty) {
      throw AuthException('先填 Bangumi 邮箱和密码。');
    }

    // 首次登录或没有未完成的表单：重新建立会话与 formhash。
    if (_pendingFormhash == null || captcha == null) {
      _cookies.clear();
      _clearCaches();
      _username = null;
      _pendingFormhash = null;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final loginPage = await _request('GET', Uri.parse('$_base/login?$stamp'));
      _pendingFormhash = _parse(doc: loginPage.body)
          .querySelector('input[name="formhash"]')
          ?.attributes['value'];
      if (_pendingFormhash == null || _pendingFormhash!.isEmpty) {
        throw AuthException('拿不到 Bangumi 登录表单，请稍后重试。');
      }
    }

    final response = await _request(
      'POST',
      Uri.parse('$_base/FollowTheRabbit'),
      form: {
        'formhash': _pendingFormhash!,
        'referer': '$_base/',
        'dreferer': '$_base/',
        'email': account,
        'password': password,
        'captcha_challenge_field': captcha ?? '',
        'loginsubmit': '登录',
      },
      referer: '$_base/login',
    );

    if (!isLoggedIn) {
      if (_captchaRequired(response.body)) {
        throw BangumiCaptchaRequired(await fetchCaptcha());
      }
      throw AuthException(
        _loginErrorMessage(response.body) ?? '登录失败：邮箱或密码不正确，或账号需要验证码/两步验证。',
      );
    }

    _pendingFormhash = null;
    final home = await _request('GET', Uri.parse('$_base/'));
    final username = _extractUsername(home.body);
    if (username == null || username.isEmpty) {
      throw AuthException('登录成功，但没读出用户名。请改用「用户名导入」或稍后重试。');
    }
    _username = username;
    return username;
  }

  /// 拉取当前会话的图形验证码（GIF）。
  Future<Uint8List> fetchCaptcha() async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final response = await _request(
      'GET',
      Uri.parse('$_base/signup/captcha?$stamp'),
      binary: true,
      referer: '$_base/login',
    );
    final bytes = response.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw AuthException('拿不到验证码图片，请重试。');
    }
    return bytes;
  }

  static bool _captchaRequired(String html) =>
      html.contains('验证码错误') ||
      html.contains('/signup/captcha') ||
      (html.contains('captcha_challenge_field') &&
          !html.contains('display:none'));

  /// 校验当前 cookies 是否还有效。
  /// true = 有效；false = 已失效；null = 网络等原因无法判断。
  Future<bool?> verify() async {
    if (!isLoggedIn) return false;
    try {
      final response = await _request('GET', Uri.parse('$_base/settings'));
      if (!response.body.contains('class="logout"')) return false;
      _username ??= _extractUsername(response.body);
      return true;
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------- 收藏导入

  /// 拉取收藏；status 为空表示五种状态全部拉一遍。
  Future<List<AnimeRef>> fetchCollections({
    String? status,
    int maxPages = 60,
    bool force = false,
    void Function(int loaded, String? currentStatus)? onProgress,
  }) async {
    if (_username == null || _username!.isEmpty) {
      throw AuthException('先登录 Bangumi，或填写用户名。');
    }
    final key = '${_username!}|${status ?? 'all'}';
    final cached = _collectionCache[key];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.at) < _cacheTtl) {
      return cached.items;
    }

    final statuses = status == null ? BangumiWebStatus.all : [status];
    final result = <AnimeRef>[];
    final seen = <int>{};
    if (statuses.length > 1) {
      // 五种状态并发拉取，首屏明显更快；每页仍按顺序抓。
      final lists = await Future.wait(
        statuses.map(
          (current) =>
              _fetchStatus(current, maxPages, onProgress, batchSize: 1),
        ),
      );
      for (final list in lists) {
        for (final item in list) {
          final id = item.bangumiId;
          if (id != null && !seen.add(id)) continue;
          result.add(item);
        }
      }
    } else {
      final list = await _fetchStatus(
        statuses.first,
        maxPages,
        onProgress,
        batchSize: 3,
      );
      for (final item in list) {
        final id = item.bangumiId;
        if (id != null && !seen.add(id)) continue;
        result.add(item);
      }
    }
    _collectionCache[key] = _CollectionCache(result, DateTime.now());
    return result;
  }

  Future<List<AnimeRef>> _fetchStatus(
    String status,
    int maxPages,
    void Function(int loaded, String? currentStatus)? onProgress, {
    int batchSize = 1,
  }) async {
    final items = <AnimeRef>[];
    var page = 1;
    var reachedLastPage = false;
    while (page <= maxPages) {
      final pages = <int>[
        for (var i = 0; i < batchSize && page + i <= maxPages; i++) page + i,
      ];
      final responses = await Future.wait(
        pages.map(
          (current) => _getWithRetry(
            Uri.parse('$_base/anime/list/$_username/$status?page=$current'),
          ),
        ),
      );
      var reachedEnd = false;
      for (final response in responses) {
        if (response.body.contains('id="loginForm"') ||
            response.body.contains('columnsLogin')) {
          throw AuthException('登录已失效，请重新输入邮箱密码。');
        }
        final pageItems = parseCollectionPage(response.body);
        if (pageItems.isEmpty) {
          reachedEnd = true;
          break;
        }
        items.addAll(pageItems);
        onProgress?.call(items.length, status);
      }
      if (reachedEnd) {
        reachedLastPage = true;
        break;
      }
      page += pages.length;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    if (!reachedLastPage && page > maxPages) {
      throw ApiException('Bangumi 收藏超过当前分页上限，请缩小范围后重试');
    }
    return items;
  }

  Future<_WebResponse> _getWithRetry(Uri uri, {int retries = 2}) async {
    try {
      return await _request('GET', uri);
    } on AuthException {
      rethrow;
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403 || retries <= 0) {
        rethrow;
      }
      // 代理偶尔会掐断 keep-alive 连接：换一个全新的 HttpClient 再试。
      _client.close(force: true);
      _client = SystemProxy.createHttpClient();
      await Future<void>.delayed(
        Duration(milliseconds: 500 + (2 - retries) * 500),
      );
      return _getWithRetry(uri, retries: retries - 1);
    }
  }

  /// 解析 `#browserItemList` 里的收藏条目。公开页面和登录后的私有页面结构一致。
  List<AnimeRef> parseCollectionPage(String html) {
    final document = _parse(doc: html);
    final nodes = document.querySelectorAll('#browserItemList li.item');
    final items = <AnimeRef>[];
    for (final node in nodes) {
      final href = node
          .querySelector('a[href^="/subject/"]')
          ?.attributes['href'];
      final idMatch = RegExp(r'/subject/(\d+)').firstMatch(href ?? '');
      final id = idMatch == null ? null : int.tryParse(idMatch.group(1)!);
      if (id == null) continue;

      final titleLink = node.querySelector('h3 a.l');
      final titleCn = titleLink?.text.trim();
      final original = node.querySelector('h3 small.grey')?.text.trim();
      final cover = node.querySelector('img.cover')?.attributes['src'];
      final info = node.querySelector('p.info.tip')?.text.trim() ?? '';

      final epsMatch = RegExp(r'(\d+)\s*话').firstMatch(info);
      final dateMatch = RegExp(r'(\d{4})年(\d{1,2})月(\d{1,2})日')
          .firstMatch(info);
      final rateClass =
          node
              .querySelector('.starstop-s [class*="stars"]')
              ?.attributes['class'] ??
          '';
      final rateMatch = RegExp(r'stars(\d+)').firstMatch(rateClass);
      final rate = rateMatch == null ? null : int.tryParse(rateMatch.group(1)!);

      items.add(
        AnimeRef(
          bangumiId: id,
          title: original?.isNotEmpty == true ? original! : (titleCn ?? '未知条目'),
          titleCn: titleCn,
          coverUrl: _normalizeUrl(cover),
          collectionRate: rate != null && rate > 0 ? rate : null,
          eps: epsMatch == null ? null : int.tryParse(epsMatch.group(1)!),
          date: dateMatch?.group(0),
          url: '$_base/subject/$id',
          source: 'bangumi',
          aliases: [
            if (titleCn != null && titleCn.isNotEmpty) titleCn,
            if (original != null && original.isNotEmpty) original,
          ],
        ),
      );
    }
    return items;
  }

  // ------------------------------------------------------------ 客户端读取

  /// 当前账号的用户主页（头像、签名、各类型收藏统计）。
  Future<BangumiProfile> fetchProfile({bool force = false}) async {
    final user = _username;
    if (user == null || user.isEmpty) {
      throw AuthException('先登录 Bangumi，或填写用户名。');
    }
    final cached = _profileCache[user];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _cacheTtl) {
      return cached.$2;
    }
    final response = await _getWithRetry(Uri.parse('$_base/user/$user'));
    final profile = parseProfilePage(response.body, fallbackUsername: user);
    _profileCache[user] = (DateTime.now(), profile);
    return profile;
  }

  /// 某一类型 × 某一状态的收藏分页。
  Future<BangumiWebCollectionPage> fetchCollectionPage({
    required String subjectType,
    required String status,
    int page = 1,
    bool force = false,
  }) async {
    final user = _username;
    if (user == null || user.isEmpty) {
      throw AuthException('先登录 Bangumi，或填写用户名。');
    }
    final key = '$user|$subjectType|$status|$page';
    final cached = _webPageCache[key];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _cacheTtl) {
      return cached.$2;
    }
    final uri = Uri.parse('$_base/$subjectType/list/$user/$status')
        .replace(queryParameters: {'page': '$page'});
    final response = await _getWithRetry(uri);
    _ensurePageAccessible(response.body);
    final result = BangumiWebCollectionPage(
      items: parseCollectionPage(response.body),
      page: page,
      pageTotal: parsePageTotal(response.body),
    );
    _webPageCache[key] = (DateTime.now(), result);
    return result;
  }

  /// 自己的时间胶囊；没有用户名时退化为全站时间线。
  Future<BangumiTimelinePage> fetchTimeline({
    int page = 1,
    bool force = false,
  }) async {
    final user = _username;
    final key = '${user ?? 'all'}|$page';
    final cached = _timelineCache[key];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.$1) < _cacheTtl) {
      return cached.$2;
    }
    final uri = user == null || user.isEmpty
        ? Uri.parse('$_base/timeline')
              .replace(queryParameters: {'type': 'all', 'page': '$page'})
        : Uri.parse('$_base/user/$user/timeline')
              .replace(queryParameters: {'page': '$page'});
    final response = await _getWithRetry(uri);
    final items = parseTimelinePage(
      response.body,
      page: page,
      isSelf: user != null && user.isNotEmpty,
    );
    final result = BangumiTimelinePage(
      items: items,
      page: page,
      // 时间线每页 20 条；最后一页不足 20 条即视为结束。
      hasMore: items.length >= 20,
    );
    _timelineCache[key] = (DateTime.now(), result);
    return result;
  }

  /// 解析用户主页（公开页面即可，登录后能读到统计）。
  BangumiProfile parseProfilePage(String html, {String fallbackUsername = ''}) {
    final document = _parse(doc: html);
    final nickname = _cleanText(document.querySelector('.inner .name a')?.text);
    final rawHandle = _cleanText(
      document.querySelector('.inner .name small.grey')?.text,
    );
    final username = rawHandle.startsWith('@')
        ? rawHandle.substring(1)
        : (rawHandle.isNotEmpty ? rawHandle : fallbackUsername);
    final avatar = _styleUrl(
      document.querySelector('.headerAvatar .avatarNeue')?.attributes['style'],
    );
    final bio = _cleanText(document.querySelector('.bio')?.text)
        .replaceAll(RegExp(r'\[bg\].*?\[/bg\]', dotAll: true), '')
        .trim();
    final joined = _cleanText(
      document.querySelector('.network_service .tip')?.text,
    );

    final countsByType = <String, Map<String, int>>{};
    for (final type in subjectTypes) {
      final section = document.querySelector('#$type .horizontalOptions');
      if (section == null) continue;
      final counts = <String, int>{};
      for (final anchor in section.querySelectorAll('li a')) {
        final label = _cleanText(anchor.querySelector('.type')?.text);
        final count = int.tryParse(
          _cleanText(anchor.querySelector('.num')?.text),
        );
        final status = _statusKey(label);
        if (status != null && count != null) counts[status] = count;
      }
      if (counts.isNotEmpty) countsByType[type] = counts;
    }

    var all = const BangumiStats();
    final byType = <String, BangumiStats>{};
    for (final block in document.querySelectorAll(
      '#userStatsContainers .userStatsBlock',
    )) {
      final id = block.id.replaceFirst('userStats_', '');
      final stats = _parseStats(block);
      if (id == 'all') {
        all = stats;
      } else {
        final type = _typeKeyFromStatsId(id);
        if (type != null) byType[type] = stats;
      }
    }
    if (all.isEmpty) {
      final grid = document.querySelector('.gridStats');
      if (grid != null) all = _parseStats(grid);
    }

    return BangumiProfile(
      username: username,
      nickname: nickname.isEmpty
          ? (username.isEmpty ? fallbackUsername : username)
          : nickname,
      avatar: avatar,
      bio: bio,
      joinedAt: joined,
      all: all,
      byType: byType,
      countsByType: countsByType,
    );
  }

  /// 解析时间线页面；`isSelf` 只影响是否尝试读取头像/用户名。
  List<BangumiTimelineItem> parseTimelinePage(
    String html, {
    int page = 1,
    bool isSelf = false,
  }) {
    final document = _parse(doc: html);
    final timeline = document.querySelector('#timeline');
    if (timeline == null) return const [];
    final result = <BangumiTimelineItem>[];
    var date = '';
    for (final node in timeline.children) {
      if (node.localName == 'h4') {
        date = _cleanText(node.text);
        continue;
      }
      if (node.localName != 'ul') continue;
      for (final li in node.children) {
        if (li.localName != 'li' || !li.classes.contains('tml_item')) {
          continue;
        }
        final item = _parseTimelineItem(li, date: date, isSelf: isSelf);
        if (item != null) result.add(item);
      }
    }
    return result;
  }

  /// 收藏页底部分页的「1 / 20」。
  int parsePageTotal(String html) {
    final document = _parse(doc: html);
    final edge = _cleanText(document.querySelector('#multipage .p_edge')?.text);
    final match = RegExp(r'/\s*(\d+)').firstMatch(edge);
    if (match != null) return int.tryParse(match.group(1)!) ?? 1;
    var max = 1;
    for (final node in document.querySelectorAll(
      '#multipage .p, #multipage .p_cur',
    )) {
      final value = int.tryParse(_cleanText(node.text));
      if (value != null && value > max) max = value;
    }
    return max;
  }

  BangumiTimelineItem? _parseTimelineItem(
    Element li, {
    required String date,
    required bool isSelf,
  }) {
    final info =
        li.querySelector('.info_full') ?? li.querySelector('.info') ?? li;
    var subjectId = _subjectIdFrom(info);
    var subjectTitle = _subjectTitleFrom(info);
    if (subjectId == null) {
      final card = li.querySelector('.card');
      if (card != null) {
        subjectId = _subjectIdFrom(card);
        subjectTitle = subjectTitle.isEmpty
            ? _subjectTitleFrom(card)
            : subjectTitle;
      }
    }
    final imageNode =
        li.querySelector('.imgs img') ?? li.querySelector('.card img');
    final avatar = _styleUrl(
      li.querySelector('.avatarNeue')?.attributes['style'],
    );
    final userName = isSelf
        ? ''
        : _cleanText(li.querySelector('.info a[href*="/user/"]')?.text);
    final time = _cleanText(li.querySelector('.titleTip')?.text);
    final source = _cleanText(li.querySelector('.date')?.text)
        .replaceFirst(time, '')
        .replaceAll('·', '')
        .trim();
    final action = _timelineAction(info, userName);
    if (action.isEmpty) return null;
    return BangumiTimelineItem(
      id: li.id.replaceFirst('tml_', ''),
      action: action,
      date: date,
      time: time,
      source: source,
      userName: userName,
      userAvatar: avatar,
      subjectId: subjectId,
      subjectTitle: subjectTitle,
      imageUrl: _normalizeUrl(imageNode?.attributes['src']),
    );
  }

  /// 时间线动作只取卡片以外的文字，避免把封面卡里的简介/评分也塞进来。
  String _timelineAction(Element info, String userName) {
    final buffer = StringBuffer();
    void visit(Node node) {
      if (node is Element) {
        if (node.classes.contains('card') ||
            node.classes.contains('imgs') ||
            node.classes.contains('collectInfo') ||
            node.classes.contains('post_actions') ||
            node.classes.contains('date')) {
          return;
        }
      }
      if (node is Text) {
        buffer.write(node.text);
        return;
      }
      for (final child in node.nodes) {
        visit(child);
      }
    }

    visit(info);
    var action = _cleanText(buffer.toString());
    if (userName.isNotEmpty && action.startsWith(userName)) {
      action = action.substring(userName.length).trim();
    }
    return action;
  }

  int? _subjectIdFrom(Element scope) {
    for (final anchor in scope.querySelectorAll('a[href*="/subject/"]')) {
      final href = anchor.attributes['href'] ?? '';
      if (href.contains('/subject/ep/') &&
          scope.querySelector('.card') != null) {
        continue;
      }
      final match = RegExp(r'/subject/(\d+)').firstMatch(href);
      if (match != null) return int.tryParse(match.group(1)!);
    }
    return null;
  }

  String _subjectTitleFrom(Element scope) {
    for (final anchor in scope.querySelectorAll('a[href*="/subject/"]')) {
      final href = anchor.attributes['href'] ?? '';
      if (href.contains('/subject/ep/') &&
          scope.querySelector('.card') != null) {
        continue;
      }
      final cn = _cleanText(anchor.attributes['data-subject-name-cn']);
      if (cn.isNotEmpty) return cn;
      final text = _cleanText(anchor.text);
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  BangumiStats _parseStats(Element scope) {
    final grid = scope.classes.contains('gridStats')
        ? scope
        : scope.querySelector('.gridStats');
    if (grid == null) return const BangumiStats();
    final nums = grid
        .querySelectorAll('.item .num')
        .map((node) => _cleanText(node.text))
        .toList();
    if (nums.isEmpty) return const BangumiStats();
    return BangumiStats(
      collected: int.tryParse(nums[0]) ?? 0,
      completed: nums.length > 1 ? int.tryParse(nums[1]) ?? 0 : 0,
      completionRate: nums.length > 2 ? nums[2] : '',
      averageScore: nums.length > 3 ? double.tryParse(nums[3]) : null,
      standardDeviation: nums.length > 4 ? nums[4] : null,
      rated: nums.length > 5 ? int.tryParse(nums[5]) ?? 0 : 0,
    );
  }

  static String? _typeKeyFromStatsId(String id) => switch (id) {
    '1' => 'book',
    '2' => 'anime',
    '3' => 'music',
    '4' => 'game',
    '6' => 'real',
    _ => null,
  };

  static String? _statusKey(String label) {
    if (label.isEmpty) return null;
    if (label.contains('想')) return BangumiWebStatus.wish;
    if (label.contains('在')) return BangumiWebStatus.doing;
    if (label.contains('过')) return BangumiWebStatus.collect;
    if (label.contains('搁置')) return BangumiWebStatus.onHold;
    if (label.contains('抛弃')) return BangumiWebStatus.dropped;
    return null;
  }

  static String _cleanText(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _styleUrl(String? style) {
    if (style == null || style.isEmpty) return '';
    final match = RegExp(r'''url\((['"]?)([^'")]+)\1\)''').firstMatch(style);
    return _normalizeUrl(match?.group(2)) ?? '';
  }

  void _ensurePageAccessible(String html) {
    if (html.contains('id="loginForm"') || html.contains('columnsLogin')) {
      throw AuthException('登录已失效，请重新输入邮箱密码。');
    }
  }

  // ------------------------------------------------------------------ HTTP

  Future<_WebResponse> _request(
    String method,
    Uri uri, {
    Map<String, String>? form,
    String? referer,
    bool binary = false,
  }) async {
    var current = uri;
    var currentMethod = method;
    var currentForm = form;

    for (var hop = 0; hop < 8; hop++) {
      final HttpClientRequest request;
      try {
        request = await _client
            .openUrl(currentMethod, current)
            .timeout(_requestTimeout);
      } on TimeoutException {
        throw ApiException('连接 Bangumi 超时，请检查网络后重试。');
      }
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, _webUserAgent);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
      );
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'zh-CN,zh;q=0.9');
      if (referer != null) {
        request.headers.set(HttpHeaders.refererHeader, referer);
      }
      if (_cookies.isNotEmpty) {
        request.headers.set(HttpHeaders.cookieHeader, _cookieHeader);
      }
      if (currentForm != null) {
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        request.write(_encodeForm(currentForm));
      }

      final HttpClientResponse response;
      try {
        response = await request.close().timeout(_requestTimeout);
      } on HandshakeException catch (error) {
        throw ApiException('TLS 握手失败（代理/网络不稳定）：${error.message}');
      } on TlsException catch (error) {
        throw ApiException('TLS 连接失败：${error.message}');
      } on SocketException catch (error) {
        throw ApiException('连接 Bangumi 失败：${error.message}');
      } on HttpException catch (error) {
        throw ApiException('网络连接失败：${error.message}');
      } on TimeoutException {
        throw ApiException('连接 Bangumi 超时，请检查网络后重试。');
      }

      for (final cookie in response.cookies) {
        if (cookie.value.isEmpty) {
          _cookies.remove(cookie.name);
        } else {
          _cookies[cookie.name] = cookie.value;
        }
      }

      final location = response.headers.value(HttpHeaders.locationHeader);
      if (response.isRedirect && location != null && location.isNotEmpty) {
        try {
          await response.drain<void>().timeout(_requestTimeout);
        } on TimeoutException {
          throw ApiException('读取 Bangumi 跳转响应超时，请重试。');
        }
        current = current.resolve(location);
        currentMethod = response.statusCode == 307 || response.statusCode == 308
            ? currentMethod
            : 'GET';
        currentForm = null;
        referer = uri.toString();
        continue;
      }

      final List<int> raw;
      try {
        raw = await response
            .fold<List<int>>(<int>[], (buffer, chunk) => buffer..addAll(chunk))
            .timeout(_requestTimeout);
      } on TimeoutException {
        throw ApiException('读取 Bangumi 响应超时，请检查网络后重试。');
      } on IOException catch (error) {
        throw ApiException('读取 Bangumi 响应失败（连接被中断）：$error');
      }
      if (response.statusCode >= 400) {
        throw ApiException(
          'Bangumi 页面请求失败（HTTP ${response.statusCode}）',
          statusCode: response.statusCode,
          body: binary ? null : utf8.decode(raw, allowMalformed: true),
        );
      }
      return _WebResponse(
        body: binary ? '' : utf8.decode(raw, allowMalformed: true),
        bytes: binary ? Uint8List.fromList(raw) : null,
        uri: current,
      );
    }
    throw ApiException('Bangumi 跳转次数过多，请稍后重试。');
  }

  String get _cookieHeader =>
      _cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

  static String _encodeForm(Map<String, String> form) => form.entries
      .map(
        (entry) =>
            '${Uri.encodeQueryComponent(entry.key)}='
            '${Uri.encodeQueryComponent(entry.value)}',
      )
      .join('&');

  static Document _parse({required String doc}) => html_parser.parse(doc);

  static String? _extractUsername(String html) {
    final document = _parse(doc: html);
    final scopes = <dynamic>[
      document.querySelector('#badger'),
      document.querySelector('.idBadgerNeue'),
      document,
    ];
    for (final scope in scopes) {
      if (scope == null) continue;
      for (final anchor in scope.querySelectorAll('a[href^="/user/"]')) {
        final href = anchor.attributes['href'] as String? ?? '';
        final match = RegExp(r'^/user/([^/?#]+)').firstMatch(href);
        final name = match?.group(1);
        if (name != null &&
            name.isNotEmpty &&
            name != 'login' &&
            name != 'signup' &&
            !name.contains('.')) {
          return name;
        }
      }
    }
    return null;
  }

  static String? _loginErrorMessage(String html) {
    final document = _parse(doc: html);
    for (final selector in [
      '.error',
      '.alert',
      '.error_msg',
      '#loginError',
      '.message',
    ]) {
      final text = document.querySelector(selector)?.text.trim();
      if (text != null && text.isNotEmpty) return text;
    }
    if (html.contains('请求来路不正确') || html.contains('验证字串不符')) {
      return '登录会话已过期，请重试。';
    }
    if (html.contains('验证码')) {
      return '需要验证码，请先在浏览器登录一次 Bangumi 后再试。';
    }
    if (html.contains('尝试次数过多') || html.contains('请稍后再试')) {
      return '尝试次数过多，请稍后再试。';
    }
    return null;
  }

  static String? _normalizeUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('http://')) {
      return raw.replaceFirst('http://', 'https://');
    }
    return raw;
  }
}

class _CollectionCache {
  _CollectionCache(this.items, this.at);

  final List<AnimeRef> items;
  final DateTime at;
}

class _WebResponse {
  const _WebResponse({required this.body, required this.uri, this.bytes});

  final String body;
  final Uint8List? bytes;
  final Uri uri;
}
