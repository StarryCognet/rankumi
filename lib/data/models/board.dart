import 'package:uuid/uuid.dart';

import 'anime_ref.dart';
import 'tier.dart';

const _uuid = Uuid();

enum BoardMode { tier, rank, score, duel }

extension BoardModeInfo on BoardMode {
  String get label => switch (this) {
    BoardMode.tier => '分级',
    BoardMode.rank => '数字',
    BoardMode.score => '评分',
    BoardMode.duel => '对决',
  };

  String get description => switch (this) {
    BoardMode.tier => '把番拖进 S/A/B 档',
    BoardMode.rank => '一条 1→N 的有序榜',
    BoardMode.score => '按你的 1–10 分分组',
    BoardMode.duel => '两两对比，排出全序',
  };
}

class BoardStyle {
  BoardStyle({
    this.dark = true,
    this.columns = 4,
    this.showScore = true,
    this.showRank = true,
    this.watermark = true,
    this.width = 1080,
    this.showTitle = true,
    this.showSource = true,
    this.showNote = false,
    this.gapScale = 1.0,
    this.radius = 10,
    this.coverRatio = 1.42,
  });

  bool dark;
  int columns;

  /// 封面上的个人评分角标。
  bool showScore;
  bool showRank;
  bool watermark;
  int width;

  /// 封面下方的标题。
  bool showTitle;

  /// 封面下方的来源评分（Bangumi / B 站）。
  bool showSource;

  /// 封面下方的短评。
  bool showNote;

  /// 卡片间距倍数，1.0 为默认。
  double gapScale;

  /// 封面圆角，基于 1080 宽画布。
  double radius;

  /// 封面高宽比，默认 1.42。
  double coverRatio;

  Map<String, dynamic> toJson() => {
    'dark': dark,
    'columns': columns,
    'showScore': showScore,
    'showRank': showRank,
    'watermark': watermark,
    'width': width,
    'showTitle': showTitle,
    'showSource': showSource,
    'showNote': showNote,
    'gapScale': gapScale,
    'radius': radius,
    'coverRatio': coverRatio,
  };

  factory BoardStyle.fromJson(Map<String, dynamic> json) => BoardStyle(
    dark: json['dark'] as bool? ?? true,
    columns: (json['columns'] as num?)?.toInt() ?? 4,
    showScore: json['showScore'] as bool? ?? true,
    showRank: json['showRank'] as bool? ?? true,
    watermark: json['watermark'] as bool? ?? true,
    width: (json['width'] as num?)?.toInt() ?? 1080,
    showTitle: json['showTitle'] as bool? ?? true,
    // 旧备份没有 showSource：跟随旧版的「显示评分」，避免恢复后突然多出一行。
    showSource:
        json['showSource'] as bool? ?? (json['showScore'] as bool? ?? true),
    showNote: json['showNote'] as bool? ?? false,
    gapScale: (json['gapScale'] as num?)?.toDouble() ?? 1.0,
    radius: (json['radius'] as num?)?.toDouble() ?? 10,
    coverRatio: (json['coverRatio'] as num?)?.toDouble() ?? 1.42,
  );

  BoardStyle copy() => BoardStyle(
    dark: dark,
    columns: columns,
    showScore: showScore,
    showRank: showRank,
    watermark: watermark,
    width: width,
    showTitle: showTitle,
    showSource: showSource,
    showNote: showNote,
    gapScale: gapScale,
    radius: radius,
    coverRatio: coverRatio,
  );
}

class BoardItem {
  BoardItem({required this.ref, this.tierId, this.myRate, this.note});

  final AnimeRef ref;
  String? tierId;

  /// 个人评分 1–10；初始值来自 Bangumi 收藏，也可以手动改。
  int? myRate;
  String? note;

  /// 个人评分是唯一来源：导入时会把 Bangumi 收藏评分一次性写进 [myRate]，
  /// 之后「未评分」用 0 表示，不再回落到收藏评分（否则用户清不掉评分）。
  int get effectiveRate => myRate ?? 0;

  Map<String, dynamic> toJson() => {
    'ref': ref.toJson(),
    if (tierId != null) 'tierId': tierId,
    if (myRate != null) 'myRate': myRate,
    if (note != null) 'note': note,
  };

