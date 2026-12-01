import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/constants.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../dialogs.dart';
import '../glyphs.dart';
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
    final scheme = context.colorScheme;
    final count = controller.board.items.length;
    final enough = count >= 2;
    final estimate = enough
        ? math.max(1, (count * (math.log(count) / math.ln2)).ceil())
        : 0;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 24, 24, context.bottomInset + 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Surface(
            color: SurfaceLevel.card.colorOf(scheme),
            shape: AppShape.xl,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: GlyphIcon(
                      AppGlyphs.compare,
                      size: 34,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '两两对决',
                    style: AppTextStyle.title2.of(context, emphasized: true),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '每次只给你两部番，选更喜欢的那个。比较次数大约是 n log n，'
                    '排完会写回「数字」榜的全序。',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.callout
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _StatPill(text: '$count 部待排'),
                      if (enough) _StatPill(text: '预计 $estimate 次选择'),
                      const _StatPill(text: '随时可中断'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: enough ? () => controller.startDuel() : null,
                    icon: const GlyphIcon(AppGlyphs.play, size: 18),
                    label: Text(enough ? '开始对决' : '至少需要 2 部'),
                  ),
                  if (enough) ...[
                    const SizedBox(height: 10),
                    Text(
                      '顺序会被打乱，避免被现有名次带偏。',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: AppTextStyle.caption1
            .of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _DuelRunning extends StatelessWidget {
  const _DuelRunning({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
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
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '已排好 $placed / $total',
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '比较 ${duel.comparisons} 次',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: total == 0 ? 0 : placed / total),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 600) {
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
        Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, context.bottomInset + 12),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: controller.skipDuel,
                icon: const GlyphIcon(AppGlyphs.skip, size: 17),
                label: const Text('跳过这部'),
              ),
              TextButton.icon(
                onPressed: controller.canUndo ? controller.undo : null,
                icon: const GlyphIcon(AppGlyphs.undo, size: 17),
                label: const Text('撤销上一次'),
              ),
              TextButton(
                onPressed: () => _confirmRestart(context),
                child: const Text('重新开始'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmRestart(BuildContext context) async {
    final confirmed = await confirmDialog(
      context,
      title: '重新开始对决？',
      message: '当前进度会清空，已排好的顺序不会写回。',
      confirm: '重新开始',
      destructive: true,
    );
    if (confirmed) controller.restartDuel();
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
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.xl,
      child: PressRegion(
        onTap: onPick,
        shape: AppShape.xl,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          side,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: scheme.onPrimary,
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
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
              if (item.ref.subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  item.ref.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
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
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  if (item.ref.bilibiliScore != null)
                    Text(
                      'B站 ${item.ref.bilibiliScore!.toStringAsFixed(1)}',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  if (item.effectiveRate > 0)
                    Text(
                      '我的 ${item.effectiveRate} 分',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onPick,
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
      cacheManager: rankumiCacheManager,
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: coverMemCacheWidth(context, 320),
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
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
    final scheme = context.colorScheme;
    final items = controller.board.items;
    final comparisons = controller.board.duel.comparisons;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 24, 24, context.bottomInset + 24),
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
                    color: scheme.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: GlyphIcon(
                    Glyphs.check,
                    size: 34,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '对决完成',
                textAlign: TextAlign.center,
                style: AppTextStyle.title2.of(context, emphasized: true),
              ),
              const SizedBox(height: 6),
              Text(
                '${items.length} 部全序已写回，用了 $comparisons 次比较。',
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              Surface(
                color: SurfaceLevel.card.colorOf(scheme),
                shape: AppShape.lg,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '前 ${math.min(10, items.length)} 名',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < math.min(10, items.length); i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: Text(
                                  '${i + 1}',
                                  style: AppTextStyle.subheadline
                                      .of(context, emphasized: i < 3)
                                      .copyWith(
                                        color: i < 3
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  items[i].ref.displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.subheadline.of(context),
                                ),
                              ),
                              if (items[i].effectiveRate > 0)
                                Text(
                                  '${items[i].effectiveRate} 分',
                                  style: AppTextStyle.caption1
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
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
                    icon: const GlyphIcon(AppGlyphs.list, size: 17),
                    label: const Text('查看数字榜'),
                  ),
                  OutlinedButton.icon(
                    onPressed: controller.restartDuel,
                    icon: const GlyphIcon(AppGlyphs.refresh, size: 17),
                    label: const Text('再来一次'),
                  ),
                  TextButton(
                    onPressed: controller.canUndo ? controller.undo : null,
                    child: const Text('撤销'),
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
