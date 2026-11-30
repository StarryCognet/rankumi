import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../data/models/anime_ref.dart';
import '../theme.dart';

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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final coverHeight = width * 1.42;
    final score = ref.bangumiScore ?? ref.bilibiliScore;
    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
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
                      _Cover(ref: ref),
                      if (rank != null)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: _Badge(
                            text: '$rank',
                            color: rank! <= 3
                                ? AppColors.coral
                                : Colors.black.withValues(alpha: 0.62),
                          ),
                        ),
                      if (rate != null && rate! > 0)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: _Badge(
                            text: '$rate',
                            color: AppColors.amber,
                            foreground: Colors.black,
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
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
              if (showScore && score != null) ...[
                const SizedBox(height: 2),
                Text(
                  '${score.toStringAsFixed(1)} 分',
                  style: TextStyle(
                    fontSize: 11,
                    color: dark ? AppColors.textMuted : Colors.black45,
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

class _Cover extends StatelessWidget {
  const _Cover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2030), Color(0xFF3B2620)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        ref.displayTitle.characters.first,
        style: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: Colors.white24,
        ),
      ),
    );
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) return placeholder;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.color,
    this.foreground = Colors.white,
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
        borderRadius: BorderRadius.circular(6),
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
        title.isEmpty ? '番' : title.characters.first,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: Colors.white24,
        ),
      ),
    );
  }
}
