import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/local_photo_store.dart';
import '../../data/models/anime_ref.dart';

/// 统一的封面渲染：用户上传的本地照片优先，否则走网络封面。
///
/// 分级/评分/数字/对决/详情/全部番剧都使用它，避免每个页面各写一套判断。
class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.ref,
    required this.cacheWidth,
    required this.placeholder,
    this.fit = BoxFit.cover,
    this.fadeInDuration = Duration.zero,
    this.httpHeaders = const {
      'User-Agent': kUserAgent,
      'Referer': kBilibiliReferer,
    },
  });

  final AnimeRef ref;
  final int cacheWidth;
  final Widget placeholder;
  final BoxFit fit;
  final Duration fadeInDuration;
  final Map<String, String> httpHeaders;

  @override
  Widget build(BuildContext context) {
    final local = ref.localCover;
    if (local != null && local.isNotEmpty) {
      final file = LocalPhotoStore.instance.fileFor(local);
      return Image.file(
        file,
        fit: fit,
        cacheWidth: cacheWidth,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) return placeholder;
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: coverUrlForWidth(url, cacheWidth),
      fit: fit,
      memCacheWidth: cacheWidth,
      httpHeaders: httpHeaders,
      fadeInDuration: fadeInDuration,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}
