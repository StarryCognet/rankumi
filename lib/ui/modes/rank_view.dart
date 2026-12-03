import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// 数字榜：一条 1→N 的有序列表，拖动即换名次。
class RankView extends StatelessWidget {
  const RankView({
    super.key,
    required this.controller,
    this.coverScale = 1.0,
  });

  final BoardController controller;

  /// 封面缩放：1.0 为默认大小，范围 0.6–1.6。
  final double coverScale;

  @override
  Widget build(BuildContext context) {
    final items = controller.board.items;
    final scheme = context.colorScheme;
    return PrismReorderableListView(
      padding: EdgeInsets.fromLTRB(14, 4, 14, context.bottomInset + 24),
      header: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: Text(
          '按住右侧手柄拖动排序，第 1 名就是你最推荐的那部。',
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
      itemCount: items.length,
      onReorderItem: controller.reorderRankItem,
      proxyDecorator: (child, index, animation) => child,
      itemBuilder: (context, index) {
        final item = items[index];
        final top = index < 3;
        return DecorationListItem(
          key: ValueKey(item.ref.key),
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '${index + 1}',
                  style: AppTextStyle.title3
                      .of(context, emphasized: top)
                      .copyWith(
                        color: top ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                ),
              ),
              _Thumb(ref: item.ref, scale: coverScale.clamp(0.6, 1.6)),
            ],
          ),
          title: Text(
            item.ref.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
          subtitle: Text(
            _metaOf(item),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.effectiveRate > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: kBrandAmber,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${item.effectiveRate}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1B1C1F),
                    ),
                  ),
                ),
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  child: GlyphIcon(
                    Glyphs.dragHandle,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          onPressed: () => showItemSheet(context, controller, item),
        );
      },
    );
  }

  static String _metaOf(BoardItem item) {
    final parts = <String>[
      if (item.ref.bangumiScore != null)
        'Bangumi ${item.ref.bangumiScore!.toStringAsFixed(1)}',
      if (item.ref.bilibiliScore != null)
        'B站 ${item.ref.bilibiliScore!.toStringAsFixed(1)}',
      if (item.ref.eps != null) '${item.ref.eps} 话',
    ];
    return parts.isEmpty ? '暂无评分信息' : parts.join(' · ');
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.ref, required this.scale});

  final AnimeRef ref;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    final width = 40 * scale;
    final height = 56 * scale;
    final cacheWidth = coverMemCacheWidth(context, width);
    return ClipRRect(
      borderRadius: BorderRadius.circular(7 * scale),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null || url.isEmpty
            ? CoverPlaceholder(title: ref.displayTitle)
            : CachedNetworkImage(
                cacheManager: rankumiCacheManager,
                imageUrl: coverUrlForWidth(url, cacheWidth),
                fit: BoxFit.cover,
                memCacheWidth: cacheWidth,
                httpHeaders: const {
                  'User-Agent': kUserAgent,
                  'Referer': kBilibiliReferer,
                },
                placeholder: (_, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
                errorWidget: (_, _, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
              ),
      ),
    );
  }
}
