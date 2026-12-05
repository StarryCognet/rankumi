import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../core/system_proxy.dart';

/// 更新检查的友好错误；UI 直接展示 message，不再显示原始 Exception。
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateInfo {
  const UpdateInfo({
    required this.current,
    required this.latest,
    required this.hasUpdate,
    required this.releaseUrl,
    required this.notes,
    this.apkUrl,
    this.apkSize = 0,
    this.windowsZipUrl,
    this.windowsZipSize = 0,
    this.checksumsUrl,
  });

  final String current;
  final String latest;
  final bool hasUpdate;
  final String releaseUrl;
  final String notes;
  final String? apkUrl;
  final int apkSize;
  final String? windowsZipUrl;
  final int windowsZipSize;
  final String? checksumsUrl;

  bool get hasApk => apkUrl != null && apkUrl!.isNotEmpty;
  bool get hasWindowsZip => windowsZipUrl != null && windowsZipUrl!.isNotEmpty;
}

class UpdateService {
  /// 测试可注入离线客户端，避免启动检查访问真实 GitHub。
  UpdateService({http.Client? client}) : _injectedClient = client;

  static const String repo = 'StarryCognet/rankumi';

  final http.Client? _injectedClient;

  http.Client _createClient() => _injectedClient ?? SystemProxy.createClient();

  Future<UpdateInfo> check() async {
    // Atom feed 不消耗 GitHub API 的匿名配额，优先用它；失败再走 REST API。
    try {
      final xml = await _fetchText('https://github.com/$repo/releases.atom');
      final package = await PackageInfo.fromPlatform();
      return parseAtom(xml, current: package.version);
    } catch (_) {
      return _checkFromApi();
    }
  }

