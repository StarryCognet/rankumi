import 'package:flutter/material.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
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
class ScoreView extends StatelessWidget {
  const ScoreView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final board = controller.board;
    final groups = <_ScoreGroupData>[
      for (var rate = 10; rate >= 1; rate--)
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            '按你的 1–10 分分组。把卡片拖到别的分数就会改分，原来的分级档位保持不变。',
            style: TextStyle(
              fontSize: 11.5,
              color: dark ? AppColors.textMuted : Colors.black45,
            ),
          ),
        ),
        for (final group in groups)
          _ScoreGroup(
            key: ValueKey('score-group-${group.rate}'),
            controller: controller,
            group: group,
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
  const _ScoreGroup({super.key, required this.controller, required this.group});

  final BoardController controller;
  final _ScoreGroupData group;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    final rate = group.rate;
    final label = rate == 0 ? '未评分' : '$rate 分';
    final color = scoreColor(rate);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 18,
                decoration: BoxDecoration(
                  color: Color(color),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${group.items.length} 部',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DragTarget<String>(
            onWillAcceptWithDetails: (details) =>
                controller.board.itemByKey(details.data) != null,
            onAcceptWithDetails: (details) => controller.moveItemToRate(
              details.data,
              rate == 0 ? null : rate,
              group.items.length,
            ),
            builder: (context, candidate, rejected) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 62),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: candidate.isNotEmpty
                      ? AppColors.coral.withValues(alpha: 0.07)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: candidate.isNotEmpty
                        ? AppColors.coral.withValues(alpha: 0.5)
                        : Colors.transparent,
                  ),
                ),
                child: group.items.isEmpty
                    ? Center(
                        child: Text(
                          candidate.isNotEmpty ? '放到「$label」' : '拖到这里改分',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: dark ? AppColors.textMuted : Colors.black38,
                          ),
                        ),
                      )
                    : Wrap(
                        spacing: 10,
                        runSpacing: 12,
                        children: [
                          for (var i = 0; i < group.items.length; i++)
                            _ScoreCard(
                              controller: controller,
                              item: group.items[i],
                              index: i,
                              rate: rate,
                            ),
                        ],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.controller,
    required this.item,
    required this.index,
    required this.rate,
  });

  final BoardController controller;
  final BoardItem item;
  final int index;
  final int rate;

  @override
  Widget build(BuildContext context) {
    final card = PosterCard(
      ref: item.ref,
      width: 88,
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
            _draggable(card),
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

  Widget _draggable(Widget card) {
    final feedback = Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.92,
        child: PosterCard(
          ref: item.ref,
          width: 88,
          rate: item.effectiveRate == 0 ? null : item.effectiveRate,
          showScore: false,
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
