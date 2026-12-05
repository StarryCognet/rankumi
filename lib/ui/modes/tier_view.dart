import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/board_controller.dart';
import '../breakpoints.dart';
import '../dialogs.dart';
import '../glyphs.dart';
import '../theme.dart';
import '../widgets/drag_auto_scroll.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// 分级板：档位可增删改色，卡片可跨档拖拽。
class TierView extends StatefulWidget {
  const TierView({super.key, required this.controller, this.coverScale = 1.0});

  final BoardController controller;

  /// 封面缩放：1.0 为默认大小，范围 0.6–1.6。
  final double coverScale;

  @override
  State<TierView> createState() => _TierViewState();
}

class _TierViewState extends State<TierView> {
  static const _unassignedKey = '__unassigned__';

  final _scrollController = ScrollController();
  final _viewportKey = GlobalKey();
  final _collapsed = <String>{};
  final _expandedGroups = <String>{};
  bool _onlyUnassigned = false;
  bool _selecting = false;
  final _selected = <String>{};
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

  void _toggleCollapsed(String key) {
    setState(() {
      if (!_collapsed.remove(key)) _collapsed.add(key);
    });
  }

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selected.clear();
    });
  }

  void _toggleItem(String key) {
    setState(() {
      if (!_selected.remove(key)) _selected.add(key);
    });
  }

  void _selectAll() {
    setState(() {
      final items = _onlyUnassigned
          ? widget.controller.board.items.where((item) => item.tierId == null)
          : widget.controller.board.items;
      _selected
        ..clear()
        ..addAll(items.map((item) => item.ref.key));
    });
  }

  void _selectUnassigned() {
    setState(() {
      _selected
        ..clear()
        ..addAll(
          widget.controller.board.items
              .where((item) => item.tierId == null)
              .map((item) => item.ref.key),
        );
    });
  }

  void _moveSelected(String? tierId) {
    if (_selected.isEmpty) return;
    widget.controller.moveItemsToTier(_selected, tierId);
    setState(_selected.clear);
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.controller.board;
    final compact = isCompactWidth(MediaQuery.sizeOf(context).width);
    final scheme = context.colorScheme;
    // 大谱/低端机：每组先只构建少量卡片，避免一次建出几百个 Draggable。
    final cap = widget.controller.app.performanceMode
        ? 16
        : (board.items.length > 300
              ? 24
              : (board.items.length > 150 ? 48 : 1 << 30));
    final limited = cap < (1 << 30);
    final scale = widget.coverScale.clamp(0.6, 1.6);
    final cardWidth = (compact ? 72.0 : 104.0) * scale;
    final content = ListView(
      key: _viewportKey,
      controller: _scrollController,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: EdgeInsets.fromLTRB(
        RankumiSpace.md,
        RankumiSpace.xs,
        RankumiSpace.md,
        context.bottomInset + (_selecting ? 148 : RankumiSpace.xl),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                label: '只看未分级',
                selected: _onlyUnassigned,
                onPressed: () =>
                    setState(() => _onlyUnassigned = !_onlyUnassigned),
              ),
              Chip(
                label: '多选',
                selected: _selecting,
                onPressed: _toggleSelecting,
              ),
              if (_selecting) ...[
                TextButton(onPressed: _selectAll, child: const Text('全选')),
                TextButton(
                  onPressed: _selectUnassigned,
                  child: const Text('全选未分级'),
                ),
              ],
              TextButton(
                onPressed: () => setState(() {
                  if (_collapsed.isEmpty) {
                    _collapsed
                      ..clear()
                      ..addAll(board.tiers.map((tier) => tier.id));
                    _collapsed.add(_unassignedKey);
                  } else {
                    _collapsed.clear();
                  }
                }),
                child: Text(_collapsed.isEmpty ? '全部收起' : '全部展开'),
              ),
              if (limited)
                Text(
                  '每组显示 $cap 部',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.primary),
                ),
              Text(
                '${board.itemsInTier(null).length} 部未分级',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        _TierRow(
          controller: widget.controller,
          autoScroll: _autoScroll,
          tier: null,
          label: '未分级',
          colorValue: 0xFF495057,
          cardWidth: cardWidth,
          labelWidth: compact ? 58 : 74,
          collapsed: _collapsed.contains(_unassignedKey),
          onToggle: () => _toggleCollapsed(_unassignedKey),
          maxCards: cap,
          expanded: _expandedGroups.contains(_unassignedKey),
          onShowMore: () => setState(() => _expandedGroups.add(_unassignedKey)),
          selecting: _selecting,
          selectedKeys: _selected,
          onSelect: _toggleItem,
        ),
        if (!_onlyUnassigned)
          for (final tier in board.tiers)
            _TierRow(
              controller: widget.controller,
              autoScroll: _autoScroll,
              tier: tier,
              label: tier.name,
              colorValue: tier.colorValue,
              cardWidth: cardWidth,
              labelWidth: compact ? 58 : 74,
              collapsed: _collapsed.contains(tier.id),
              onToggle: () => _toggleCollapsed(tier.id),
              maxCards: cap,
              expanded: _expandedGroups.contains(tier.id),
              onShowMore: () => setState(() => _expandedGroups.add(tier.id)),
              selecting: _selecting,
              selectedKeys: _selected,
              onSelect: _toggleItem,
            ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TonalButton(
                glyph: AppGlyphs.add,
                label: '添加档位',
                onPressed: () => _addTier(context),
              ),
              TonalButton(
                glyph: AppGlyphs.grid,
                label: '档位预设',
                onPressed: () => _applyPreset(context),
              ),
            ],
          ),
        ),
      ],
    );
    if (!_selecting) return content;
    return Stack(
      children: [
        content,
        Positioned(
          left: 12,
          right: 12,
          bottom: 10 + context.bottomInset,
          child: _selectionBar(context),
        ),
      ],
    );
  }

  /// 多选时的底部操作条：选好一批番，点目标档位一次性移过去。
  Widget _selectionBar(BuildContext context) {
    final scheme = context.colorScheme;
    final board = widget.controller.board;
    final targets = <(String?, String)>[
      (null, '未分级'),
      for (final tier in board.tiers) (tier.id, tier.name),
    ];
    return Surface(
      color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
      shape: AppShape.xl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  _selected.isEmpty ? '点卡片选择番剧' : '已选 ${_selected.length} 部',
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                const Spacer(),
                if (_selected.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(_selected.clear),
                    child: const Text('清空'),
                  ),
                TextButton(
                  onPressed: _toggleSelecting,
                  child: const Text('退出多选'),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  '移到',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final target in targets)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Chip(
                              label: target.$2,
                              onPressed: _selected.isEmpty
                                  ? null
                                  : () => _moveSelected(target.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addTier(BuildContext context) async {
    final name = await promptText(
      context,
      title: '添加档位',
      hint: '例如 S、夯、神作',
      label: '档位名称',
      confirm: '下一步',
    );
    if (name == null || !context.mounted) return;
    final color = await pickTierColor(context, title: '档位颜色');
    if (color == null) return;
    widget.controller.addTier(
      name: name.isEmpty ? '新档位' : name,
      colorValue: color,
    );
  }

  Future<void> _applyPreset(BuildContext context) async {
    final preset = await showFloatingDialog<List<Tier>>(
      context: context,
      child: const _TierPresetDialog(),
    );
    if (preset == null) return;
    widget.controller.applyTierPreset(preset);
  }
}

class _TierPresetDialog extends StatelessWidget {
  const _TierPresetDialog();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return AlertDialog(
      title: '档位预设',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '会按原档位顺序替换名称和颜色，已有的分档尽量保留。',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(Tier.defaults()),
            child: const Text('S / A / B / C / D'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(Tier.memePreset()),
            child: const Text('夯 / 顶级 / 人上人 / 一般 / 拉'),
          ),
        ],
      ),
    );
  }
}

