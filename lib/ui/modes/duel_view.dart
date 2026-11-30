import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import '../widgets/poster_card.dart';

/// 两两对决：二分插入排出全序，结果写回 items 顺序。
class DuelView extends StatelessWidget {
  const DuelView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final duel = controller.board.duel;
    if (duel.finished) return _DuelFinished(controller: controller);
    if (!duel.active) return _DuelIdle(controller: controller);
    return _DuelRunning(controller: controller);
  }
}

class _DuelIdle extends StatelessWidget {
  const _DuelIdle({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final count = controller.board.items.length;
    final enough = count >= 2;
    final estimate = enough
        ? math.max(1, (count * (math.log(count) / math.ln2)).ceil())
        : 0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.coral, AppColors.amber],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(
                  Icons.compare_arrows_rounded,
                  size: 38,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '两两对决',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                '每次只给你两部番，选更喜欢的那个。'
                '比较次数大约是 n log n，排完会写回「数字」榜的全序。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: dark ? AppColors.textMuted : Colors.black54,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  _StatPill(
                    icon: Icons.movie_filter_outlined,
                    text: '$count 部待排',
                  ),
                  if (enough)
                    _StatPill(
                      icon: Icons.touch_app_outlined,
                      text: '预计 $estimate 次选择',
                    ),
                  const _StatPill(
                    icon: Icons.pause_circle_outline_rounded,
                    text: '随时可中断',
                  ),
                ],
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: enough ? () => controller.startDuel() : null,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(enough ? '开始对决' : '至少需要 2 部'),
              ),
              if (enough) ...[
                const SizedBox(height: 8),
                Text(
                  '顺序会被打乱，避免被现有名次带偏。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: dark ? AppColors.textMuted : Colors.black38,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurfaceAlt : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.coral),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: dark ? AppColors.textMuted : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuelRunning extends StatelessWidget {
  const _DuelRunning({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final duel = controller.board.duel;
    final a = controller.duelItemA;
    final b = controller.duelItemB;
    final total = controller.board.items.length;
    final placed = duel.sorted.length.clamp(0, total);
    if (a == null || b == null) {
      return _DuelIdle(controller: controller);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '已排好 $placed / $total',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: dark ? AppColors.text : AppColors.textDark,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '比较 ${duel.comparisons} 次',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: dark ? AppColors.textMuted : Colors.black45,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : placed / total,
                  minHeight: 6,
                  backgroundColor: dark
                      ? AppColors.inkSurfaceAlt
                      : Colors.black12,
                  color: AppColors.coral,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 720) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: _DuelCard(
                          controller: controller,
                          item: a,
                          side: 'A',
                          onPick: () => controller.chooseDuel(true),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _DuelCard(
                          controller: controller,
                          item: b,
                          side: 'B',
                          onPick: () => controller.chooseDuel(false),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                children: [
                  SizedBox(
                    height: 420,
                    child: _DuelCard(
                      controller: controller,
                      item: a,
                      side: 'A',
                      onPick: () => controller.chooseDuel(true),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 420,
                    child: _DuelCard(
                      controller: controller,
                      item: b,
                      side: 'B',
                      onPick: () => controller.chooseDuel(false),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: controller.skipDuel,
                  icon: const Icon(Icons.skip_next_rounded, size: 18),
                  label: const Text('跳过这部'),
                ),
                TextButton.icon(
                  onPressed: controller.canUndo ? controller.undo : null,
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('撤销上一次'),
                ),
                TextButton.icon(
                  onPressed: () => _confirmRestart(context),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('重新开始'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmRestart(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('重新开始对决？'),
        content: const Text('当前进度会清空，已排好的顺序不会写回。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('重新开始'),
          ),
        ],
      ),
    );
    if (confirmed == true) controller.restartDuel();
  }
}

class _DuelCard extends StatelessWidget {
  const _DuelCard({
    required this.controller,
    required this.item,
    required this.side,
    required this.onPick,
  });

  final BoardController controller;
  final BoardItem item;
  final String side;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    return Material(
      color: dark ? AppColors.inkSurface : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onPick,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: dark ? AppColors.inkLine : AppColors.paperLine,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Center(
                      child: AspectRatio(
                        aspectRatio: 1 / 1.42,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: _DuelCover(ref: item.ref),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.coral,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          side,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                item.ref.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
              if (item.ref.subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  item.ref.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  if (item.ref.bangumiScore != null)
                    Text(
                      'Bangumi ${item.ref.bangumiScore!.toStringAsFixed(1)}',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  if (item.ref.bilibiliScore != null)
                    Text(
                      'B站 ${item.ref.bilibiliScore!.toStringAsFixed(1)}',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  if (item.effectiveRate > 0)
                    Text(
                      '我的 ${item.effectiveRate} 分',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.coral,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: onPick,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.coral.withValues(alpha: 0.15),
                    foregroundColor: AppColors.coral,
                  ),
                  child: const Text('这部更好'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuelCover extends StatelessWidget {
  const _DuelCover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) {
      return CoverPlaceholder(title: ref.displayTitle);
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}

class _DuelFinished extends StatelessWidget {
  const _DuelFinished({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    final items = controller.board.items;
    final comparisons = controller.board.duel.comparisons;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.coral.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 34,
                    color: AppColors.coral,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '对决完成',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                '${items.length} 部全序已写回，用了 $comparisons 次比较。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                decoration: BoxDecoration(
                  color: dark ? AppColors.inkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: dark ? AppColors.inkLine : AppColors.paperLine,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '前 ${math.min(10, items.length)} 名',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < math.min(10, items.length); i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: i < 3 ? AppColors.coral : muted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                items[i].ref.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: dark
                                      ? AppColors.text
                                      : AppColors.textDark,
                                ),
                              ),
                            ),
                            if (items[i].effectiveRate > 0)
                              Text(
                                '${items[i].effectiveRate} 分',
                                style: TextStyle(fontSize: 11.5, color: muted),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => controller.setMode(BoardMode.rank),
                    icon: const Icon(
                      Icons.format_list_numbered_rounded,
                      size: 18,
                    ),
                    label: const Text('查看数字榜'),
                  ),
                  OutlinedButton.icon(
                    onPressed: controller.restartDuel,
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: const Text('再来一次'),
                  ),
                  TextButton.icon(
                    onPressed: controller.canUndo ? controller.undo : null,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('撤销'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
