import 'dart:math' as math;

/// 把封面 URL 改写成「按目标宽度返回的小图」，减少下载和解码开销。
///
/// - Bangumi `lain.bgm.tv`：官方支持 `/r/{width}/pic/cover/...` 缩放前缀，
///   width 取 100/200/400/800。
/// - B 站 `hdslb.com` / `biliimg.com`：支持 `@240w.webp` 形式的图片处理参数。
///
/// 只用于列表/卡片缩略图；导出 PNG 仍然使用原始大图。
String coverUrlForWidth(String url, int targetWidthPx) {
  if (url.isEmpty) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  final target = targetWidthPx.clamp(64, 800);
  final host = uri.host.toLowerCase();

  if (host.contains('lain.bgm.tv')) {
    var path = uri.path;
    // 去掉已有的 /r/200/ 前缀，避免重复叠加。
    path = path.replaceFirst(RegExp(r'^/r/\d+/'), '/');
    if (!path.startsWith('/pic/cover/')) return url;
    final size = target <= 100
        ? 100
        : (target <= 240 ? 200 : (target <= 480 ? 400 : 800));
    return uri
        .replace(
          path: '/r/$size$path',
          query: uri.query.isEmpty ? null : uri.query,
        )
        .toString();
  }

  if (host.contains('hdslb.com') || host.contains('biliimg.com')) {
    final queryIndex = url.indexOf('?');
    final hashIndex = url.indexOf('#');
    final cut = switch ((queryIndex, hashIndex)) {
      (-1, -1) => url.length,
      (-1, _) => hashIndex,
      (_, -1) => queryIndex,
      _ => math.min(queryIndex, hashIndex),
    };
    var main = url.substring(0, cut);
    final suffix = url.substring(cut);
    // 去掉已有的 @xxx 处理参数。
    final at = main.lastIndexOf('@');
    if (at >= 0) main = main.substring(0, at);
    return '$main@${target}w.webp$suffix';
  }

  return url;
}