class _TierRow extends StatelessWidget {
  const _TierRow({
    required this.controller,
    required this.autoScroll,
    required this.tier,
    required this.label,
    required this.colorValue,
    required this.cardWidth,
    required this.labelWidth,
    required this.collapsed,
    required this.onToggle,
    required this.maxCards,
    required this.expanded,
    required this.onShowMore,
    required this.selecting,
    required this.selectedKeys,
    required this.onSelect,
  });

  final BoardController controller;
  final DragAutoScroller autoScroll;
  final Tier? tier;
  final String label;
  final int colorValue;
  final double cardWidth;
  final double labelWidth;
  final bool collapsed;
  final VoidCallback onToggle;
  final int maxCards;
  final bool expanded;
  final VoidCallback onShowMore;
  final bool selecting;
  final Set<String> selectedKeys;
  final void Function(String key) onSelect;

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    final items = board.itemsInTier(tier?.id);
    final visibleItems = expanded ? items : items.take(maxCards).toList();
    final scheme = context.colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final emptyTierMinHeight = tier == null
        ? 72.0
        : (96 + (textScale - 1) * 24).ceilToDouble();
    final tierColor = Color(colorValue);
    // 档位色可能是浅黄/浅绿，固定白字会看不清；按亮度自动切黑/白。
    final onTierColor = tierColor.computeLuminance() > 0.179
        ? const Color(0xFF1B1C1F)
        : const Color(0xFFFFFFFF);
    final labelContent = Semantics(
      button: true,
      label: '$label 档位，${items.length} 部，${collapsed ? '展开' : '收起'}',
      child: GestureDetector(
        onTap: onToggle,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: labelWidth,
          color: tierColor,
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: onTierColor,
                ),
              ),
              Text(
                '${items.length}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: onTierColor,
                ),
              ),
              if (!collapsed && tier != null)
                PopupAnchor(
                  targetBuilder: (open) => Semantics(
                    button: true,
                    label: '$label 档位设置',
                    child: PressRegion(
                      onTap: open,
                      shape: AppShape.sm,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: GlyphIcon(
                          Glyphs.more,
                          size: 16,
                          color: onTierColor,
                        ),
                      ),
                    ),
                  ),
                  popupBuilder: (_) => PopupMenu(
                    items: [
                      PopupMenuItem(
                        label: '重命名',
                        glyph: AppGlyphs.edit,
                        onPressed: () => _rename(context),
                      ),
                      PopupMenuItem(
                        label: '改颜色',
                        glyph: AppGlyphs.star,
                        onPressed: () => _changeColor(context),
                      ),
                      PopupMenuItem(
                        label: '上移',
                        glyph: AppGlyphs.up,
                        onPressed: () => controller.moveTier(tier!.id, -1),
                      ),
                      PopupMenuItem(
                        label: '下移',
                        glyph: AppGlyphs.down,
                        onPressed: () => controller.moveTier(tier!.id, 1),
                      ),
                      PopupMenuItem(
                        label: '删除档位',
                        glyph: AppGlyphs.trash,
                        danger: true,
                        onPressed: () => controller.deleteTier(tier!.id),
                      ),
                    ],
                  ),
                ),
              GlyphIcon(
                collapsed ? AppGlyphs.down : AppGlyphs.up,
                size: 14,
                color: onTierColor,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        clipBehavior: Clip.antiAlias,
        // 不再用 IntrinsicHeight：它会先对整个 Wrap 做一次 intrinsic 测量，
        // 档位里番剧一多就会明显卡顿。Stack + Positioned 让色条自然撑满高度。
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: labelWidth),
                Expanded(
                  child: DragTarget<String>(
                    onWillAcceptWithDetails: (details) =>
                        board.itemByKey(details.data)?.tierId != tier?.id,
                    onAcceptWithDetails: (details) {
                      controller.moveItem(details.data, tier?.id, items.length);
                    },
                    builder: (context, candidate, rejected) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        constraints: BoxConstraints(
                          minHeight: collapsed
                              ? 64
                              : (items.isEmpty ? emptyTierMinHeight : 118),
                        ),
                        padding: const EdgeInsets.all(10),
                        color: candidate.isNotEmpty
                            ? scheme.primary.withValues(alpha: 0.08)
                            : const Color(0x00000000),
                        child: collapsed
                            ? GestureDetector(
                                onTap: onToggle,
                                behavior: HitTestBehavior.opaque,
                                child: Center(
                                  child: Text(
                                    '已收起 ${items.length} 部，点击展开',
                                    style: AppTextStyle.footnote
                                        .of(context)
                                        .copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                              )
                            : items.isEmpty
                            ? Center(
                                child: Text(
                                  candidate.isNotEmpty ? '放到「$label」' : '拖到这里',
                                  style: AppTextStyle.footnote
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 12,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < visibleItems.length;
                                        i++
                                      )
                                        _TierCard(
                                          key: ValueKey(
                                            visibleItems[i].ref.key,
                                          ),
                                          controller: controller,
                                          autoScroll: autoScroll,
                                          item: visibleItems[i],
                                          tierId: tier?.id,
                                          index: i,
                                          width: cardWidth,
                                          selecting: selecting,
                                          selected: selectedKeys.contains(
                                            visibleItems[i].ref.key,
                                          ),
                                          onToggle: () =>
                                              onSelect(visibleItems[i].ref.key),
                                        ),
                                    ],
                                  ),
                                  if (visibleItems.length < items.length)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: TextButton(
                                        onPressed: onShowMore,
                                        child: Text(
                                          '显示全部 ${items.length} 部'
                                          '（还有 ${items.length - visibleItems.length} 部）',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      );
                    },
                  ),
                ),
              ],
            ),
            Positioned(left: 0, top: 0, bottom: 0, child: labelContent),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final name = await promptText(
      context,
      title: '重命名档位',
      initial: tier?.name ?? '',
    );
    if (name == null || name.isEmpty) return;
    controller.renameTier(tier!.id, name);
  }

  Future<void> _changeColor(BuildContext context) async {
    final color = await pickTierColor(
      context,
      title: '档位颜色',
      initial: tier?.colorValue ?? 0xFF868E96,
    );
    if (color != null) controller.setTierColor(tier!.id, color);
  }
}

