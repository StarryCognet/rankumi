import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../theme.dart';

/// 按实际显示宽度限制解码尺寸，避免一屏几百张封面按原图解码吃满内存。
int coverMemCacheWidth(BuildContext context, double logicalWidth) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return (logicalWidth * dpr).round().clamp(96, 900);
}

/// 番剧封面卡片：分级、评分、数字榜共用。
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.ref,
    this.width = 104,
    this.rank,
    this.rate,
    this.showScore = true,
    this.onTap,
    this.trailing,
  });

  final AnimeRef ref;
  final double width;
  final int? rank;
  final int? rate;
  final bool showScore;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final coverHeight = width * 1.42;
    final score = ref.bangumiScore ?? ref.bilibiliScore;
    return SizedBox(
      width: width,
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: width,
                height: coverHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Cover(
                      ref: ref,
                      cacheWidth: coverMemCacheWidth(context, width),
                    ),
                    if (rank != null)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: _Badge(
                          text: '$rank',
                          color: rank! <= 3
                              ? scheme.primary
                              : const Color(0xCC101114),
                          foreground: rank! <= 3
                              ? scheme.onPrimary
                              : const Color(0xFFFFFFFF),
                        ),
                      ),
                    if (rate != null && rate! > 0)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: _Badge(
                          text: '$rate',
                          color: kBrandAmber,
                          foreground: const Color(0xFF1B1C1F),
                        ),
                      ),
                    if (trailing != null)
                      Positioned(right: 4, top: 4, child: trailing!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              ref.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(height: 1.25, color: scheme.onSurface),
            ),
            if (showScore && score != null) ...[
              const SizedBox(height: 2),
              Text(
                '${score.toStringAsFixed(1)} 分',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Cover extends StatefulWidget {
  const _Cover({required this.ref, required this.cacheWidth});

  final AnimeRef ref;
  final int cacheWidth;

  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  late final Key _visibilityKey = UniqueKey();
  bool _visible = false;

  @override
  void didUpdateWidget(covariant _Cover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ref.coverUrl != widget.ref.coverUrl) _visible = false;
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = CoverPlaceholder(title: widget.ref.displayTitle);
    final url = widget.ref.coverUrl;
    if (url == null || url.isEmpty) return placeholder;
    // 分级/评分视图会把同档位所有卡片一次性建出来；如果每张都立刻发请求，
    // 300 部就会瞬间打出 300 个封面请求，把代理和图片解码队列堵死。
    // 只在卡片真正滚进视口后才开始加载，加载过的保持不动。
    return VisibilityDetector(
      key: _visibilityKey,
      onVisibilityChanged: (info) {
        if (!_visible && info.visibleFraction > 0 && mounted) {
          setState(() => _visible = true);
        }
      },
      child: _visible
          ? CachedNetworkImage(
              cacheManager: rankumiCacheManager,
              imageUrl: coverUrlForWidth(url, widget.cacheWidth),
              fit: BoxFit.cover,
              memCacheWidth: widget.cacheWidth,
              httpHeaders: const {
                'User-Agent': kUserAgent,
                'Referer': kBilibiliReferer,
              },
              fadeInDuration: const Duration(milliseconds: 120),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            )
          : placeholder,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.color,
    required this.foreground,
  });

  final String text;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: foreground,
        ),
      ),
    );
  }
}

/// 统一的空封面占位，导出时也用同一套色。
class CoverPlaceholder extends StatelessWidget {
  const CoverPlaceholder({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2030), Color(0xFF3B2620)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        title.isEmpty ? '番' : String.fromCharCode(title.runes.first),
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: Color(0x44FFFFFF),
        ),
      ),
    );
  }
}