  factory BoardItem.fromJson(Map<String, dynamic> json) {
    final ref = AnimeRef.fromJson(json['ref'] as Map<String, dynamic>);
    final stored = json['myRate'];
    return BoardItem(
      ref: ref,
      tierId: json['tierId'] as String?,
      // 旧数据没有 myRate：把收藏评分迁移成个人评分，行为保持不变。
      // 迁移后「未评分」会明确写 0，不会再被重新继承。
      myRate: stored is num ? stored.toInt() : ref.collectionRate,
      note: json['note'] as String?,
    );
  }

  /// 撤销栈用的轻量拷贝：ref 是不可变对象，直接共享。
  BoardItem copy() =>
      BoardItem(ref: ref, tierId: tierId, myRate: myRate, note: note);
}

/// 两两对决的进度。排序在排序完成后才写回 items。
class DuelState {
  DuelState({
    this.active = false,
    List<String>? sorted,
    List<String>? pending,
    this.currentKey,
    this.lo = 0,
    this.hi = 0,
    this.comparisons = 0,
    this.finished = false,
  }) : sorted = sorted ?? [],
       pending = pending ?? [];

  bool active;

  /// 已经确定的先后顺序（key 列表）。
  final List<String> sorted;

  /// 还没插入的条目 key。
  final List<String> pending;

  /// 正在二分插入的条目。
  String? currentKey;
  int lo;
  int hi;
  int comparisons;
  bool finished;

  bool get inProgress => active && !finished;

  int get total =>
      sorted.length + pending.length + (currentKey == null ? 0 : 1);

  /// 当前应当展示的一对：正在插入的条目 vs 二分中点。
  List<String>? get pair {
    if (!active || finished) return null;
    final key = currentKey;
    if (key == null || lo >= hi) return null;
    return [key, sorted[(lo + hi) ~/ 2]];
  }

  Map<String, dynamic> toJson() => {
    'active': active,
    'sorted': sorted,
    'pending': pending,
    if (currentKey != null) 'currentKey': currentKey,
    'lo': lo,
    'hi': hi,
    'comparisons': comparisons,
    'finished': finished,
  };

  factory DuelState.fromJson(Map<String, dynamic> json) => DuelState(
    active: json['active'] as bool? ?? false,
    sorted: (json['sorted'] as List?)?.cast<String>() ?? const [],
    pending: (json['pending'] as List?)?.cast<String>() ?? const [],
    currentKey: json['currentKey'] as String?,
    lo: (json['lo'] as num?)?.toInt() ?? 0,
    hi: (json['hi'] as num?)?.toInt() ?? 0,
    comparisons: (json['comparisons'] as num?)?.toInt() ?? 0,
    finished: json['finished'] as bool? ?? false,
  );

  DuelState copy() => DuelState(
    active: active,
    sorted: List.of(sorted),
    pending: List.of(pending),
    currentKey: currentKey,
    lo: lo,
    hi: hi,
    comparisons: comparisons,
    finished: finished,
  );
}

class Board {
  Board({
    String? id,
    required this.title,
    this.subtitle = '',
    this.mode = BoardMode.tier,
    List<Tier>? tiers,
    List<BoardItem>? items,
    BoardStyle? style,
    DuelState? duel,
    int? createdAt,
    int? updatedAt,
  }) : id = id ?? _uuid.v4(),
       tiers = tiers ?? Tier.defaults(),
       items = items ?? [],
       style = style ?? BoardStyle(),
       duel = duel ?? DuelState(),
       createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch,
       updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  final String id;
  String title;
  String subtitle;
  BoardMode mode;
  final List<Tier> tiers;

  /// 规范顺序：所有模式的展示都基于它，避免切换模式丢数据。
  final List<BoardItem> items;
  BoardStyle style;
  DuelState duel;
  final int createdAt;
  int updatedAt;

  int get ratedCount => items.where((i) => i.effectiveRate > 0).length;

  double? get averageRate {
    final rated = items.where((i) => i.effectiveRate > 0).toList();
    if (rated.isEmpty) return null;
    final sum = rated.fold<int>(0, (a, b) => a + b.effectiveRate);
    return sum / rated.length;
  }

  BoardItem? itemByKey(String key) {
    for (final item in items) {
      if (item.ref.key == key) return item;
    }
    return null;
  }

