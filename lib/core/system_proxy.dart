import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:win32_registry/win32_registry.dart';

/// 统一的系统代理：
/// - 优先读 HTTPS_PROXY / HTTP_PROXY（命令行启动、Linux/macOS）；
/// - Windows GUI 启动时读 IE/系统代理注册表（Clash、v2rayN 等都会写这里）。
///
/// bgm.tv 和 lain.bgm.tv 在国内需要代理，而 dart:io 默认不读系统代理。
class SystemProxy {
  static String? _detected;
  static String? _override;
  static bool _initialized = false;

  /// 当前生效的代理规则（手动设置优先于系统检测）。
  static String? get rules => _override ?? _detected;

  /// 系统检测到的代理规则，供设置页展示。
  static String? get detectedRules => _detected;

  static bool get isOverridden => _override != null;

  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _detected = _fromEnvironment();
    if (_detected == null && Platform.isWindows) {
      _detected = _fromWindowsRegistry();
    }
  }

  /// 应用手动代理；传空字符串或 null 表示恢复跟随系统。
  static void setOverride(String? raw) {
    final value = raw?.trim() ?? '';
    _override = value.isEmpty ? null : _toRule(value);
  }

  static String? _fromEnvironment() {
    final env = Platform.environment;
    final raw =
        env['HTTPS_PROXY'] ??
        env['https_proxy'] ??
        env['HTTP_PROXY'] ??
        env['http_proxy'];
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return _toRule(raw);
    } on FormatException {
      return null;
    }
  }

  static String? _fromWindowsRegistry() {
    RegistryKey? key;
    try {
      key = CURRENT_USER.open(
        r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      );
      final enabled = key.getInt('ProxyEnable') ?? 0;
      if (enabled == 0) return null;
      final server = key.getString('ProxyServer') ?? '';
      if (server.trim().isEmpty) return null;
      return _serverToRule(server);
    } catch (_) {
      return null;
    } finally {
      try {
        key?.close();
      } catch (_) {
        // 已关闭或句柄无效时忽略。
      }
    }
  }

  static String? _serverToRule(String server) {
    // 可能是 "http=127.0.0.1:7890;https=127.0.0.1:7890"。
    var value = server.trim();
    if (value.contains('=')) {
      String? https;
      String? http;
      for (final part in value.split(';')) {
        final pieces = part.split('=');
        if (pieces.length != 2) continue;
        final scheme = pieces[0].trim().toLowerCase();
        final hostPort = pieces[1].trim();
        if (scheme == 'https') {
          https = hostPort;
        } else if (scheme == 'http') {
          http = hostPort;
        }
      }
      value = https ?? http ?? value.split(';').first.split('=').last;
    }
    if (value.isEmpty) return null;
    return 'PROXY $value';
  }

  static String _toRule(String raw) {
    final value = raw.trim();
    final uri = Uri.tryParse(value.contains('://') ? value : 'http://$value');
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host.isEmpty ||
        !uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.path.isNotEmpty && uri.path != '/' ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      throw const FormatException('仅支持 HTTP 代理地址，例如 127.0.0.1:7890');
    }
    return 'PROXY ${uri.host}:${uri.port}';
  }

  static HttpClient createHttpClient() {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25);
    final rule = rules;
    if (rule != null && rule.isNotEmpty) {
      client.findProxy = (_) => rule;
    }
    return client;
  }

  static http.Client createClient() => IOClient(createHttpClient());
}
