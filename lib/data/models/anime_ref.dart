import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// 统一条目：无论来自 Bangumi 还是 B 站，都归一成这一个结构。
/// 同时保留两边的 id，便于手动关联和跨源展示。
class AnimeRef {
  AnimeRef({
    String? key,
    this.bangumiId,
    this.bilibiliSeasonId,
    required this.title,
    this.titleCn,
    this.coverUrl,
    this.localCover,
    this.bangumiScore,
    this.bilibiliScore,
    this.collectionRate,
    this.eps,
    this.date,
    this.url,
    this.source = 'manual',
    List<String>? aliases,
  }) : key = key ?? _uuid.v4(),
       aliases = List.unmodifiable(aliases ?? const <String>[]);

  final String key;
  final int? bangumiId;
  final int? bilibiliSeasonId;
  final String title;
  final String? titleCn;
  final String? coverUrl;

  /// 用户上传的本地照片，存相对应用数据目录的路径。
  /// 用相对路径而不是绝对路径，换机恢复备份后仍然有效。
  final String? localCover;
  final double? bangumiScore;
  final double? bilibiliScore;

  /// 从 Bangumi 收藏带过来的个人评分（1–10）。
  final int? collectionRate;
  final int? eps;
  final String? date;
  final String? url;

  /// bangumi / bilibili / manual / local
  final String source;
  final List<String> aliases;

  /// 是否有用户上传的本地照片封面。
  bool get hasLocalCover => localCover != null && localCover!.isNotEmpty;

  String get displayTitle {
    final cn = titleCn?.trim();
    if (cn != null && cn.isNotEmpty) return cn;
    return title;
  }

  /// 优先使用来源的唯一 ID；无 ID 的手动条目才使用标题去重。
  /// 本地照片条目按自身 key 去重，避免两张同名照片被合并。
  List<String> get dedupeKeys => [
    if (bangumiId != null) 'bgm:$bangumiId',
    if (bilibiliSeasonId != null) 'bili:$bilibiliSeasonId',
    if (bangumiId == null && bilibiliSeasonId == null)
      hasLocalCover
          ? 'local:$key'
          : 'manual:${displayTitle.trim().toLowerCase()}',
  ];

  String get subtitle {
    final cn = titleCn?.trim();
    if (cn != null && cn.isNotEmpty && cn != title) return title;
    return '';
  }

  AnimeRef copyWith({
    int? bangumiId,
    int? bilibiliSeasonId,
    String? title,
    String? titleCn,
    String? coverUrl,
    String? localCover,
    double? bangumiScore,
    double? bilibiliScore,
    int? collectionRate,
    int? eps,
    String? date,
    String? url,
    String? source,
  }) {
    return AnimeRef(
      key: key,
      bangumiId: bangumiId ?? this.bangumiId,
      bilibiliSeasonId: bilibiliSeasonId ?? this.bilibiliSeasonId,
      title: title ?? this.title,
      titleCn: titleCn ?? this.titleCn,
      coverUrl: coverUrl ?? this.coverUrl,
      localCover: localCover ?? this.localCover,
      bangumiScore: bangumiScore ?? this.bangumiScore,
      bilibiliScore: bilibiliScore ?? this.bilibiliScore,
      collectionRate: collectionRate ?? this.collectionRate,
      eps: eps ?? this.eps,
      date: date ?? this.date,
      url: url ?? this.url,
      source: source ?? this.source,
      aliases: aliases,
    );
  }

  Map<String, dynamic> toJson() => {
    'key': key,
    if (bangumiId != null) 'bangumiId': bangumiId,
    if (bilibiliSeasonId != null) 'bilibiliSeasonId': bilibiliSeasonId,
    'title': title,
    if (titleCn != null) 'titleCn': titleCn,
    if (coverUrl != null) 'coverUrl': coverUrl,
    if (localCover != null) 'localCover': localCover,
    if (bangumiScore != null) 'bangumiScore': bangumiScore,
    if (bilibiliScore != null) 'bilibiliScore': bilibiliScore,
    if (collectionRate != null) 'collectionRate': collectionRate,
    if (eps != null) 'eps': eps,
    if (date != null) 'date': date,
    if (url != null) 'url': url,
    'source': source,
    if (aliases.isNotEmpty) 'aliases': aliases,
  };

  factory AnimeRef.fromJson(Map<String, dynamic> json) {
    return AnimeRef(
      key: json['key'] as String?,
      bangumiId: (json['bangumiId'] as num?)?.toInt(),
      bilibiliSeasonId: (json['bilibiliSeasonId'] as num?)?.toInt(),
      title: json['title'] as String? ?? '未知条目',
      titleCn: json['titleCn'] as String?,
      coverUrl: json['coverUrl'] as String?,
      localCover: json['localCover'] as String?,
      bangumiScore: (json['bangumiScore'] as num?)?.toDouble(),
      bilibiliScore: (json['bilibiliScore'] as num?)?.toDouble(),
      collectionRate: (json['collectionRate'] as num?)?.toInt(),
      eps: (json['eps'] as num?)?.toInt(),
      date: json['date'] as String?,
      url: json['url'] as String?,
      source: json['source'] as String? ?? 'manual',
      aliases: (json['aliases'] as List?)?.cast<String>() ?? const [],
    );
  }
}
