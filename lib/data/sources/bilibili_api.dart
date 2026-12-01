import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/http_json.dart';
import '../models/anime_ref.dart';

class BilibiliPage {
  BilibiliPage({
    required this.items,
    required this.total,
    required this.page,
    required this.hasNext,
  });

  final List<AnimeRef> items;
  final int total;
  final int page;
  final bool hasNext;
}

class BilibiliFilterOption {
  const BilibiliFilterOption(this.keyword, this.name);

  final String keyword;
  final String name;
}

/// 索引里的一个筛选维度，例如「地区」「年份」「风格」。
class BilibiliFilterGroup {
  const BilibiliFilterGroup({
    required this.field,
    required this.name,
    required this.values,
  });

  final String field;
  final String name;
  final List<BilibiliFilterOption> values;

  BilibiliFilterOption? optionOf(String keyword) {
    for (final option in values) {
      if (option.keyword == keyword) return option;
    }
    return null;
  }
}

class BilibiliSortOption {
  const BilibiliSortOption({
    required this.field,
    required this.name,
    required this.ascendingAllowed,
  });

  final String field;
  final String name;

  /// 接口是否支持 `sort=1`（升序）。
  final bool ascendingAllowed;
}

class BilibiliIndexSchema {
  const BilibiliIndexSchema({required this.filters, required this.sorts});

  final List<BilibiliFilterGroup> filters;
  final List<BilibiliSortOption> sorts;

  Map<String, String> get defaultSelection => {
    for (final group in filters) group.field: group.values.first.keyword,
  };
}

/// B 站公开番剧接口。
///
/// 只使用已验证可用的「番剧索引」与「番剧详情」；搜索接口需要 WBI 签名
/// 和 cookie，V1 不接，改成本地缓存过滤 + 外链 B 站搜索。
class BilibiliApi {
  BilibiliApi({JsonHttp? http}) : _http = http ?? JsonHttp();

  JsonHttp _http;

  /// 代理变化后重建 HTTP 客户端，并丢弃依赖网络的缓存。
  void refreshClient() {
    _http.close();
    _http = JsonHttp();
    _pageCache.clear();
    _schema = null;
    _schemaAt = null;
  }

  static const _headers = {
    'Referer': kBilibiliReferer,
    'Origin': 'https://www.bilibili.com',
  };

  /// condition 接口不可用时的兜底筛选（字段与官方一致）。
  static const List<BilibiliSortOption> _fallbackSorts = [
    BilibiliSortOption(field: '3', name: '追番人数', ascendingAllowed: true),
    BilibiliSortOption(field: '0', name: '更新时间', ascendingAllowed: true),
    BilibiliSortOption(field: '4', name: '最高评分', ascendingAllowed: false),
    BilibiliSortOption(field: '2', name: '播放数量', ascendingAllowed: true),
    BilibiliSortOption(field: '5', name: '开播时间', ascendingAllowed: true),
  ];

  static const List<BilibiliFilterGroup> _fallbackFilters = [
    BilibiliFilterGroup(
      field: 'season_version',
      name: '类型',
      values: [
        BilibiliFilterOption('-1', '全部'),
        BilibiliFilterOption('1', '正片'),
        BilibiliFilterOption('2', '电影'),
        BilibiliFilterOption('3', '其他'),
      ],
    ),
    BilibiliFilterGroup(
      field: 'area',
      name: '地区',
      values: [
        BilibiliFilterOption('-1', '全部'),
        BilibiliFilterOption('2', '日本'),
        BilibiliFilterOption('3', '美国'),
        BilibiliFilterOption(
          '1,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27'
              ',28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49'
              ',50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70',
          '其他',
        ),
      ],
    ),
    BilibiliFilterGroup(
      field: 'is_finish',
      name: '状态',
      values: [
        BilibiliFilterOption('-1', '全部'),
        BilibiliFilterOption('1', '完结'),
        BilibiliFilterOption('0', '连载'),
      ],
    ),
    BilibiliFilterGroup(
      field: 'year',
      name: '年份',
      values: [
        BilibiliFilterOption('-1', '全部'),
        BilibiliFilterOption('[2026,2027)', '2026'),
        BilibiliFilterOption('[2025,2026)', '2025'),
        BilibiliFilterOption('[2024,2025)', '2024'),
        BilibiliFilterOption('[2023,2024)', '2023'),
        BilibiliFilterOption('[2022,2023)', '2022'),
        BilibiliFilterOption('[2021,2022)', '2021'),
        BilibiliFilterOption('[2020,2021)', '2020'),
        BilibiliFilterOption('[2015,2020)', '2019-2015'),
        BilibiliFilterOption('[2010,2015)', '2014-2010'),
        BilibiliFilterOption('[2000,2010)', '2009-2000'),
      ],
    ),
    BilibiliFilterGroup(
      field: 'style_id',
      name: '风格',
      values: [
        BilibiliFilterOption('-1', '全部'),
        BilibiliFilterOption('10010', '原创'),
        BilibiliFilterOption('10011', '漫画改'),
        BilibiliFilterOption('10012', '小说改'),
        BilibiliFilterOption('10013', '游戏改'),
        BilibiliFilterOption('10016', '热血'),
        BilibiliFilterOption('10017', '穿越'),
        BilibiliFilterOption('10018', '奇幻'),
        BilibiliFilterOption('10020', '战斗'),
        BilibiliFilterOption('10021', '搞笑'),
        BilibiliFilterOption('10022', '日常'),
        BilibiliFilterOption('10023', '科幻'),
        BilibiliFilterOption('10025', '治愈'),
        BilibiliFilterOption('10026', '校园'),
        BilibiliFilterOption('10029', '恋爱'),
        BilibiliFilterOption('10032', '冒险'),
        BilibiliFilterOption('10035', '机战'),
        BilibiliFilterOption('10038', '运动'),
        BilibiliFilterOption('10040', '音乐'),
        BilibiliFilterOption('10041', '推理'),
        BilibiliFilterOption('10043', '智斗'),
        BilibiliFilterOption('10044', '催泪'),
        BilibiliFilterOption('10045', '美食'),
        BilibiliFilterOption('10046', '偶像'),
        BilibiliFilterOption('10048', '职场'),
      ],
    ),
  ];