class _TierCard extends StatelessWidget {
  const _TierCard({
    super.key,
    required this.controller,
    required this.autoScroll,
    required this.item,
    required this.tierId,
    required this.index,
    required this.width,
    required this.selecting,
    required this.selected,
    required this.onToggle,
  });

  final BoardController controller;
  final DragAutoScroller autoScroll;
  final BoardItem item;
  final String? tierId;
  final int index;
  final double width;
  final bool selecting;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final card = PosterCard(
      ref: item.ref,
      width: width,
      rate: item.effectiveRate == 0 ? null : item.effectiveRate,
      onTap: selecting
          ? onToggle
          : () => showItemSheet(context, controller, item),
    );
    // 多选时不再挂拖拽，点击只切换选中，避免误触把卡片拖走。
    if (selecting) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          card,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: width * 1.42,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.18)
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? scheme.primary : const Color(0x00000000),
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
          if (selected)
            Positioned(
              top: 5,
              right: 5,
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                child: GlyphIcon(
                  Glyphs.check,
                  size: 14,
                  color: scheme.onPrimary,
                ),
              ),
            ),
        ],
      );
    }
    final dragged = _draggable(context, card);
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != item.ref.key,
      onAcceptWithDetails: (details) {
        controller.moveItem(details.data, tierId, index);
      },
      builder: (context, candidate, rejected) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            dragged,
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
