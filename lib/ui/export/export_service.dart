import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants.dart';
import '../../core/platform.dart';
import '../../data/cover_cache.dart';
import '../../data/models/board.dart';
import 'board_layout.dart';
import 'export_renderer.dart';

class ExportException implements Exception {
  ExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 导出流程：排版 → 拉封面 → 自绘 → PNG。
/// 桌面用 file_selector 另存为；Android 存相册或走分享面板。
class ExportService {
  static const double maxPageHeight = 12000;

  static const _pngGroup = XTypeGroup(
    label: 'PNG 图片',
    extensions: ['png'],
    mimeTypes: ['image/png'],
  );

  static const _jsonGroup = XTypeGroup(
    label: '番谱 JSON',
    extensions: ['json'],
    mimeTypes: ['application/json'],
  );

  /// 仅生成第一页预览；页数仍由布局引擎计算。
  static Future<(Uint8List?, int)> renderPreview(Board board) async {
    final preview = board.copy();
    preview.style.width = preview.style.width.clamp(720, 1080);
    final plan = BoardLayoutEngine.build(
      preview,
      preview.style,
      maxPageHeight: maxPageHeight,
    );
    if (plan.pages.isEmpty) return (null, 0);
    final covers = await _loadCovers(
      preview,
      onlyKeys: {
        for (final section in plan.pages.first.sections)
          for (final card in section.cards) card.key,
      },
    );
    try {
      final image = await ExportRenderer.renderPage(
        board: preview,
        page: plan.pages.first,
        scale: plan.scale,
        covers: covers,
      );
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return (bytes?.buffer.asUint8List(), plan.pageCount);
      } finally {
        image.dispose();
      }
    } finally {
      for (final cover in covers.values) {
        cover.dispose();
      }
    }
  }

  static Future<List<Uint8List>> renderPngs(
    Board board, {
    void Function(int count)? onMissingCovers,
  }) async {
    final plan = BoardLayoutEngine.build(
      board,
      board.style,
      maxPageHeight: maxPageHeight,
    );
    final covers = await _loadCovers(board);
    if (onMissingCovers != null) {
      final missing = board.items.where((item) =>
        item.ref.coverUrl?.isNotEmpty == true &&
        !covers.containsKey(item.ref.key)).length;
      onMissingCovers(missing);
    }
    final pngs = <Uint8List>[];
    try {
      for (final page in plan.pages) {
        final image = await ExportRenderer.renderPage(
          board: board,
          page: page,
          scale: plan.scale,
          covers: covers,
        );
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data != null) pngs.add(data.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      }
    } finally {
      for (final cover in covers.values) {
        cover.dispose();
      }
    }
    return pngs;
  }

