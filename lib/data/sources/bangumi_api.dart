import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/http_json.dart';
import '../models/anime_ref.dart';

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

  final JsonHttp _http;
  final Map<String, (DateTime, List<AnimeRef>)> _searchCache = {};
  String? _token;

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

  Future<AnimeRef?> getSubject(int id) async {
    final data = await _http.getJson(
      Uri.parse('$kBangumiApiBase/v0/subjects/$id'),
      headers: _authHeaders,
    );
    if (data is Map<String, dynamic>) return _subjectToRef(data);
    return null;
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