  final Map<String, (DateTime, BilibiliPage)> _pageCache = {};
  BilibiliIndexSchema? _schema;
  DateTime? _schemaAt;

  /// 索引页的筛选项 / 排序项，来自官方 condition 接口。
  Future<BilibiliIndexSchema> fetchIndexSchema({
    bool forceRefresh = false,
  }) async {
    final cached = _schema;
    if (!forceRefresh &&
        cached != null &&
        _schemaAt != null &&
        DateTime.now().difference(_schemaAt!) < const Duration(hours: 12)) {
      return cached;
    }
    try {
      final data = await _http.getJson(
        Uri.parse('$kBilibiliApiBase/pgc/season/index/condition')
            .replace(queryParameters: {'season_type': '1', 'type': '1'}),
        headers: _headers,
      );
      final payload = data is Map<String, dynamic> ? data['data'] : null;
      if (payload is! Map<String, dynamic>) {
        throw const FormatException('missing data');
      }
      final groups = <BilibiliFilterGroup>[];
      for (final raw in (payload['filter'] as List?) ?? const []) {
        if (raw is! Map) continue;
        final field = (raw['field'] ?? '').toString();
        final name = (raw['name'] ?? '').toString();
        if (field.isEmpty) continue;
        final values = <BilibiliFilterOption>[];
        for (final value in (raw['values'] as List?) ?? const []) {
          if (value is! Map) continue;
          final keyword = (value['keyword'] ?? '').toString();
          if (keyword.isEmpty) continue;
          values.add(
            BilibiliFilterOption(
              keyword,
              (value['name'] ?? keyword).toString(),
            ),
          );
        }
        if (values.isNotEmpty) {
          groups.add(
            BilibiliFilterGroup(field: field, name: name, values: values),
          );
        }
      }
      final sorts = <BilibiliSortOption>[];
      for (final raw in (payload['order'] as List?) ?? const []) {
        if (raw is! Map) continue;
        final field = (raw['field'] ?? '').toString();
        if (field.isEmpty) continue;
        final sort = (raw['sort'] ?? '').toString();
        sorts.add(
          BilibiliSortOption(
            field: field,
            name: (raw['name'] ?? field).toString(),
            ascendingAllowed: sort.split(',').contains('1'),
          ),
        );
      }
      if (groups.isEmpty) throw const FormatException('empty filters');
      final schema = BilibiliIndexSchema(
        filters: groups,
        sorts: sorts.isEmpty ? _fallbackSorts : sorts,
      );
      _schema = schema;
      _schemaAt = DateTime.now();
      return schema;
    } catch (_) {
      final fallback = BilibiliIndexSchema(
        filters: _fallbackFilters,
        sorts: _fallbackSorts,
      );
      _schema = fallback;
      _schemaAt = DateTime.now();
      return fallback;
    }
  }