  static Future<Map<String, ui.Image>> _loadCovers(
    Board board, {
    Set<String>? onlyKeys,
  }) async {
    final entries = <MapEntry<String, String>>[];
    for (final item in board.items) {
      if (onlyKeys != null && !onlyKeys.contains(item.ref.key)) continue;
      final url = item.ref.coverUrl;
      if (url != null && url.isNotEmpty) {
        entries.add(MapEntry(item.ref.key, url));
      }
    }
    final images = <String, ui.Image>{};
    if (entries.isEmpty) return images;

    final cache = rankumiCacheManager;
    final targetWidth = ((board.style.width / board.style.columns) * 1.2)
        .round()
        .clamp(240, 900);
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= entries.length) return;
        final entry = entries[index];
        try {
          final file = await cache.getSingleFile(
            entry.value,
            headers: const {
              'User-Agent': kUserAgent,
              'Referer': kBilibiliReferer,
            },
          );
          final bytes = await file.readAsBytes();
          final codec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: targetWidth,
          );
          final frame = await codec.getNextFrame();
          images[entry.key] = frame.image;
          codec.dispose();
        } catch (_) {
          // 单张封面失败就退回占位图，不阻塞整张长图。
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < math.min(4, entries.length); i++) worker(),
    ]);
    return images;
  }

  /// 桌面返回保存路径（取消返回 null）；Android 静默存相册后返回 null。
  ///
  /// [names] 用于多模式导出时给每张图单独命名；不传时沿用
  /// `suggestedName-1.png` 的旧行为。
  static Future<String?> savePngs(
    List<Uint8List> pngs,
    String suggestedName, {
    List<String>? names,
  }) async {
    if (pngs.isEmpty) return null;
    if (!isDesktop) {
      await _savePngsToGallery(pngs, suggestedName, names: names);
      return null;
    }
    if (pngs.length == 1) {
      final name = names?.isNotEmpty == true ? names!.first : suggestedName;
      final location = await getSaveLocation(
        acceptedTypeGroups: const [_pngGroup],
        suggestedName: _fileName(name, 'png'),
      );
      if (location == null) return null;
      final path = _ensureExtension(location.path, 'png');
      await File(path).writeAsBytes(pngs.first, flush: true);
      return path;
    }

    final directory = await getDirectoryPath(confirmButtonText: '选择保存文件夹');
    if (directory == null) return null;
    final base = _baseName(suggestedName);
    for (var i = 0; i < pngs.length; i++) {
      final name = names?.length == pngs.length
          ? _baseName(names![i])
          : '$base-${i + 1}';
      var path = p.join(directory, '$name.png');
      var suffix = 2;
      while (await File(path).exists()) {
        path = p.join(directory, '$name-$suffix.png');
        suffix++;
      }
      await File(path).writeAsBytes(pngs[i], flush: true);
    }
    return directory;
  }

  static Future<void> _savePngsToGallery(
    List<Uint8List> pngs,
    String suggestedName, {
    List<String>? names,
  }) async {
    var access = await Gal.hasAccess();
    if (!access) access = await Gal.requestAccess();
    if (!access) {
      throw ExportException('没有相册权限，无法保存图片。');
    }
    final base = _baseName(suggestedName);
    try {
      for (var i = 0; i < pngs.length; i++) {
        final name = names?.length == pngs.length
            ? _baseName(names![i])
            : '${base}_${i + 1}';
        await Gal.putImageBytes(pngs[i], name: name);
      }
    } on GalException catch (error) {
      throw ExportException('保存到相册失败：${error.type.message}');
    }
  }

  static Future<void> sharePngs(
    List<Uint8List> pngs,
    String suggestedName, {
    List<String>? names,
  }) async {
    if (pngs.isEmpty) return;
    final directory = await getTemporaryDirectory();
    final base = _baseName(suggestedName);
    final files = <XFile>[];
    final fileNames = <String>[];
    for (var i = 0; i < pngs.length; i++) {
      final name = names?.length == pngs.length
          ? '${_baseName(names![i])}.png'
          : '${base}_${i + 1}.png';
      final file = File(p.join(directory.path, name));
      await file.writeAsBytes(pngs[i], flush: true);
      files.add(XFile(file.path, mimeType: 'image/png'));
      fileNames.add(name);
    }
    await SharePlus.instance.share(
      ShareParams(
        files: files,
        fileNameOverrides: fileNames,
        text: '来自 $kAppFullName',
      ),
    );
  }

  /// 桌面：另存为 JSON；移动端：写临时文件后走分享面板。
  static Future<String?> saveJson(String json, String suggestedName) async {
    if (!isDesktop) {
      await shareJson(json, suggestedName);
      return null;
    }
    final location = await getSaveLocation(
      acceptedTypeGroups: const [_jsonGroup],
      suggestedName: _fileName(suggestedName, 'json'),
    );
    if (location == null) return null;
    final path = _ensureExtension(location.path, 'json');
    await File(path).writeAsString(json, flush: true);
    return path;
  }

  static Future<void> shareJson(String json, String suggestedName) async {
    final directory = await getTemporaryDirectory();
    final name = '${_baseName(suggestedName)}.json';
    final file = File(p.join(directory.path, name));
    await file.writeAsString(json, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        fileNameOverrides: [name],
        text: '来自 $kAppFullName',
      ),
    );
  }

  static Future<String?> pickJsonText() async {
    final file = await openFile(acceptedTypeGroups: const [_jsonGroup]);
    if (file == null) return null;
    final length = await file.length();
    if (length > 8 * 1024 * 1024) {
      throw ExportException('JSON 文件超过 8 MB，请确认是不是番谱导出的文件。');
    }
    return file.readAsString();
  }

  static String _baseName(String value) {
    final raw = value.trim().isEmpty ? '番谱' : value.trim();
    final cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length <= 60 ? cleaned : cleaned.substring(0, 60);
  }

  static String _fileName(String base, String extension) =>
      '${_baseName(base)}.$extension';

  static String _ensureExtension(String path, String extension) {
    return path.toLowerCase().endsWith('.$extension')
        ? path
        : '$path.$extension';
  }
}
