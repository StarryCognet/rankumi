import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/http_json.dart';
import '../models/anime_ref.dart';
import '../models/bangumi_client.dart';

/// Bangumi 搜索筛选。字段与 `/v0/search/subjects` 一致。
class BangumiSearchOptions {
  const BangumiSearchOptions({
    this.type = kBangumiAnimeType,
    this.sort = 'match',
    this.yearFrom,
    this.yearTo,
    this.minRating,
    this.tags = const [],
  });

  /// 1 书籍、2 动画、3 音乐、4 游戏、6 三次元。
  final int type;

  /// match 匹配度、heat 热度、rank 排名、score 评分。
  final String sort;

  final int? yearFrom;
  final int? yearTo;
  final double? minRating;
  final List<String> tags;

  String get cacheKey =>
      '$type|$sort|$yearFrom|$yearTo|$minRating|${tags.join(',')}';

  Map<String, dynamic> toFilter() => {
    'type': [type],
    if (tags.isNotEmpty) 'tag': tags,
    if (yearFrom != null || yearTo != null)
      'air_date': [
        if (yearFrom != null) '>=${yearFrom!}-01-01',
        if (yearTo != null) '<${yearTo! + 1}-01-01',
      ],
    if (minRating != null) 'rating': ['>=${minRating!}'],
  };
}

class BangumiApi {
  BangumiApi({JsonHttp? http}) : _http = http ?? JsonHttp();

  JsonHttp _http;
  final Map<String, (DateTime, List<AnimeRef>)> _searchCache = {};
  // `/calendar` 原始响应：今日新番和高分条共用，避免首页打两次接口。
  (DateTime, List<dynamic>)? _calendarRawCache;
  // 今日新番：按星期几缓存，避免首页每次重建都打接口。
  (int, DateTime, List<AnimeRef>)? _calendarCache;
  // 本周高分：从同一份日历里合并去重后按评分排序。
  (DateTime, List<AnimeRef>)? _topRatedCache;
  String? _token;

  /// 代理变化后重建 HTTP 客户端，否则旧 client 仍然走旧代理。
  void refreshClient() {
    _http.close();
    _http = JsonHttp();
    _searchCache.clear();
    _calendarRawCache = null;
    _calendarCache = null;
    _topRatedCache = null;
  }

  Future<List<dynamic>> _calendarDays() async {
    final cached = _calendarRawCache;
    if (cached != null &&
        DateTime.now().difference(cached.$1) <
            const Duration(minutes: 10)) {
      return cached.$2;
    }
    final data = await _http.getJson(
      Uri.parse('$kBangumiApiBase/calendar'),
      headers: _authHeaders,
    );
    final days = data is List ? data : const <dynamic>[];
    _calendarRawCache = (DateTime.now(), days);
    return days;
  }

  void setToken(String? token) => _token = token;

  String? get token => _token;

  bool get hasToken => _token != null && _token!.isNotEmpty;

  Map<String, String>? get _authHeaders =>
      _token == null ? null : {'Authorization': 'Bearer $_token'};

