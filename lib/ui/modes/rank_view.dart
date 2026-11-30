import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// 数字榜：一条 1→N 的有序列表，拖动即换名次。
class RankView extends StatelessWidget {
  const RankView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final items = controller.board.items;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                '按住右侧手柄拖动排序，第 1 名就是你最推荐的那部。',
                style: TextStyle(
                  fontSize: 11.5,
                  color: dark ? AppColors.textMuted : Colors.black45,
                ),
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                itemCount: items.length,
                onReorderItem: controller.reorderRankItem,
                buildDefaultDragHandles: false,
                proxyDecorator: (child, index, animation) =>
                    Material(color: Colors.transparent, child: child),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return _RankRow(
                    key: ValueKey(item.ref.key),
                    controller: controller,
                    item: item,
                    index: index,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    super.key,
    required this.controller,
    required this.item,
    required this.index,
  });

  final BoardController controller;
  final BoardItem item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    final top = index < 3;
    final rate = item.effectiveRate;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showItemSheet(context, controller, item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: top ? 22 : 17,
                    fontWeight: FontWeight.w900,
                    color: top ? AppColors.coral : muted,
                  ),
                ),
              ),
              _Thumb(ref: item.ref),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.ref.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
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
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        if (item.ref.bangumiScore != null)
                          _Meta(
                            'Bangumi ${item.ref.bangumiScore!.toStringAsFixed(1)}',
                          ),
                        if (item.ref.bilibiliScore != null)
                          _Meta(
                            'B站 ${item.ref.bilibiliScore!.toStringAsFixed(1)}',
                          ),
                        if (item.ref.eps != null) _Meta('${item.ref.eps} 话'),
                      ],
                    ),
                  ],
                ),
              ),
              if (rate > 0)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.amber,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$rate',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    size: 20,
                    color: muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 44,
        height: 62,
        child: url == null || url.isEmpty
            ? CoverPlaceholder(title: ref.displayTitle)
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                httpHeaders: const {
                  'User-Agent': kUserAgent,
                  'Referer': kBilibiliReferer,
                },
                fadeInDuration: const Duration(milliseconds: 120),
                placeholder: (_, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
                errorWidget: (_, _, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
              ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        color: dark ? AppColors.textMuted : Colors.black45,
      ),
    );
  }
}
