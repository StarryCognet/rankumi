import 'package:flutter/material.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// Tiermaker 式分级板：档位可增删改色，卡片可跨档拖拽。
class TierView extends StatelessWidget {
  const TierView({super.key, required this.controller});

  final BoardController controller;

  static const _palette = [
    0xFFFF6B6B,
    0xFFFF922B,
    0xFFFFD43B,
    0xFF69DB7C,
    0xFF38D9A9,
    0xFF4DABF7,
    0xFF9775FA,
    0xFFF06595,
    0xFF868E96,
  ];

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _TierRow(
          controller: controller,
          tier: null,
          label: '未分级',
          color: 0xFF495057,
        ),
        for (final tier in board.tiers)
          _TierRow(
            controller: controller,
            tier: tier,
            label: tier.name,
            color: tier.colorValue,
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _addTier(context),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加档位'),
          ),
        ),
      ],
    );
  }

  Future<void> _addTier(BuildContext context) async {
    final result = await _tierDialog(context, title: '添加档位');
    if (result == null) return;
    controller.addTier(name: result.$1, colorValue: result.$2);
  }
}

Future<(String, int)?> _tierDialog(
  BuildContext context, {
  required String title,
  String initialName = '',
  int initialColor = 0xFF868E96,
}) {
  final nameController = TextEditingController(text: initialName);
  var color = initialColor;
  return showDialog<(String, int)>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '档位名称',
                  hintText: '例如 S、夯、神作',
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '颜色',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in TierView._palette)
                    InkWell(
                      onTap: () => setState(() => color = value),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == value
                                ? Colors.white
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop((
              nameController.text.trim().isEmpty
                  ? '新档位'
                  : nameController.text.trim(),
              color,
            )),
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
}

class _TierRow extends StatelessWidget {
  const _TierRow({
    required this.controller,
    required this.tier,
    required this.label,
    required this.color,
  });

  final BoardController controller;
  final Tier? tier;
  final String label;
  final int color;

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    final items = board.itemsInTier(tier?.id);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 72,
              color: Color(color),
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
                      color: Colors.white,
                    ),
                  ),
                  if (tier != null) ...[
                    const SizedBox(height: 2),
                    SizedBox(
                      height: 24,
                      width: 28,
                      child: PopupMenuButton<String>(
                        tooltip: '档位设置',
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.more_horiz_rounded,
                          size: 16,
                          color: Colors.white70,
                        ),
                        onSelected: (value) => _onTierAction(context, value),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('重命名')),
                          PopupMenuItem(value: 'color', child: Text('改颜色')),
                          PopupMenuItem(value: 'up', child: Text('上移')),
                          PopupMenuItem(value: 'down', child: Text('下移')),
                          PopupMenuItem(value: 'delete', child: Text('删除档位')),
                        ],
                      ),
                    ),
                  ],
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
                        ? AppColors.coral.withValues(alpha: 0.07)
                        : Colors.transparent,
                    child: items.isEmpty
                        ? Center(
                            child: Text(
                              candidate.isNotEmpty ? '放到「$label」' : '拖到这里',
                              style: TextStyle(
                                fontSize: 12,
                                color: dark
                                    ? AppColors.textMuted
                                    : Colors.black38,
                              ),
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
    );
  }

  Future<void> _onTierAction(BuildContext context, String action) async {
    final current = tier;
    if (current == null) return;
    switch (action) {
      case 'rename':
        final result = await _tierDialog(
          context,
          title: '重命名档位',
          initialName: current.name,
          initialColor: current.colorValue,
        );
        if (result != null) {
          controller.renameTier(current.id, result.$1);
          if (result.$2 != current.colorValue) {
            controller.setTierColor(current.id, result.$2);
          }
        }
      case 'color':
        final result = await _tierDialog(
          context,
          title: '档位颜色',
          initialName: current.name,
          initialColor: current.colorValue,
        );
        if (result != null) controller.setTierColor(current.id, result.$2);
      case 'up':
        controller.moveTier(current.id, -1);
      case 'down':
        controller.moveTier(current.id, 1);
      case 'delete':
        controller.deleteTier(current.id);
    }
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
                    color: AppColors.coral,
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
    final feedback = Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.92,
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
