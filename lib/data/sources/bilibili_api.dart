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

/// B 站公开番剧接口。
///
/// 只使用已验证可用的「番剧索引」与「番剧详情」；搜索接口需要 WBI 签名
/// 和 cookie，V1 不接，改成本地缓存过滤 + 外链 B 站搜索。
class BilibiliApi {
  BilibiliApi({JsonHttp? http}) : _http = http ?? JsonHttp();

  final JsonHttp _http;

  static const _headers = {
    'Referer': kBilibiliReferer,
    'Origin': 'https://www.bilibili.com',
  };

  final Map<String, (DateTime, BilibiliPage)> _pageCache = {};

  Future<BilibiliPage> fetchIndexPage({
    int page = 1,
    int pageSize = 20,
    int year = -1,
    String area = '-1',
    int type = 1,
    int sort = 0,
    int order = 3,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$page|$pageSize|$year|$area|$type|$sort|$order';
    final cached = _pageCache[cacheKey];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 30)) {
      return cached.$2;
    }

    final uri = Uri.parse('$kBilibiliApiBase/pgc/season/index/result').replace(
      queryParameters: {
        'season_type': '1',
        'page': '$page',
        'pagesize': '$pageSize',
        'type': '$type',
        'area': area,
        'year': '$year',
        'sort': '$sort',
        'st': '1',
        'order': '$order',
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
