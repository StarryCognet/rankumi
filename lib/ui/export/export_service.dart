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
import '../../data/local_photo_store.dart';
import '../../data/models/board.dart';
import 'board_layout.dart';
import 'export_renderer.dart';

/// 一张封面可能来自本地照片或网络 URL。
class _CoverSource {
  const _CoverSource(this.key, {this.url, this.localPath});

  final String key;
  final String? url;
  final String? localPath;
}

class ExportException implements Exception {
  ExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ExportRenderResult {
  const ExportRenderResult({
    required this.pageCount,
    required this.missingCovers,
  });

  final int pageCount;
  final int missingCovers;
}

class ExportSaveResult {
  const ExportSaveResult({
    required this.pageCount,
    required this.missingCovers,
    this.path,
  });

  final int pageCount;
  final int missingCovers;
  final String? path;
}

typedef ExportPageConsumer = Future<void> Function(
  Uint8List png,
  int pageIndex,
  int pageCount,
);

/// 导出流程：排版 → 按页拉封面 → 自绘 → PNG。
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

  /// 预览页数同步可得，供首次加载时展示准确的模式和页数。
  static int previewPageCount(Board board) {
    final preview = board.copy();
    preview.style.width = preview.style.width.clamp(720, 1080);
    return BoardLayoutEngine.build(
      preview,
      preview.style,
      maxPageHeight: maxPageHeight,
    ).pageCount;
  }

  /// 顺序渲染每一页，上一页的封面图与 ui.Image 会在回调写入前释放。
  /// [pageHeightLimit] 主要用于小尺寸测试；正常导出使用 [maxPageHeight]。
  static Future<ExportRenderResult> renderPages(
    Board board, {
    required ExportPageConsumer onPage,
    double pageHeightLimit = maxPageHeight,
  }) async {
    final plan = BoardLayoutEngine.build(
      board,
      board.style,
      maxPageHeight: pageHeightLimit,
    );
    return _renderPlan(board, plan, onPage);
  }