  /// 番剧索引。`filters` 直接对应官方字段，如 `year=[2022,2023)`、
  /// `style_id=10017`；`order` 是排序字段，`sort=1` 为升序。
  Future<BilibiliPage> fetchIndexPage({
    int page = 1,
    int pageSize = 20,
    int type = 1,
    int order = 3,
    int sort = 0,
    Map<String, String> filters = const {},
    bool forceRefresh = false,
  }) async {
    final sortedKeys = filters.keys.toList()..sort();
    final filterKey = [for (final key in sortedKeys) '$key=${filters[key]}']
        .join('&');
    final cacheKey = '$page|$pageSize|$type|$order|$sort|$filterKey';
    final cached = _pageCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 30)) {
      return cached.$2;
    }

    final uri = Uri.parse('$kBilibiliApiBase/pgc/season/index/result').replace(
      queryParameters: {
        'season_type': '1',
        'type': '$type',
        'st': '1',
        'page': '$page',
        'pagesize': '$pageSize',
        'order': '$order',
        'sort': '$sort',
        ...filters,
      },
    );
    final data = await _http.getJson(uri, headers: _headers);
    if (data is! Map<String, dynamic> || data['code'] != 0) {
      final message = data is Map ? (data['message'] ?? '未知错误') : '响应异常';
      throw ApiException('B 站番剧索引请求失败：$message');
    }
    final payload = data['data'] as Map<String, dynamic>? ?? {};
    final list = (payload['list'] as List?) ?? const [];
    final items = list
        .whereType<Map<String, dynamic>>()
        .map(_indexItemToRef)
        .whereType<AnimeRef>()
        .toList();
    final result = BilibiliPage(
      items: items,
      total: (payload['total'] as num?)?.toInt() ?? items.length,
      page: page,
      hasNext: (payload['has_next'] as num?)?.toInt() == 1,
    );
    _pageCache[cacheKey] = (DateTime.now(), result);
    // 索引页缓存只服务于来回翻页，不能让长期浏览无限吃内存。
    while (_pageCache.length > 60) {
      _pageCache.remove(_pageCache.keys.first);
    }
    return result;
  }

  /// 详情：评分、简介、集数。失败时返回 null，不阻塞主流程。
  Future<BilibiliDetail?> getSeason(int seasonId) async {
    try {
      final data = await _http.getJson(
        Uri.parse('$kBilibiliApiBase/pgc/view/web/season')
            .replace(queryParameters: {'season_id': '$seasonId'}),
        headers: _headers,
      );
      if (data is! Map<String, dynamic> || data['code'] != 0) return null;
      final result = data['result'] as Map<String, dynamic>?;
      if (result == null) return null;
      final rating = result['rating'];
      final episodes = result['episodes'];
      final areas = result['areas'];
      return BilibiliDetail(
        seasonId: seasonId,
        title: result['title'] as String? ?? '',
        evaluate: result['evaluate'] as String? ?? '',
        score: rating is Map ? (rating['score'] as num?)?.toDouble() : null,
        episodeCount: episodes is List ? episodes.length : null,
        area: areas is List && areas.isNotEmpty ? areas.first.toString() : null,
      );
    } on ApiException {
      return null;
    }
  }

  AnimeRef? _indexItemToRef(Map<String, dynamic> json) {
    final seasonId = (json['season_id'] as num?)?.toInt();
    if (seasonId == null) return null;
    final title = _stripHtml(json['title'] as String? ?? '未知番剧');
    final cover = _normalizeUrl(json['cover'] as String?);
    final scoreRaw = json['score'];
    final score = scoreRaw is num
        ? scoreRaw.toDouble()
        : double.tryParse('$scoreRaw');
    final link = json['link'] as String?;
    final indexShow = json['index_show'] as String? ?? '';
    final epsMatch = RegExp(r'(\d+)').firstMatch(indexShow);
    return AnimeRef(
      bilibiliSeasonId: seasonId,
      title: title,
      coverUrl: cover,
      bilibiliScore: score == 0 ? null : score,
      eps: epsMatch == null ? null : int.tryParse(epsMatch.group(1)!),
      url: link ?? 'https://www.bilibili.com/bangumi/play/ss$seasonId',
      source: 'bilibili',
      aliases: [title],
    );
  }

  static String _stripHtml(String input) =>
      input.replaceAll(RegExp(r'<[^>]*>'), '').trim();

  static String? _normalizeUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('http://')) {
      return raw.replaceFirst('http://', 'https://');
    }
    return raw;
  }
}

class BilibiliDetail {
  BilibiliDetail({
    required this.seasonId,
    required this.title,
    required this.evaluate,
    this.score,
    this.episodeCount,
    this.area,
  });

  final int seasonId;
  final String title;
  final String evaluate;
  final double? score;
  final int? episodeCount;
  final String? area;
}