  Tier? tierById(String? id) {
    if (id == null) return null;
    for (final tier in tiers) {
      if (tier.id == id) return tier;
    }
    return null;
  }

  List<BoardItem> itemsInTier(String? tierId) =>
      items.where((i) => i.tierId == tierId).toList();

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'mode': mode.name,
    'tiers': tiers.map((t) => t.toJson()).toList(),
    'items': items.map((i) => i.toJson()).toList(),
    'style': style.toJson(),
    'duel': duel.toJson(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  factory Board.fromJson(Map<String, dynamic> json) => Board(
    id: json['id'] as String?,
    title: json['title'] as String? ?? '未命名谱',
    subtitle: json['subtitle'] as String? ?? '',
    mode: BoardMode.values.firstWhere(
      (m) => m.name == json['mode'],
      orElse: () => BoardMode.tier,
    ),
    tiers:
        (json['tiers'] as List?)
            ?.map((e) => Tier.fromJson(e as Map<String, dynamic>))
            .toList() ??
        Tier.defaults(),
    items:
        (json['items'] as List?)
            ?.map((e) => BoardItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
    style: json['style'] is Map<String, dynamic>
        ? BoardStyle.fromJson(json['style'] as Map<String, dynamic>)
        : BoardStyle(),
    duel: json['duel'] is Map<String, dynamic>
        ? DuelState.fromJson(json['duel'] as Map<String, dynamic>)
        : DuelState(),
    createdAt: (json['createdAt'] as num?)?.toInt(),
    updatedAt: (json['updatedAt'] as num?)?.toInt(),
  );

  /// 不走 JSON 的深拷贝：撤销/复制榜单时只复制可变结构，
  /// `AnimeRef` 本身不可变，可以共享引用。
  Board copy() => Board(
    id: id,
    title: title,
    subtitle: subtitle,
    mode: mode,
    tiers: tiers.map((tier) => tier.copy()).toList(),
    items: items.map((item) => item.copy()).toList(),
    style: style.copy(),
    duel: duel.copy(),
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  /// 首次启动的示例谱：不依赖网络，方便直接体验四种模式。
  static Board demo() {
    final seeds = <(String, String?, int, double)>[
      ('星际牛仔', 'Cowboy Bebop', 9, 8.9),
      ('攻壳机动队 STAND ALONE COMPLEX', null, 10, 9.1),
      ('钢之炼金术师 FA', '鋼の錬金術師 FULLMETAL ALCHEMIST', 9, 9.0),
      ('命运石之门', 'STEINS;GATE', 9, 8.8),
      ('虫师', '蟲師', 8, 8.7),
      ('四叠半神话大系', '四畳半神話大系', 8, 8.5),
      ('冰菓', '氷菓', 8, 8.2),
      ('进击的巨人', '進撃の巨人', 7, 8.0),
      ('鬼灭之刃', '鬼滅の刃', 6, 7.4),
      ('刀剑神域', 'ソードアート・オンライン', 5, 6.8),
      ('东京喰种', '東京喰種', 4, 6.5),
    ];
    final items = <BoardItem>[];
    for (var i = 0; i < seeds.length; i++) {
      final (titleCn, title, rate, score) = seeds[i];
      items.add(
        BoardItem(
          ref: AnimeRef(
            title: title ?? titleCn,
            titleCn: titleCn,
            bangumiScore: score,
            source: 'manual',
          ),
          myRate: rate,
          tierId: i < 3
              ? 'tier-s'
              : (i < 6 ? 'tier-a' : (i < 9 ? 'tier-b' : 'tier-c')),
        ),
      );
    }
    return Board(
      title: '我的第一张谱',
      subtitle: '示例数据 · 可以直接改成你自己的',
      mode: BoardMode.tier,
      tiers: [
        Tier(id: 'tier-s', name: 'S', colorValue: 0xFFFF6B6B),
        Tier(id: 'tier-a', name: 'A', colorValue: 0xFFFFA94D),
        Tier(id: 'tier-b', name: 'B', colorValue: 0xFFFFD43B),
        Tier(id: 'tier-c', name: 'C', colorValue: 0xFF69DB7C),
        Tier(id: 'tier-d', name: 'D', colorValue: 0xFF4DABF7),
      ],
      items: items,
    );
  }
}
