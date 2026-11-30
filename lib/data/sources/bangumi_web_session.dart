import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../core/errors.dart';
import '../../core/system_proxy.dart';
import '../models/anime_ref.dart';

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
  BangumiWebSession({HttpClient? client})
    : _client = client ?? SystemProxy.createHttpClient() {
    _client.connectionTimeout = const Duration(seconds: 25);
  }

  static const String _base = 'https://bgm.tv';
  static const String _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36';

  HttpClient _client;
  final Map<String, String> _cookies = {};
  final Map<String, _CollectionCache> _collectionCache = {};
  static const Duration _cacheTtl = Duration(minutes: 10);
  String? _username;
  String? _pendingFormhash;

  String? get username => _username;

  bool get isLoggedIn =>
      _cookies.containsKey('chii_auth') && _cookies['chii_auth']!.isNotEmpty;

  Map<String, String> get cookieSnapshot => Map.unmodifiable(_cookies);

  void restore({required Map<String, String> cookies, String? username}) {
    _cookies
      ..clear()
      ..addAll(cookies);
    _collectionCache.clear();
    _username = username;
  }

  void clear() {
    _cookies.clear();
    _collectionCache.clear();
    _username = null;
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
      _collectionCache.clear();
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
      if (reachedEnd) break;
      page += pages.length;
      await Future<void>.delayed(const Duration(milliseconds: 120));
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
      final request = await _client.openUrl(currentMethod, current);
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
        response = await request.close();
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
        await response.drain<void>();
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
        raw = await response.fold<List<int>>(
          <int>[],
          (buffer, chunk) => buffer..addAll(chunk),
        );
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