  static Future<ExportRenderResult> _renderPlan(
    Board board,
    ExportPlan plan,
    ExportPageConsumer onPage,
  ) async {
    var renderedPages = 0;
    var missingCovers = 0;
    for (var index = 0; index < plan.pages.length; index++) {
      final page = plan.pages[index];
      final pageKeys = {
        for (final section in page.sections)
          for (final card in section.cards) card.key,
      };
      final covers = await _loadCovers(board, onlyKeys: pageKeys);
      missingCovers += board.items
          .where(
            (item) =>
                pageKeys.contains(item.ref.key) &&
                (item.ref.hasLocalCover ||
                    item.ref.coverUrl?.isNotEmpty == true) &&
                !covers.containsKey(item.ref.key),
          )
          .length;

      Uint8List? png;
      try {
        final image = await ExportRenderer.renderPage(
          board: board,
          page: page,
          scale: plan.scale,
          covers: covers,
        );
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data != null) png = data.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      } finally {
        for (final cover in covers.values) {
          cover.dispose();
        }
      }

      if (png != null) {
        await onPage(png, index, plan.pageCount);
        renderedPages++;
      }
    }
    return ExportRenderResult(
      pageCount: renderedPages,
      missingCovers: missingCovers,
    );
  }

  /// 文件名沿用多模式导出的既有规则：单页不带页码，多页追加 1-based 页码。
  static String pageName(Board board, int pageIndex, int pageCount) =>
      pageCount == 1
      ? '${board.title}-${board.mode.label}'
      : '${board.title}-${board.mode.label}-${pageIndex + 1}';

  static List<_ExportJob> _prepareJobs(
    List<Board> boards, {
    double pageHeightLimit = maxPageHeight,
  }) => [
    for (final board in boards)
      _ExportJob(
        board,
        BoardLayoutEngine.build(
          board,
          board.style,
          maxPageHeight: pageHeightLimit,
        ),
      ),
  ];

  static Future<(int, int)> _streamJobs(
    List<_ExportJob> jobs,
    Future<void> Function(Board board, Uint8List png, int index, int pageCount)
    onPage,
  ) async {
    var pageCount = 0;
    var missingCovers = 0;
    for (final job in jobs) {
      final result = await _renderPlan(
        job.board,
        job.plan,
        (png, index, count) => onPage(job.board, png, index, count),
      );
      pageCount += result.pageCount;
      missingCovers += result.missingCovers;
    }
    return (pageCount, missingCovers);
  }

  /// 逐页输出到已选目录，不会累积所有页面的 PNG 字节。
  static Future<ExportSaveResult> saveBoardsToDirectory(
    List<Board> boards, {
    required String directoryPath,
    double pageHeightLimit = maxPageHeight,
  }) async {
    final jobs = _prepareJobs(boards, pageHeightLimit: pageHeightLimit);
    final (pageCount, missingCovers) = await _saveJobsToDirectory(
      jobs,
      directoryPath,
    );
    return ExportSaveResult(
      pageCount: pageCount,
      missingCovers: missingCovers,
      path: directoryPath,
    );
  }

  static Future<(int, int)> _saveJobsToDirectory(
    List<_ExportJob> jobs,
    String directoryPath,
  ) => _streamJobs(jobs, (board, png, index, count) async {
    final name = _baseName(pageName(board, index, count));
    final path = await _availablePath(directoryPath, '$name.png');
    await File(path).writeAsBytes(png, flush: true);
  });

  static Future<String> _availablePath(
    String directoryPath,
    String name,
  ) async {
    var path = p.join(directoryPath, name);
    final extension = p.extension(name);
    final base = p.basenameWithoutExtension(name);
    var suffix = 2;
    while (await File(path).exists()) {
      path = p.join(directoryPath, '$base-$suffix$extension');
      suffix++;
    }
    return path;
  }

  /// 保存到桌面目录或移动端相册；只在单页桌面另存为时保留一页字节。
  static Future<ExportSaveResult> saveBoards(
    List<Board> boards, {
    required String suggestedName,
  }) async {
    final jobs = _prepareJobs(boards);
    final totalPages = jobs.fold<int>(
      0,
      (total, job) => total + job.plan.pageCount,
    );
    if (totalPages == 0) {
      return const ExportSaveResult(pageCount: 0, missingCovers: 0);
    }

    if (isDesktop) {
      if (totalPages == 1) {
        final job = jobs.first;
        final name = pageName(job.board, 0, 1);
        final location = await getSaveLocation(
          acceptedTypeGroups: const [_pngGroup],
          suggestedName: _fileName(name.isEmpty ? suggestedName : name, 'png'),
        );
        if (location == null) {
          return const ExportSaveResult(pageCount: 0, missingCovers: 0);
        }
        final path = _ensureExtension(location.path, 'png');
        final (pageCount, missingCovers) = await _streamJobs(
          jobs,
          (board, png, index, count) =>
              File(path).writeAsBytes(png, flush: true),
        );
        return ExportSaveResult(
          pageCount: pageCount,
          missingCovers: missingCovers,
          path: path,
        );
      }

      final directory = await getDirectoryPath(confirmButtonText: '选择保存文件夹');
      if (directory == null) {
        return const ExportSaveResult(pageCount: 0, missingCovers: 0);
      }
      final (pageCount, missingCovers) = await _saveJobsToDirectory(
        jobs,
        directory,
      );
      return ExportSaveResult(
        pageCount: pageCount,
        missingCovers: missingCovers,
        path: directory,
      );
    }

    var access = await Gal.hasAccess();
    if (!access) access = await Gal.requestAccess();
    if (!access) throw ExportException('没有相册权限，无法保存图片。');

    try {
      final (pageCount, missingCovers) = await _streamJobs(
        jobs,
        (board, png, index, count) => Gal.putImageBytes(
          png,
          name: _baseName(pageName(board, index, count)),
        ),
      );
      return ExportSaveResult(
        pageCount: pageCount,
        missingCovers: missingCovers,
      );
    } on GalException catch (error) {
      throw ExportException('保存到相册失败：${error.type.message}');
    }
  }

  /// 分享时仅保留临时文件路径；分享面板关闭后递归清理本次文件夹。
  static Future<ExportSaveResult> shareBoards(
    List<Board> boards, {
    required String suggestedName,
  }) async {
    final jobs = _prepareJobs(boards);
    if (jobs.every((job) => job.plan.pageCount == 0)) {
      return const ExportSaveResult(pageCount: 0, missingCovers: 0);
    }
    final temporaryDirectory = await getTemporaryDirectory();
    final shareDirectory = await Directory(
      p.join(temporaryDirectory.path, 'rankumi-export-'),
    ).createTemp();
    try {
      final files = <XFile>[];
      final fileNames = <String>[];
      final (pageCount, missingCovers) = await _streamJobs(jobs, (
        board,
        png,
        index,
        count,
      ) async {
        final rawName = pageName(board, index, count);
        final name =
            '${_baseName(rawName.isEmpty ? suggestedName : rawName)}.png';
        final path = await _availablePath(shareDirectory.path, name);
        await File(path).writeAsBytes(png, flush: true);
        final actualName = p.basename(path);
        files.add(XFile(path, mimeType: 'image/png'));
        fileNames.add(actualName);
      });
      if (files.isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(
            files: files,
            fileNameOverrides: fileNames,
            text: '来自 $kAppFullName',
          ),
        );
      }
      return ExportSaveResult(
        pageCount: pageCount,
        missingCovers: missingCovers,
      );
    } finally {
      if (await shareDirectory.exists()) {
        await shareDirectory.delete(recursive: true);
      }
    }
  }

  static Future<Map<String, ui.Image>> _loadCovers(
    Board board, {
    Set<String>? onlyKeys,
  }) async {
    final entries = <_CoverSource>[];
    for (final item in board.items) {
      if (onlyKeys != null && !onlyKeys.contains(item.ref.key)) continue;
      final local = item.ref.localCover;
      if (local != null && local.isNotEmpty) {
        entries.add(_CoverSource(item.ref.key, localPath: local));
        continue;
      }
      final url = item.ref.coverUrl;
      if (url != null && url.isNotEmpty) {
        entries.add(_CoverSource(item.ref.key, url: url));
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
          final bytes = entry.localPath != null
              ? await LocalPhotoStore.instance.read(entry.localPath!)
              : await cache
                    .getSingleFile(
                      entry.url!,
                      headers: const {
                        'User-Agent': kUserAgent,
                        'Referer': kBilibiliReferer,
                      },
                    )
                    .then((file) => file.readAsBytes());
          if (bytes == null || bytes.isEmpty) continue;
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

class _ExportJob {
  const _ExportJob(this.board, this.plan);

  final Board board;
  final ExportPlan plan;
}