  Future<UpdateInfo> _checkFromApi() async {
    final ownsClient = _injectedClient == null;
    final client = _createClient();
    try {
      final response = await client
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': kUserAgent,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final remaining = response.headers['x-ratelimit-remaining'];
        if (response.statusCode == 403 && remaining == '0') {
          throw const UpdateException(
            'GitHub 匿名 API 已限流（每小时 60 次）。稍后重试，或直接打开 Release 页面手动更新。',
          );
        }
        if (response.statusCode == 403) {
          throw const UpdateException(
            'GitHub 拒绝了请求（HTTP 403），可能是当前网络无法访问 GitHub 或触发风控。可以稍后重试，或直接打开 Release 页面。',
          );
        }
        throw UpdateException('GitHub 返回 HTTP ${response.statusCode}，请稍后重试。');
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) throw Exception('Invalid release payload');
      final package = await PackageInfo.fromPlatform();
      return parseRelease(
        data.cast<String, Object?>(),
        current: package.version,
      );
    } finally {
      if (ownsClient) client.close();
    }
  }

  /// 解析 Releases Atom feed 的最新 entry。
  /// Atom 不提供资产大小，但资产名由发布脚本固定生成，可直接拼下载地址。
  static UpdateInfo parseAtom(String xml, {required String current}) {
    final entryMatch = RegExp(
      r'<entry>(.*?)</entry>',
      dotAll: true,
    ).firstMatch(xml);
    if (entryMatch == null) throw Exception('Releases feed 里没有 entry');
    final entry = entryMatch.group(1) ?? '';
    final linkMatch = RegExp(r'<link[^>]*href="([^"]*/releases/tag/([^"]+))"')
        .firstMatch(entry);
    if (linkMatch == null) throw Exception('Releases feed 里没有 tag');
    final releaseUrl = linkMatch.group(1)!;
    final tag = linkMatch.group(2)!;
    final contentMatch = RegExp(
      r'<content[^>]*>(.*?)</content>',
      dotAll: true,
    ).firstMatch(entry);
    final html = _unescapeHtml(contentMatch?.group(1) ?? '');
    final notes = cleanNotes(html.replaceAll(RegExp(r'<[^>]+>'), ' '));
    final base = 'https://github.com/$repo/releases/download/$tag';
    return UpdateInfo(
      current: current,
      latest: tag,
      hasUpdate: isNewer(tag, current),
      releaseUrl: releaseUrl,
      notes: notes,
      apkUrl: '$base/Rankumi-$tag-android.apk',
      windowsZipUrl: '$base/Rankumi-$tag-windows-x64-portable.zip',
      checksumsUrl: '$base/Rankumi-$tag-sha256sums.txt',
    );
  }

  static String _unescapeHtml(String input) => input
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');

  /// 供测试使用的纯解析函数。
  static UpdateInfo parseRelease(
    Map<String, Object?> data, {
    required String current,
  }) {
    final tag = (data['tag_name'] ?? '').toString();
    final url = (data['html_url'] ?? '').toString();
    final rawNotes = (data['body'] ?? '').toString();

    String? apkUrl;
    var apkSize = 0;
    String? zipUrl;
    var zipSize = 0;
    String? checksumsUrl;
    final assets = data['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) continue;
        final name = (asset['name'] ?? '').toString().toLowerCase();
        final downloadUrl = (asset['browser_download_url'] ?? '').toString();
        final size = (asset['size'] as num?)?.toInt() ?? 0;
        if (downloadUrl.isEmpty) continue;
        if (apkUrl == null && name.endsWith('.apk')) {
          apkUrl = downloadUrl;
          apkSize = size;
        } else if (name.contains('sha256sums') && name.endsWith('.txt')) {
          checksumsUrl ??= downloadUrl;
        } else if (name.contains('windows') && name.endsWith('.zip')) {
          zipUrl ??= downloadUrl;
          if (zipUrl == downloadUrl) zipSize = size;
        }
      }
    }

    return UpdateInfo(
      current: current,
      latest: tag,
      hasUpdate: isNewer(tag, current),
      releaseUrl: url,
      notes: cleanNotes(rawNotes),
      apkUrl: apkUrl,
      apkSize: apkSize,
      windowsZipUrl: zipUrl,
      windowsZipSize: zipSize,
      checksumsUrl: checksumsUrl,
    );
  }

  Future<File> downloadApk(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final url = info.apkUrl;
    if (url == null || url.isEmpty) {
      throw Exception('Release 里没有 APK');
    }
    return _downloadVerified(
      url: url,
      fileName: 'Rankumi-${_safeVersion(info.latest)}-android.apk',
      checksumName: _assetName(url),
      expectedSize: info.apkSize,
      checksumsUrl: info.checksumsUrl,
      magic: const [0x50, 0x4B],
      onProgress: onProgress,
    );
  }

  Future<File> downloadWindowsZip(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final url = info.windowsZipUrl;
    if (url == null || url.isEmpty) {
      throw Exception('Release 里没有 Windows 压缩包');
    }
    final downloads = await getDownloadsDirectory();
    final dir = downloads ?? await getTemporaryDirectory();
    return _downloadVerified(
      url: url,
      fileName: 'Rankumi-${_safeVersion(info.latest)}-windows-x64-portable.zip',
      checksumName: _assetName(url),
      expectedSize: info.windowsZipSize,
      checksumsUrl: info.checksumsUrl,
      magic: const [0x50, 0x4B],
      onProgress: onProgress,
      directory: dir,
    );
  }

  /// Windows 下载完 zip 后，在资源管理器里定位到文件，方便手动替换。
  static Future<void> revealInExplorer(File file) async {
    if (!Platform.isWindows) return;
    await Process.start('explorer.exe', [
      '/select,',
      file.path,
    ], mode: ProcessStartMode.detached);
  }

  Future<File> _downloadVerified({
    required String url,
    required String fileName,
    required String checksumName,
    required int expectedSize,
    required String? checksumsUrl,
    required List<int> magic,
    void Function(int received, int total)? onProgress,
    Directory? directory,
  }) async {
    if (checksumsUrl == null || checksumsUrl.isEmpty) {
      throw Exception('发布资产缺少 SHA-256 校验文件，已阻止下载');
    }
    String? expectedHash;
    if (checksumsUrl.isNotEmpty) {
      final checksums = await _fetchText(checksumsUrl);
      expectedHash = _expectedHash(checksums, checksumName);
      if (expectedHash == null) {
        throw Exception('校验文件里没有 $checksumName');
      }
    }

    final dir = directory ?? await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    if (await file.exists()) await file.delete();

    final client = SystemProxy.createClient();
    try {
      final request = http.Request('GET', Uri.parse(url))
        ..headers['User-Agent'] = kUserAgent;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('下载失败 HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? expectedSize;
      final sink = file.openWrite();
      final digestSink = _DigestSink();
      final digestInput = sha256.startChunkedConversion(digestSink);
      var received = 0;
      var lastPercent = -1;
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 60),
        )) {
          sink.add(chunk);
          digestInput.add(chunk);
          received += chunk.length;
          if (total > 0) {
            final percent = (received * 100 / total).clamp(0, 100).toInt();
            if (percent != lastPercent) {
              lastPercent = percent;
              onProgress?.call(received, total);
            }
          } else {
            onProgress?.call(received, 0);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
        digestInput.close();
      }
      if (received < 1024) {
        throw Exception('下载文件不完整');
      }
      if (expectedSize > 0 && received != expectedSize) {
        throw Exception('下载大小与 release 资产不一致');
      }
      final actualHash = digestSink.value?.toString();
      if (expectedHash != null && actualHash != expectedHash) {
        throw Exception('SHA-256 校验失败');
      }
      final raf = await file.open();
      try {
        final header = await raf.read(magic.length);
        if (header.length < magic.length ||
            !List.generate(
              magic.length,
              (index) => header[index] == magic[index],
            ).every((matches) => matches)) {
          throw Exception('下载文件格式不正确');
        }
      } finally {
        await raf.close();
      }
      return file;
    } catch (_) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // ignore
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<String> _fetchText(String url) async {
    final ownsClient = _injectedClient == null;
    final client = _createClient();
    try {
      final response = await client
          .get(Uri.parse(url), headers: const {'User-Agent': kUserAgent})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw UpdateException('GitHub 请求失败（HTTP ${response.statusCode}）。');
      }
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    } finally {
      if (ownsClient) client.close();
    }
  }

  static String _assetName(String url) {
    final segments = Uri.parse(url).pathSegments;
    return segments.isEmpty
        ? url.split('/').last
        : Uri.decodeComponent(segments.last);
  }

  static String? _expectedHash(String checksums, String fileName) {
    for (final line in checksums.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final name = parts.last.replaceFirst('*', '');
      if (name == fileName &&
          RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(parts.first)) {
        return parts.first.toLowerCase();
      }
    }
    return null;
  }

  static String _safeVersion(String version) =>
      version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');

  static String cleanNotes(String raw) {
    return raw
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '')
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\([^)]*\)'),
          (match) => match.group(1) ?? '',
        )
        .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '• ')
        .replaceAll('**', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static bool isNewer(String latest, String current) {
    final a = _parts(latest);
    final b = _parts(current);
    for (var i = 0; i < 3; i++) {
      final left = i < a.length ? a[i] : 0;
      final right = i < b.length ? b[i] : 0;
      if (left != right) return left > right;
    }
    return false;
  }

  static List<int> _parts(String version) {
    return RegExp(r'\d+')
        .allMatches(version)
        .take(3)
        .map((match) => int.tryParse(match.group(0) ?? '') ?? 0)
        .toList();
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
