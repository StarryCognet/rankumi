import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import 'poster_card.dart';

/// Bangumi 客户端里统一的远程图片（封面/头像/人物）。
class BangumiImage extends StatelessWidget {
  const BangumiImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.logicalWidth = 160,
    this.placeholderText = '',
    this.fadeIn = true,
  });

  final String? url;
  final BoxFit fit;
  final double logicalWidth;
  final String placeholderText;
  final bool fadeIn;

  @override
  Widget build(BuildContext context) {
    final value = url?.trim() ?? '';
    final placeholder = CoverPlaceholder(title: placeholderText);
    if (value.isEmpty) return placeholder;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (logicalWidth * dpr).round().clamp(80, 1000);
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: coverUrlForWidth(value, cacheWidth),
      fit: fit,
      memCacheWidth: cacheWidth,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      fadeInDuration: fadeIn
          ? const Duration(milliseconds: 120)
          : Duration.zero,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

class BangumiAvatar extends StatelessWidget {
  const BangumiAvatar({
    super.key,
    required this.url,
    this.size = 44,
    this.label = '',
  });

  final String url;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: BangumiImage(
          url: url,
          logicalWidth: size,
          placeholderText: label,
        ),
      ),
    );
  }
}
