import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/board_controller.dart';
import '../dialogs.dart';
import '../glyphs.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// 分级板：档位可增删改色，卡片可跨档拖拽。
class TierView extends StatelessWidget {
  const TierView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    return ListView(
      padding: EdgeInsets.fromLTRB(14, 4, 14, context.bottomInset + 24),
      children: [
        _TierRow(
          controller: controller,
          tier: null,
          label: '未分级',
          colorValue: 0xFF495057,
        ),
        for (final tier in board.tiers)
          _TierRow(
            controller: controller,
            tier: tier,
            label: tier.name,
            colorValue: tier.colorValue,
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TonalButton(
              glyph: AppGlyphs.add,
              label: '添加档位',
              onPressed: () => _addTier(context),
            ),
          ),
        ),
      ],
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
    controller.addTier(name: name.isEmpty ? '新档位' : name, colorValue: color);
  }
}

class _TierRow extends StatelessWidget {
  const _TierRow({
    required this.controller,
    required this.tier,
    required this.label,
    required this.colorValue,
  });

  final BoardController controller;
  final Tier? tier;
  final String label;
  final int colorValue;

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    final items = board.itemsInTier(tier?.id);
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 74,
                color: Color(colorValue),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFFFFF),
                      ),
                    ),
                    if (tier != null)
                      PopupAnchor(
                        targetBuilder: (open) => IconButton(
                          icon: const GlyphIcon(
                            Glyphs.more,
                            size: 16,
                            color: Color(0xBBFFFFFF),
                          ),
                          onPressed: open,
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
                              onPressed: () =>
                                  controller.moveTier(tier!.id, -1),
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
                  ],
                ),
              ),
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
                      constraints: const BoxConstraints(minHeight: 132),
                      padding: const EdgeInsets.all(10),
                      color: candidate.isNotEmpty
                          ? scheme.primary.withValues(alpha: 0.08)
                          : const Color(0x00000000),
                      child: items.isEmpty
                          ? Center(
                              child: Text(
                                candidate.isNotEmpty ? '放到「$label」' : '拖到这里',
                                style: AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            )
                          : Wrap(
                              spacing: 10,
                              runSpacing: 12,
                              children: [
                                for (var i = 0; i < items.length; i++)
                                  _TierCard(
                                    controller: controller,
                                    item: items[i],
                                    tierId: tier?.id,
                                    index: i,
                                  ),
                              ],
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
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
    required this.controller,
    required this.item,
    required this.tierId,
    required this.index,
  });

  final BoardController controller;
  final BoardItem item;
  final String? tierId;
  final int index;

  @override
  Widget build(BuildContext context) {
    final card = PosterCard(
      ref: item.ref,
      rate: item.effectiveRate == 0 ? null : item.effectiveRate,
      onTap: () => showItemSheet(context, controller, item),
    );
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
          width: 104,
          rate: item.effectiveRate == 0 ? null : item.effectiveRate,
        ),
      ),
    );
    if (isDesktop) {
      return Draggable<String>(
        data: item.ref.key,
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.25, child: card),
        child: card,
      );
    }
    return LongPressDraggable<String>(
      data: item.ref.key,
      delay: const Duration(milliseconds: 160),
      feedback: feedback,
      childWhenDragging: Opacity(opacity: 0.25, child: card),
      child: card,
    );
  }
}
