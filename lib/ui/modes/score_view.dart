import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../breakpoints.dart';
import '../glyphs.dart';
import '../widgets/drag_auto_scroll.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

int scoreColor(int rate) => switch (rate) {
  10 => 0xFFFF6B6B,
  9 => 0xFFFF922B,
  8 => 0xFFFFC857,
  7 => 0xFF69DB7C,
  6 => 0xFF38D9A9,
  5 => 0xFF4DABF7,
  4 => 0xFF9775FA,
  3 => 0xFFF06595,
  2 => 0xFF868E96,
  1 => 0xFF495057,
  _ => 0xFF343A40,
};

/// 评分模式：按个人评分 10→1 分组，把卡片拖到别的分组即改分。
class ScoreView extends StatefulWidget {
  const ScoreView({
    super.key,
    required this.controller,
    this.coverScale = 1.0,
  });

  final BoardController controller;

  /// 封面缩放：1.0 为默认大小，范围 0.6–1.6。
  final double coverScale;

  @override
  State<ScoreView> createState() => _ScoreViewState();
}

class _ScoreViewState extends State<ScoreView> {
  final _scrollController = ScrollController();
  final _viewportKey = GlobalKey();
  final _collapsed = <int>{};
  final _expandedGroups = <int>{};
  bool _onlyUnrated = false;
  late final _autoScroll = DragAutoScroller(
    controller: _scrollController,
    viewportKey: _viewportKey,
  );

  @override
  void dispose() {
    _autoScroll.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _toggleCollapsed(int rate) {
    setState(() {
      if (!_collapsed.remove(rate)) _collapsed.add(rate);
    });
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.controller.board;
    final groups = <_ScoreGroupData>[
      for (var rate = 10; rate >= 1; rate--)
        if (!_onlyUnrated)
          _ScoreGroupData(
            rate: rate,
            items: board.items
                .where((item) => item.effectiveRate == rate)
                .toList(),
          ),
      _ScoreGroupData(
        rate: 0,
        items: board.items.where((item) => item.effectiveRate == 0).toList(),
      ),
    ];
    final scheme = context.colorScheme;
    final compact = isCompactWidth(MediaQuery.sizeOf(context).width);
    final cap = widget.controller.app.performanceMode
        ? 12
        : (board.items.length > 300
              ? 20
              : (board.items.length > 150 ? 32 : 1 << 30));
    final limited = cap < (1 << 30);
    final scale = widget.coverScale.clamp(0.6, 1.6);
    final cardWidth = (compact ? 72.0 : 86.0) * scale;
    return ListView(
      key: _viewportKey,
      controller: _scrollController,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: EdgeInsets.fromLTRB(14, 4, 14, context.bottomInset + 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                label: '只看未评分',
                selected: _onlyUnrated,
                onPressed: () =>
                    setState(() => _onlyUnrated = !_onlyUnrated),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (_collapsed.isEmpty) {
                    _collapsed
                      ..clear()
                      ..addAll([
                        for (var rate = 10; rate >= 0; rate--) rate,
                      ]);
                  } else {
                    _collapsed.clear();
                  }
                }),
                child: Text(_collapsed.isEmpty ? '全部收起' : '全部展开'),
              ),
              if (limited)
                Text(
                  '大谱模式：每组先显示 $cap 部',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.primary),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            '按你的 1–10 分分组。拖到别的分数会改分，拖到屏幕边缘会自动滚动；'
            '原来的分级档位保持不变。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        for (final group in groups)
          _ScoreGroup(
            key: ValueKey('score-group-${group.rate}'),
            controller: widget.controller,
            autoScroll: _autoScroll,
            group: group,
            cardWidth: cardWidth,
            collapsed: _collapsed.contains(group.rate),
            onToggle: () => _toggleCollapsed(group.rate),
            maxCards: cap,
            expanded: _expandedGroups.contains(group.rate),
            onShowMore: () =>
                setState(() => _expandedGroups.add(group.rate)),
          ),
      ],
    );
  }
}

class _ScoreGroupData {
  _ScoreGroupData({required this.rate, required this.items});

  final int rate;
  final List<BoardItem> items;
}

class _ScoreGroup extends StatelessWidget {
  const _ScoreGroup({
    super.key,
    required this.controller,
    required this.autoScroll,
    required this.group,
    required this.cardWidth,
    required this.collapsed,
    required this.onToggle,
    required this.maxCards,
    required this.expanded,
    required this.onShowMore,
  });

  final BoardController controller;
  final DragAutoScroller autoScroll;
  final _ScoreGroupData group;
  final double cardWidth;
  final bool collapsed;
  final VoidCallback onToggle;
  final int maxCards;
  final bool expanded;
  final VoidCallback onShowMore;

