import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'models/anime_ref.dart';

const _uuid = Uuid();

/// 用户上传的本地照片。
///
/// 照片会复制进应用数据目录（`local_covers/`），条目里只保存相对路径；
/// 这样原文件被移动或删除都不影响，换机恢复备份后路径也仍然有效。
class LocalPhotoStore {
  // ignore: prefer_initializing_formals
  LocalPhotoStore({Directory? root}) : _root = root;

  /// 单张照片上限，避免一次导入把磁盘和备份体积撑爆。
  static const int maxBytes = 15 * 1024 * 1024;

  /// 支持的照片格式；解码校验会在导入时再确认一次。
  static const Set<String> extensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
  };

  static LocalPhotoStore? _instance;

  /// 进程级实例：widget 渲染封面时同步取文件路径。
  /// 启动时通过 [initialize] 指向应用目录；测试用 [useForTest] 指向临时目录。
  static LocalPhotoStore get instance => _instance ??= LocalPhotoStore();

  static Future<void> initialize() async {
    final dir = await getApplicationSupportDirectory();
    _instance = LocalPhotoStore(
      root: Directory(p.join(dir.path, 'local_covers')),
    );
  }

  static void useForTest(Directory root) {
    _instance = LocalPhotoStore(root: root);
  }

  Directory? _root;

  Future<Directory> _ensureRoot() async {
    final root = _root ??= Directory(
      p.join((await getApplicationSupportDirectory()).path, 'local_covers'),
    );
    if (!await root.exists()) await root.create(recursive: true);
    return root;
  }

  /// 把相对路径解析成文件。相对路径只用文件名部分，防止路径穿越。
  File fileFor(String relativePath) {
    final name = p.basename(relativePath);
    final root = _root;
    if (root == null) {
      // 尚未初始化（例如单元测试直接渲染卡片）：返回一个必然不存在的路径，
      // 让界面走占位图而不是崩溃。
      return File(p.join(Directory.systemTemp.path, 'rankumi-missing', name));
    }
    return File(p.join(root.path, name));
  }

  Future<File?> existingFile(String relativePath) async {
    final file = fileFor(relativePath);
    return await file.exists() ? file : null;
  }

  /// 保存原始字节并返回相对路径。超过上限或无法解码时抛 [LocalPhotoException]。
  Future<String> saveBytes(
    Uint8List bytes, {
    String? fileName,
    String? extension,
  }) async {
    if (bytes.isEmpty) {
      throw const LocalPhotoException('照片内容为空。');
    }
    if (bytes.length > maxBytes) {
      throw const LocalPhotoException('照片超过 15MB，请先压缩后再上传。');
    }
    final ext =
        _normalizeExtension(extension ?? _extensionOf(fileName)) ?? 'jpg';
    await _verifyDecodable(bytes);
    final root = await _ensureRoot();
    final target = File(p.join(root.path, '${_uuid.v4()}.$ext'));
    await target.writeAsBytes(bytes, flush: true);
    return p.basename(target.path);
  }

  Future<Uint8List?> read(String relativePath) async {
    final file = await existingFile(relativePath);
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String relativePath) async {
    final file = await existingFile(relativePath);
    if (file != null) {
      try {
        await file.delete();
      } catch (_) {
        // 文件已删除或占用时忽略：清理是尽力而为。
      }
    }
  }

  /// 导出备份时把照片转成 base64，让单文件备份也能带走图片。
  Future<Map<String, String>> encodeAll(Iterable<String> paths) async {
    final result = <String, String>{};
    for (final path in paths.toSet()) {
      final bytes = await read(path);
      if (bytes != null) result[path] = base64Encode(bytes);
    }
    return result;
  }

  /// 恢复备份里的照片，返回成功还原的相对路径。
  Future<Set<String>> restoreAll(Map<String, String> images) async {
    final restored = <String>{};
    for (final entry in images.entries) {
      try {
        final bytes = base64Decode(entry.value);
        if (bytes.length > maxBytes) continue;
        final name = p.basename(entry.key);
        if (name.isEmpty || name.contains('..')) continue;
        final root = await _ensureRoot();
        final target = File(p.join(root.path, name));
        await target.writeAsBytes(bytes, flush: true);
        restored.add(name);
      } catch (_) {
        // 单张损坏不阻断整个备份恢复。
      }
    }
    return restored;
  }

  /// 列出当前目录里所有照片，供「清理未使用照片」比对。
  Future<Set<String>> listNames() async {
    final root = await _ensureRoot();
    if (!await root.exists()) return {};
    return {
      for (final entity in root.listSync())
        if (entity is File) p.basename(entity.path),
    };
  }

  /// 把一张已选中的本地图片转成条目。
  Future<AnimeRef> importAsRef({
    required Uint8List bytes,
    required String originalName,
  }) async {
    final relative = await saveBytes(
      bytes,
      fileName: originalName,
      extension: _extensionOf(originalName),
    );
    final title = _titleFromName(originalName);
    return AnimeRef(title: title, localCover: relative, source: 'local');
  }

  Future<void> _verifyDecodable(Uint8List bytes) async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } catch (_) {
      throw const LocalPhotoException('无法识别这张图片，请换 JPG / PNG / WebP 格式。');
    } finally {
      codec?.dispose();
    }
  }

  static String _titleFromName(String name) {
    final base = p.basenameWithoutExtension(name).trim();
    return base.isEmpty ? '本地照片' : base;
  }

  static String? _extensionOf(String? name) {
    if (name == null) return null;
    final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
    return ext.isEmpty ? null : ext;
  }

  static String? _normalizeExtension(String? ext) {
    if (ext == null) return null;
    final lower = ext.toLowerCase();
    if (lower == 'jpeg') return 'jpg';
    return extensions.contains(lower) ? lower : null;
  }
}

class LocalPhotoException implements Exception {
  const LocalPhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}