  /// 搜索条目。返回的条目已归一成 AnimeRef。
  Future<List<AnimeRef>> search(
    String keyword, {
    int limit = 20,
    bool force = false,
    BangumiSearchOptions options = const BangumiSearchOptions(),
  }) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return [];
    final cacheKey = '${trimmed.toLowerCase()}|$limit|${options.cacheKey}';
    final cached = _searchCache[cacheKey];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 5)) {
      return cached.$2;
    }
    final uri = Uri.parse('$kBangumiApiBase/v0/search/subjects')
        .replace(queryParameters: {'limit': '$limit'});
    final data = await _http.postJson(
      uri,
      headers: _authHeaders,
      body: {
        'keyword': trimmed,
        'sort': options.sort,
        'filter': options.toFilter(),
      },
    );
    final list = (data is Map<String, dynamic> ? data['data'] : data) as List?;
    if (list == null) return [];
    final result = list
        .whereType<Map<String, dynamic>>()
        .map(_subjectToRef)
        .whereType<AnimeRef>()
        .take(limit)
        .toList();
    _searchCache[cacheKey] = (DateTime.now(), result);
    return result;
  }

  /// 今日新番：从 Bangumi 官方 `/calendar` 取当天的动画条目，按评分从高到低。
  /// 只用于首页展示；接口失败时由调用方直接隐藏这个区块。
  Future<List<AnimeRef>> getCalendar({int? weekday}) async {
    final day = (weekday ?? DateTime.now().weekday).clamp(1, 7);
    final cached = _calendarCache;
    if (cached != null &&
        cached.$1 == day &&
        DateTime.now().difference(cached.$2) < const Duration(minutes: 10)) {
      return cached.$3;
    }
    final days = await _calendarDays();
    final result = <AnimeRef>[];
    var matchedDay = false;
    for (final raw in days) {
      if (raw is! Map) continue;
      final info = raw['weekday'];
      final id = info is Map ? (info['id'] as num?)?.toInt() : null;
      if (id != day) continue;
      matchedDay = true;
      for (final item in (raw['items'] as List?) ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final ref = _calendarItemToRef(item);
        if (ref != null) result.add(ref);
      }
    }
    // 接口结构若发生变化、没有匹配到星期，就退回全部条目，至少别让首页空着。
    if (!matchedDay) {
      for (final raw in days) {
        if (raw is! Map) continue;
        for (final item in (raw['items'] as List?) ?? const []) {
          if (item is! Map<String, dynamic>) continue;
          final ref = _calendarItemToRef(item);
          if (ref != null) result.add(ref);
        }
      }
    }
    result.sort(
      (a, b) => (b.bangumiScore ?? 0).compareTo(a.bangumiScore ?? 0),
    );
    final top = result.take(20).toList();
    _calendarCache = (day, DateTime.now(), top);
    return top;
  }

  /// 本周高分：合并 `/calendar` 一周的条目，去重后按 Bangumi 评分倒序。
  Future<List<AnimeRef>> getCalendarTopRated() async {
    final cached = _topRatedCache;
    if (cached != null &&
        DateTime.now().difference(cached.$1) <
            const Duration(minutes: 10)) {
      return cached.$2;
    }
    final days = await _calendarDays();
    final byId = <int, AnimeRef>{};
    for (final raw in days) {
      if (raw is! Map) continue;
      for (final item in (raw['items'] as List?) ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final ref = _calendarItemToRef(item);
        final id = ref?.bangumiId;
        if (id != null) byId[id] = ref!;
      }
    }
    final result = byId.values.toList()
      ..sort(
        (a, b) => (b.bangumiScore ?? 0).compareTo(a.bangumiScore ?? 0),
      );
    final top = result.take(20).toList();
    _topRatedCache = (DateTime.now(), top);
    return top;
  }

  Future<AnimeRef?> getSubject(int id) async {
    final data = await _http.getJson(
      Uri.parse('$kBangumiApiBase/v0/subjects/$id'),
      headers: _authHeaders,
    );
    if (data is Map<String, dynamic>) return _subjectToRef(data);
    return null;
  }

  /// 条目完整详情：简介、评分、标签、infobox。
  Future<BangumiSubjectDetail?> getSubjectDetail(int id) async {
    final data = await _http.getJson(
      Uri.parse('$kBangumiApiBase/v0/subjects/$id'),
      headers: _authHeaders,
    );
    if (data is! Map<String, dynamic>) return null;
    final rating = data['rating'];
    final images = <String, String>{};
    if (data['images'] is Map) {
      for (final entry in (data['images'] as Map).entries) {
        final value = entry.value;
        if (value is String && value.isNotEmpty) {
          images['${entry.key}'] = value;
        }
      }
    }
    final tags = <BangumiSubjectTag>[];
    for (final raw in (data['tags'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final name = (raw['name'] ?? '').toString();
      if (name.isEmpty) continue;
      tags.add(
        BangumiSubjectTag(
          name: name,
          count: (raw['count'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    final ratingCounts = <int, int>{};
    if (rating is Map && rating['count'] is Map) {
      for (final entry in (rating['count'] as Map).entries) {
        final score = int.tryParse('${entry.key}');
        final count = (entry.value as num?)?.toInt() ?? 0;
        if (score != null && score >= 1 && score <= 10 && count > 0) {
          ratingCounts[score] = count;
        }
      }
    }
    final infobox = <String, String>{};
    for (final raw in (data['infobox'] as List?) ?? const []) {
      if (raw is! Map) continue;
      final key = (raw['key'] ?? '').toString().trim();
      if (key.isEmpty) continue;
      final value = raw['value'];
      final text = value is List
          ? value
                .whereType<Map>()
                .map((item) => (item['v'] ?? '').toString())
                .where((item) => item.isNotEmpty)
                .join(' / ')
          : (value ?? '').toString();
      if (text.trim().isNotEmpty) infobox[key] = text.trim();
    }
    return BangumiSubjectDetail(
      id: (data['id'] as num?)?.toInt() ?? id,
      name: data['name'] as String? ?? '未知条目',
      nameCn: data['name_cn'] as String? ?? '',
      summary: data['summary'] as String? ?? '',
      platform: data['platform'] as String? ?? '',
      date: data['date'] as String? ?? '',
      score: rating is Map ? (rating['score'] as num?)?.toDouble() : null,
      rank: rating is Map ? (rating['rank'] as num?)?.toInt() : null,
      ratingTotal: rating is Map ? (rating['total'] as num?)?.toInt() ?? 0 : 0,
      ratingCounts: ratingCounts,
      eps:
          (data['eps'] as num?)?.toInt() ??
          (data['total_episodes'] as num?)?.toInt(),
      images: images,
      tags: tags.take(12).toList(),
      infobox: infobox,
    );
  }

  /// 条目章节（本篇 + SP/OP/ED）。
  Future<List<BangumiEpisode>> getEpisodes(int subjectId) async {
    try {
      const limit = 100;
      final result = <BangumiEpisode>[];
      var offset = 0;
      var total = 0;
      for (var guard = 0; guard < 20; guard++) {
        final data = await _http.getJson(
          Uri.parse('$kBangumiApiBase/v0/episodes').replace(
            queryParameters: {
              'subject_id': '$subjectId',
              'limit': '$limit',
              'offset': '$offset',
            },
          ),
          headers: _authHeaders,
        );
        if (data is! Map<String, dynamic>) break;
        final list = (data['data'] as List?) ?? const [];
        total = (data['total'] as num?)?.toInt() ?? total;
        for (final raw in list) {
          if (raw is! Map) continue;
          result.add(
            BangumiEpisode(
              id: (raw['id'] as num?)?.toInt() ?? 0,
              type: (raw['type'] as num?)?.toInt() ?? 0,
              sort: (raw['sort'] as num?)?.toDouble() ?? 0,
              name: raw['name'] as String? ?? '',
              nameCn: raw['name_cn'] as String? ?? '',
              airDate: raw['airdate'] as String? ?? '',
              duration: raw['duration'] as String? ?? '',
              desc: raw['desc'] as String? ?? '',
            ),
          );
        }
        offset += list.length;
        if (list.length < limit || offset >= total) break;
      }
      return result;
    } on ApiException {
      // 书籍/音乐等类型不一定有章节接口，详情页仍应能打开。
      return const [];
    }
  }

  Future<List<BangumiCharacter>> getCharacters(int subjectId) async {
    try {
      final data = await _http.getJson(
        Uri.parse('$kBangumiApiBase/v0/subjects/$subjectId/characters'),
        headers: _authHeaders,
      );
      if (data is! List) return const [];
      final result = <BangumiCharacter>[];
      for (final raw in data) {
        if (raw is! Map) continue;
        final id = (raw['id'] as num?)?.toInt() ?? 0;
        final name = (raw['name'] ?? '').toString();
        if (id == 0 || name.isEmpty) continue;
        result.add(
          BangumiCharacter(
            id: id,
            name: name,
            relation: (raw['relation'] ?? '').toString(),
            image: _imageOf(raw['images']),
            actors: [
              for (final actor in (raw['actors'] as List?) ?? const [])
                if (actor is Map && (actor['name'] ?? '').toString().isNotEmpty)
                  (actor['name'] ?? '').toString(),
            ],
          ),
        );
      }
      return result;
    } on ApiException {
      return const [];
    }
  }

  Future<List<BangumiStaff>> getStaff(int subjectId) async {
    try {
      final data = await _http.getJson(
        Uri.parse('$kBangumiApiBase/v0/subjects/$subjectId/persons'),
        headers: _authHeaders,
      );
      if (data is! List) return const [];
      final result = <BangumiStaff>[];
      for (final raw in data) {
        if (raw is! Map) continue;
        final id = (raw['id'] as num?)?.toInt() ?? 0;
        final name = (raw['name'] ?? '').toString();
        if (id == 0 || name.isEmpty) continue;
        result.add(
          BangumiStaff(
            id: id,
            name: name,
            relation: (raw['relation'] ?? '').toString(),
            image: _imageOf(raw['images']),
          ),
        );
      }
      return result;
    } on ApiException {
      return const [];
    }
  }

  /// 关联条目：续集、前传、角色出演等。
  Future<List<BangumiRelation>> getRelations(int subjectId) async {
    try {
      final data = await _http.getJson(
        Uri.parse('$kBangumiApiBase/v0/subjects/$subjectId/relations'),
        headers: _authHeaders,
      );
      if (data is! List) return const [];
      final result = <BangumiRelation>[];
      for (final raw in data) {
        if (raw is! Map) continue;
        final id = (raw['id'] as num?)?.toInt() ?? 0;
        final name = (raw['name'] ?? '').toString();
        if (id == 0 || name.isEmpty) continue;
        result.add(
          BangumiRelation(
            id: id,
            name: name,
            nameCn: (raw['name_cn'] ?? '').toString(),
            relation: (raw['relation'] ?? '').toString(),
            coverUrl: _imageOf(raw['images']),
          ),
        );
      }
      return result;
    } on ApiException {
      return const [];
    }
  }

  /// 条目短评（按 Bangumi 的默认顺序，最多 [limit] 条）。
  Future<List<BangumiComment>> getComments(
    int subjectId, {
    int limit = 20,
  }) async {
    try {
      final data = await _http.getJson(
        Uri.parse('$kBangumiApiBase/v0/subjects/$subjectId/comments').replace(
          queryParameters: {'limit': '$limit', 'offset': '0'},
        ),
        headers: _authHeaders,
      );
      final list = data is Map<String, dynamic> ? data['data'] : data;
      if (list is! List) return const [];
      final result = <BangumiComment>[];
      for (final raw in list) {
        if (raw is! Map) continue;
        final user = raw['user'];
        final username = user is Map
            ? (user['username'] ?? '').toString()
            : '';
        final comment = (raw['comment'] ?? '').toString();
        if (username.isEmpty && comment.trim().isEmpty) continue;
        result.add(
          BangumiComment(
            username: username,
            nickname: user is Map
                ? (user['nickname'] ?? '').toString()
                : '',
            avatar: user is Map ? _imageOf(user['avatar']) : '',
            rate: (raw['rate'] as num?)?.toInt() ?? 0,
            comment: comment,
            date: (raw['updated_at'] ?? '').toString(),
          ),
        );
      }
      return result;
    } on ApiException {
      return const [];
    }
  }

  /// 当前账号对条目的收藏；未收藏或没有令牌时返回 null。
  Future<BangumiMyCollection?> getMyCollection(int subjectId) async {
    if (!hasToken) return null;
    try {
      final data = await _http.getJson(
        Uri.parse('$kBangumiApiBase/v0/users/-/collections/$subjectId'),
        headers: _authHeaders,
      );
      if (data is! Map<String, dynamic>) return null;
      return BangumiMyCollection(
        type: (data['type'] as num?)?.toInt() ?? 0,
        rate: (data['rate'] as num?)?.toInt() ?? 0,
        comment: (data['comment'] ?? '').toString(),
        epStatus: (data['ep_status'] as num?)?.toInt() ?? 0,
        isPrivate: data['private'] as bool? ?? false,
      );
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  /// 更新 Bangumi 收藏状态 / 评分。需要个人令牌。
  Future<void> updateMyCollection(
    int subjectId, {
    required int type,
    required int rate,
    int epStatus = 0,
    String comment = '',
  }) async {
    if (!hasToken) {
      throw AuthException(
        '改 Bangumi 收藏需要个人令牌，请在「我的 → 账号与登录」里用个人令牌登录。',
      );
    }
    await _http.postJson(
      Uri.parse('$kBangumiApiBase/v0/users/-/collections/$subjectId'),
      headers: _authHeaders,
      body: {
        'type': type,
        'rate': rate,
        'ep_status': epStatus,
        'vol_status': 0,
        'comment': comment,
        'private': false,
        'tags': const <String>[],
      },
    );
  }

  static String _imageOf(Object? images) {
    if (images is! Map) return '';
    for (final key in ['large', 'common', 'medium', 'grid', 'small']) {
      final value = images[key];
      if (value is String && value.isNotEmpty) return value;
    }
    return '';
  }

  Future<BangumiMe?> getMe() async {
    final data = await _http.getJson(
      Uri.parse('$kBangumiApiBase/v0/me'),
      headers: _authHeaders,
    );
    if (data is! Map<String, dynamic>) return null;
    return BangumiMe(
      id: (data['id'] as num?)?.toInt() ?? 0,
      username: data['username'] as String? ?? '',
      nickname: data['nickname'] as String? ?? '',
    );
  }

  /// 拉取某个用户的动画收藏。type 为空表示全部状态。
  Future<BangumiCollectionPage> getCollections(
    String username, {
    int? type,
    int limit = 50,
    int offset = 0,
  }) async {
    final uri = Uri.parse('$kBangumiApiBase/v0/users/$username/collections')
        .replace(
          queryParameters: {
            'subject_type': '$kBangumiAnimeType',
            'limit': '$limit',
            'offset': '$offset',
            if (type != null) 'type': '$type',
          },
        );
    try {
      final data = await _http.getJson(uri, headers: _authHeaders);
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final list = (map['data'] ?? data) as List?;
      final items = (list ?? [])
          .whereType<Map<String, dynamic>>()
          .map(_collectionToRef)
          .whereType<AnimeRef>()
          .toList();
      final total = (map['total'] as num?)?.toInt() ?? items.length;
      return BangumiCollectionPage(
        items: items,
        total: total,
        offset: offset,
        limit: limit,
      );
    } on ApiException catch (error) {
      if (error.statusCode == 502 || error.statusCode == 503) {
        throw ApiException(
          'Bangumi 收藏接口暂时不可用（HTTP ${error.statusCode}）。'
          '可以稍后重试，或改用 OAuth 登录后读取。',
          statusCode: error.statusCode,
        );
      }
      rethrow;
    }
  }

  /// 分页拉全量收藏；带轻微间隔，避免把接口打急。
  Future<List<AnimeRef>> getAllCollections(
    String username, {
    int? type,
    int maxPages = 40,
    void Function(int loaded, int total)? onProgress,
  }) async {
    final all = <AnimeRef>[];
    var offset = 0;
    var total = 0;
    for (var page = 0; page < maxPages; page++) {
      final result = await getCollections(
        username,
        type: type,
        limit: 50,
        offset: offset,
      );
      all.addAll(result.items);
      total = result.total;
      onProgress?.call(all.length, total);
      if (all.length >= total || result.items.isEmpty) break;
      offset += result.items.length;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    return all;
  }

  /// `/calendar` 的条目结构和 `/v0/subjects` 略有不同：评分在 `rating.score` 下。
  AnimeRef? _calendarItemToRef(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt();
    if (id == null) return null;
    String? cover;
    final images = json['images'];
    if (images is Map) {
      for (final key in ['large', 'common', 'medium', 'grid', 'small']) {
        final value = images[key];
        if (value is String && value.isNotEmpty) {
          cover = value;
          break;
        }
      }
    }
    final rating = json['rating'];
    final score = rating is Map ? (rating['score'] as num?)?.toDouble() : null;
    return AnimeRef(
      bangumiId: id,
      title: json['name'] as String? ?? '未知条目',
      titleCn: json['name_cn'] as String?,
      coverUrl: cover,
      bangumiScore: score,
      eps: (json['eps'] as num?)?.toInt(),
      date: json['air_date'] as String?,
      url: 'https://bgm.tv/subject/$id',
      source: 'bangumi',
      aliases: [
        if (json['name'] is String) json['name'] as String,
        if (json['name_cn'] is String) json['name_cn'] as String,
      ],
    );
  }

  AnimeRef? _subjectToRef(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt();
    if (id == null) return null;
    final images = json['images'];
    String? cover;
    if (images is Map<String, dynamic>) {
      for (final key in ['large', 'common', 'medium', 'grid', 'small']) {
        final value = images[key];
        if (value is String && value.isNotEmpty) {
          cover = value;
          break;
        }
      }
    }
    return AnimeRef(
      bangumiId: id,
      title: json['name'] as String? ?? '未知条目',
      titleCn: json['name_cn'] as String?,
      coverUrl: cover,
      bangumiScore: (json['score'] as num?)?.toDouble(),
      eps: (json['eps'] as num?)?.toInt(),
      date: json['date'] as String?,
      url: 'https://bgm.tv/subject/$id',
      source: 'bangumi',
      aliases: [
        if (json['name'] is String) json['name'] as String,
        if (json['name_cn'] is String) json['name_cn'] as String,
      ],
    );
  }

  AnimeRef? _collectionToRef(Map<String, dynamic> json) {
    final subject = json['subject'];
    if (subject is! Map<String, dynamic>) return null;
    final ref = _subjectToRef(subject);
    if (ref == null) return null;
    final rate = (json['rate'] as num?)?.toInt() ?? 0;
    return ref.copyWith(collectionRate: rate > 0 ? rate : null);
  }
}

class BangumiMe {
  BangumiMe({required this.id, required this.username, required this.nickname});

  final int id;
  final String username;
  final String nickname;
}

class BangumiCollectionPage {
  BangumiCollectionPage({
    required this.items,
    required this.total,
    required this.offset,
    required this.limit,
  });

  final List<AnimeRef> items;
  final int total;
  final int offset;
  final int limit;
}
