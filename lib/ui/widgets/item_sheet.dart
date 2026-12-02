import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../dialogs.dart';
import '../glyphs.dart';
import '../pages/bangumi/subject_detail_page.dart';
import 'poster_card.dart';

/// 条目详情弹层：改分、移除、打开来源。
Future<void> showItemSheet(
  BuildContext context,
  BoardController controller,
  BoardItem item,
) {
  return showSheet<void>(
    context: context,
    builder: (sheetContext) {
      return ListenableBuilder(
        listenable: controller,
        builder: (sheetContext, _) {
          final current = controller.board.itemByKey(item.ref.key) ?? item;
          final scheme = sheetContext.colorScheme;
          return PrismScaffold(
            bar: PreferredSize(
              preferredSize: const Size.fromHeight(sheetToolbarHeight),
              child: AppBar(
                toolbarHeight: sheetToolbarHeight,
                leading: IconButton(
                  icon: const GlyphIcon(Glyphs.close),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
                title: const Text('条目详情'),
              ),
            ),
            body: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                sheetContext.contentTopPadding,
                20,
                sheetContext.bottomInset + 24,
              ),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 96,
                        height: 136,
                        child: _Cover(ref: current.ref),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            current.ref.displayTitle,
                            style: AppTextStyle.headline.of(sheetContext),
                          ),
                          if (current.ref.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              current.ref.subtitle,
                              style: AppTextStyle.footnote
                                  .of(sheetContext)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              if (current.ref.bangumiScore != null)
                                _Meta(
                                  'Bangumi ${current.ref.bangumiScore!.toStringAsFixed(1)}',
                                ),
                              if (current.ref.bilibiliScore != null)
                                _Meta(
                                  'B站 ${current.ref.bilibiliScore!.toStringAsFixed(1)}',
                                ),
                              if (current.ref.eps != null)
                                _Meta('${current.ref.eps} 话'),
                              if (current.ref.date != null)
                                _Meta(current.ref.date!),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('我的评分', style: AppTextStyle.headline.of(sheetContext)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (var rate = 10; rate >= 1; rate--)
                      Chip(
                        label: '$rate',
                        selected: current.effectiveRate == rate,
                        onPressed: () => controller.setRate(
                          current.ref.key,
                          current.effectiveRate == rate ? null : rate,
                        ),
                      ),
                    Chip(
                      label: '未评',
                      selected: current.effectiveRate == 0,
                      onPressed: () =>
                          controller.setRate(current.ref.key, null),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text('短评 / 备注', style: AppTextStyle.headline.of(sheetContext)),
                    const Spacer(),
                    TextButton(
                      onPressed: () async {
                        final note = await promptLongText(
                          sheetContext,
                          title: '短评 / 备注',
                          initial: current.note ?? '',
                          hint: '写一句你对这部番的看法，只保存在本机',
                        );
                        if (note == null) return;
                        controller.setNote(current.ref.key, note);
                      },
                      child: Text(current.note == null ? '添加' : '编辑'),
                    ),
                  ],
                ),
                if (current.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      current.note!,
                      style: AppTextStyle.body
                          .of(sheetContext)
                          .copyWith(color: scheme.onSurfaceVariant, height: 1.5),
                    ),
                  )
                else
                  Text(
                    '还没有写短评。',
                    style: AppTextStyle.caption1
                        .of(sheetContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (controller.board.mode == BoardMode.tier) ...[
                  const SizedBox(height: 18),
                  Text('移动到档位', style: AppTextStyle.headline.of(sheetContext)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final tier in controller.board.tiers)
                        Chip(
                          label: tier.name,
                          selected: current.tierId == tier.id,
                          onPressed: () => controller.moveItem(
                            current.ref.key,
                            tier.id,
                            controller.board.itemsInTier(tier.id).length,
                          ),
                        ),
                      Chip(
                        label: '未分级',
                        selected: current.tierId == null,
                        onPressed: () => controller.moveItem(
                          current.ref.key,
                          null,
                          controller.board.itemsInTier(null).length,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '也可以长按封面拖到目标档位。',
                    style: AppTextStyle.caption2
                        .of(sheetContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (controller.board.mode == BoardMode.rank) ...[
                  const SizedBox(height: 18),
                  Text('调整名次', style: AppTextStyle.headline.of(sheetContext)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      OutlinedButton(
                        onPressed: () =>
                            controller.moveItemBy(current.ref.key, -9999),
                        child: const Text('置顶'),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            controller.moveItemBy(current.ref.key, -1),
                        child: const Text('上移'),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            controller.moveItemBy(current.ref.key, 1),
                        child: const Text('下移'),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            controller.moveItemBy(current.ref.key, 9999),
                        child: const Text('置底'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                generateSection(
                  items: [
                    if (current.ref.bangumiId != null)
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.info),
                        title: const Text('查看 Bangumi 详情'),
                        subtitle: const Text('简介、评分分布、关联条目与短评'),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          BaseNavigator.push<void>(
                            context,
                            SubjectDetailPage(
                              subjectId: current.ref.bangumiId!,
                              initialTitle: current.ref.displayTitle,
                              boardController: controller,
                              boardItemKey: current.ref.key,
                            ),
                          );
                        },
                      ),
                    if (current.ref.url != null)
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.link),
                        title: const Text('打开来源'),
                        onPressed: () => launchUrl(
                          Uri.parse(current.ref.url!),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                    DecorationListItem(
                      leading: const GlyphIcon(
                        AppGlyphs.trash,
                        color: Color(0xFFFF453A),
                      ),
                      title: const Text(
                        '从谱里移除',
                        style: TextStyle(color: Color(0xFFFF453A)),
                      ),
                      onPressed: () {
                        controller.removeItem(current.ref.key);
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) {
      return CoverPlaceholder(title: ref.displayTitle);
    }
    final cacheWidth = coverMemCacheWidth(context, 96);
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: coverUrlForWidth(url, cacheWidth),
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyle.caption1
          .of(context)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}