  String get _label => group.rate == 0 ? '未评分' : '${group.rate} 分';

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final color = Color(scoreColor(group.rate));
    // 空分组只保留一条细长的投放条：11 个分数全展开会把页面拉得很长，
    // 但空分组又是拖拽改分的落点，不能直接删掉。
    if (group.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.md,
          child: DragTarget<String>(
            onWillAcceptWithDetails: (details) =>
                controller.board.itemByKey(details.data) != null,
            onAcceptWithDetails: (details) => controller.moveItemToRate(
              details.data,
              group.rate == 0 ? null : group.rate,
              0,
            ),
            builder: (context, candidate, rejected) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: candidate.isNotEmpty
                      ? scheme.primary.withValues(alpha: 0.08)
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: candidate.isNotEmpty
                        ? scheme.primary.withValues(alpha: 0.5)
                        : const Color(0x00000000),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 18,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _label,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      candidate.isNotEmpty ? '放到「$_label」' : '拖到这里改分',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }

    final visibleItems = expanded
        ? group.items
        : group.items.take(maxCards).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onToggle,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 18,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _label,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${group.items.length} 部',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const Spacer(),
                    GlyphIcon(
                      collapsed ? AppGlyphs.down : AppGlyphs.up,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (collapsed)
                GestureDetector(
                  onTap: onToggle,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      '已收起 ${group.items.length} 部 · 点标题展开',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              else
                DragTarget<String>(
                  onWillAcceptWithDetails: (details) =>
                      controller.board.itemByKey(details.data) != null,
                  onAcceptWithDetails: (details) => controller.moveItemToRate(
                    details.data,
                    group.rate == 0 ? null : group.rate,
                    group.items.length,
                  ),
                  builder: (context, candidate, rejected) {
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 56),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: candidate.isNotEmpty
                            ? scheme.primary.withValues(alpha: 0.08)
                            : const Color(0x00000000),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: candidate.isNotEmpty
                              ? scheme.primary.withValues(alpha: 0.5)
                              : const Color(0x00000000),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 12,
                            children: [
                              for (var i = 0; i < visibleItems.length; i++)
                                _ScoreCard(
                                  key: ValueKey(visibleItems[i].ref.key),
                                  controller: controller,
                                  autoScroll: autoScroll,
                                  item: visibleItems[i],
                                  index: i,
                                  rate: group.rate,
                                  width: cardWidth,
                                ),
                            ],
                          ),
                          if (visibleItems.length < group.items.length)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextButton(
                                onPressed: onShowMore,
                                child: Text(
                                  '显示全部 ${group.items.length} 部'
                                  '（还有 ${group.items.length - visibleItems.length} 部）',
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    super.key,
    required this.controller,
    required this.autoScroll,
    required this.item,
    required this.index,
    required this.rate,
    required this.width,
  });

  final BoardController controller;
  final DragAutoScroller autoScroll;
  final BoardItem item;
  final int index;
  final int rate;
  final double width;

  @override
  Widget build(BuildContext context) {
    final card = PosterCard(
      ref: item.ref,
      width: width,
      rate: item.effectiveRate == 0 ? null : item.effectiveRate,
      onTap: () => showItemSheet(context, controller, item),
    );
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != item.ref.key,
      onAcceptWithDetails: (details) => controller.moveItemToRate(
        details.data,
        rate == 0 ? null : rate,
        index,
      ),
      builder: (context, candidate, rejected) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            _draggable(context, card),
            if (candidate.isNotEmpty)
              Positioned(
                left: -4,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    color: context.colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _draggable(BuildContext context, Widget card) {
    final feedback = Opacity(
      opacity: 0.92,
      child: Surface(
        color: SurfaceLevel.floatingOf(context.colorScheme)
            .colorOf(context.colorScheme),
        shape: AppShape.md,
        child: PosterCard(
          ref: item.ref,
          width: width,
          rate: item.effectiveRate == 0 ? null : item.effectiveRate,
          showScore: false,
        ),
      ),
    );
    if (isDesktop) {
      return Draggable<String>(
        data: item.ref.key,
        feedback: feedback,
        onDragStarted: autoScroll.start,
        onDragUpdate: (details) => autoScroll.update(details.globalPosition),
        onDragEnd: (_) => autoScroll.stop(),
        onDraggableCanceled: (_, _) => autoScroll.stop(),
        childWhenDragging: Opacity(opacity: 0.25, child: card),
        child: card,
      );
    }
    return LongPressDraggable<String>(
      data: item.ref.key,
      delay: const Duration(milliseconds: 160),
      feedback: feedback,
      onDragStarted: autoScroll.start,
      onDragUpdate: (details) => autoScroll.update(details.globalPosition),
      onDragEnd: (_) => autoScroll.stop(),
      onDraggableCanceled: (_, _) => autoScroll.stop(),
      childWhenDragging: Opacity(opacity: 0.25, child: card),
      child: card,
    );
  }
}
