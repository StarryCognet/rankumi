/// Bangumi 客户端侧的数据模型：主页资料、时间线、条目详情。
library;

import 'anime_ref.dart';

class BangumiStats {
  const BangumiStats({
    this.collected = 0,
    this.completed = 0,
    this.completionRate = '',
    this.averageScore,
    this.standardDeviation,
    this.rated = 0,
  });

  final int collected;
  final int completed;
  final String completionRate;
  final double? averageScore;
  final String? standardDeviation;
  final int rated;

  bool get isEmpty => collected == 0 && completed == 0 && rated == 0;
}

class BangumiProfile {
  const BangumiProfile({
    required this.username,
    required this.nickname,
    this.avatar = '',
    this.bio = '',
    this.joinedAt = '',
    this.all = const BangumiStats(),
    this.byType = const {},
    this.countsByType = const {},
  });

  /// 用户 ID / 用户名（Bangumi 同时用数字 ID 和 username）。
  final String username;
  final String nickname;
  final String avatar;
  final String bio;
  final String joinedAt;

  /// 全站汇总（对应网页「全部」统计）。
  final BangumiStats all;

  /// `anime` / `book` / `game` / `music` / `real` → 统计。
  final Map<String, BangumiStats> byType;

  /// `anime` / `book` → `wish` / `collect` / `do` / `on_hold` / `dropped` → 数量。
  final Map<String, Map<String, int>> countsByType;

  int get total => all.collected;
}

class BangumiTimelineItem {
  const BangumiTimelineItem({
    required this.id,
    required this.action,
    this.date = '',
    this.time = '',
    this.source = '',
    this.userName = '',
    this.userAvatar = '',
    this.subjectId,
    this.subjectTitle = '',
    this.imageUrl,
  });

  final String id;

  /// 已经去掉 HTML 的动作文案，例如「看过 ep.11 ...」。
  final String action;
  final String date;
  final String time;
  final String source;
  final String userName;
  final String userAvatar;
  final int? subjectId;
  final String subjectTitle;
  final String? imageUrl;
}

class BangumiTimelinePage {
  const BangumiTimelinePage({
    required this.items,
    required this.page,
    required this.hasMore,
  });

  final List<BangumiTimelineItem> items;
  final int page;
  final bool hasMore;
}

class BangumiWebCollectionPage {
  const BangumiWebCollectionPage({
    required this.items,
    required this.page,
    required this.pageTotal,
  });

  final List<AnimeRef> items;
  final int page;
  final int pageTotal;

  bool get hasMore => page < pageTotal;
}

class BangumiSubjectTag {
  const BangumiSubjectTag({required this.name, this.count = 0});

  final String name;
  final int count;
}

class BangumiSubjectDetail {
  const BangumiSubjectDetail({
    required this.id,
    required this.name,
    this.nameCn = '',
    this.summary = '',
    this.platform = '',
    this.date = '',
    this.score,
    this.rank,
    this.ratingTotal = 0,
    this.eps,
    this.images = const {},
    this.tags = const [],
    this.infobox = const {},
  });

  final int id;
  final String name;
  final String nameCn;
  final String summary;
  final String platform;
  final String date;
  final double? score;
  final int? rank;
  final int ratingTotal;
  final int? eps;
  final Map<String, String> images;
  final List<BangumiSubjectTag> tags;
  final Map<String, String> infobox;

  String get displayTitle => nameCn.trim().isEmpty ? name : nameCn;

  String? get coverUrl {
    for (final key in ['large', 'common', 'medium', 'grid', 'small']) {
      final value = images[key];
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }
}

class BangumiEpisode {
  const BangumiEpisode({
    required this.id,
    required this.type,
    required this.sort,
    required this.name,
    this.nameCn = '',
    this.airDate = '',
    this.duration = '',
    this.desc = '',
  });

  final int id;

  /// 0 本篇、1 SP、2 OP、3 ED。
  final int type;
  final double sort;
  final String name;
  final String nameCn;
  final String airDate;
  final String duration;
  final String desc;

  String get displayName => nameCn.trim().isNotEmpty
      ? nameCn
      : (name.trim().isNotEmpty ? name : '第 $sort 话');
}

class BangumiCharacter {
  const BangumiCharacter({
    required this.id,
    required this.name,
    required this.relation,
    this.image = '',
    this.actors = const [],
  });

  final int id;
  final String name;
  final String relation;
  final String image;
  final List<String> actors;
}

class BangumiStaff {
  const BangumiStaff({
    required this.id,
    required this.name,
    required this.relation,
    this.image = '',
  });

  final int id;
  final String name;
  final String relation;
  final String image;
}
