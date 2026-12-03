import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/system_proxy.dart';
import 'secure_store.dart';

class TokenBundle {
  TokenBundle({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.userId,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final int? userId;
}

/// Bangumi OAuth2。
///
/// 桌面端：固定端口本地回环 + 系统浏览器。
/// 回调地址必须与应用后台填写的一致：http://127.0.0.1:53682/callback
///
/// 移动端：先支持「粘贴回调 URL / code」，WebView 拦截放到 P6 完善。
class BangumiAuth {
  BangumiAuth({SecureStore? store, http.Client? client})
    : _store = store ?? SecureStore(),
      _client = client ?? SystemProxy.createClient();

  final SecureStore _store;
  http.Client _client;

  void refreshClient() {
    _client.close();
    _client = SystemProxy.createClient();
  }

  String _randomState() {
    final random = Random.secure();
    return base64Url
        .encode(List<int>.generate(18, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  String buildAuthorizeUrl({
    required String clientId,
    required String redirectUri,
    required String state,
  }) {
    return Uri.parse(kBangumiOAuthAuthorize)
        .replace(
          queryParameters: {
            'client_id': clientId,
            'response_type': 'code',
            'redirect_uri': redirectUri,
            'state': state,
          },
        )
        .toString();
  }

  String get desktopRedirectUri =>
      'http://127.0.0.1:$kDesktopOAuthPort/callback';

  /// 桌面端完整登录：起回环服务 → 打开浏览器 → 收 code → 换 token。
  Future<TokenBundle> loginDesktop({
    required String clientId,
    required String clientSecret,
  }) async {
    HttpServer server;
    try {
      server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        kDesktopOAuthPort,
      );
    } on SocketException {
      throw AuthException('本地端口 $kDesktopOAuthPort 被占用，请关闭占用程序后重试');
    }

    final state = _randomState();
    final completer = Completer<String>();
    final subscription = server.listen((request) async {
      if (request.uri.path != '/callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final code = request.uri.queryParameters['code'];
      final returnedState = request.uri.queryParameters['state'];
      final valid = code != null && code.isNotEmpty && returnedState == state;
      request.response.statusCode = valid ? HttpStatus.ok : HttpStatus.badRequest;
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        '<!doctype html><meta charset="utf-8">'
        '<title>Rankumi · 番谱</title>'
        '<body style="margin:0;font-family:system-ui;background:#111;'
        'color:#eee;display:flex;align-items:center;justify-content:center;'
        'height:100vh"><div style="text-align:center">'
      );
      request.response.write(
        valid
            ? '<h2>授权完成</h2><p>可以返回 Rankumi。</p></div>'
            : '<h2>授权失败</h2><p>请返回应用后重试。</p></div>',
      );
      await request.response.close();
      if (completer.isCompleted) return;
      if (code == null || code.isEmpty) {
        completer.completeError(AuthException('授权被取消，或没有拿到 code'));
      } else if (returnedState != state) {
        completer.completeError(AuthException('state 校验失败，请重试'));
      } else {
        completer.complete(code);
      }
    });

    try {
      final opened = await launchUrl(
        Uri.parse(
          buildAuthorizeUrl(
            clientId: clientId,
            redirectUri: desktopRedirectUri,
            state: state,
          ),
        ),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw AuthException('无法打开系统浏览器，请检查默认浏览器设置');
      }
      final code = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw AuthException('授权超时，请重试'),
      );
      return await exchangeCode(
        clientId: clientId,
        clientSecret: clientSecret,
        code: code,
        redirectUri: desktopRedirectUri,
      );
    } finally {
      await subscription.cancel();
      await server.close(force: true);
    }
  }

  /// 通用：用授权码换 token；桌面、移动端粘贴 code 都走这里。
  Future<TokenBundle> exchangeCode({
    required String clientId,
    required String clientSecret,
    required String code,
    required String redirectUri,
  }) async {
    final response = await _client
        .post(
          Uri.parse(kBangumiOAuthToken),
          headers: {
            'User-Agent': kUserAgent,
            'Accept': 'application/json',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            'grant_type': 'authorization_code',
            'client_id': clientId,
            'client_secret': clientSecret,
            'code': code,
            'redirect_uri': redirectUri,
          },
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(
        '换取 token 失败（HTTP ${response.statusCode}）：${response.body}',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw AuthException('Bangumi 返回了无法解析的 token 响应');
    }
    final bundle = TokenBundle(
      accessToken: data['access_token'] as String? ?? '',
      refreshToken: data['refresh_token'] as String? ?? '',
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 604800,
      userId: (data['user_id'] as num?)?.toInt(),
    );
    if (bundle.accessToken.isEmpty || bundle.refreshToken.isEmpty) {
      throw AuthException('Bangumi 没有返回完整的 token');
    }
    await _store.saveTokens(
      accessToken: bundle.accessToken,
      refreshToken: bundle.refreshToken,
      expiresInSeconds: bundle.expiresIn,
      userId: bundle.userId,
    );
    return bundle;
  }

  Future<TokenBundle> refresh({
    required String clientId,
    required String clientSecret,
  }) async {
    final refreshToken = await _store.refreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      throw AuthException('登录已失效，请重新授权');
    }
    final response = await _client
        .post(
          Uri.parse(kBangumiOAuthToken),
          headers: {
            'User-Agent': kUserAgent,
            'Accept': 'application/json',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: {
            'grant_type': 'refresh_token',
            'client_id': clientId,
            'client_secret': clientSecret,
            'refresh_token': refreshToken,
          },
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException('刷新登录失败（HTTP ${response.statusCode}）');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw AuthException('刷新响应无法解析');
    }
    final bundle = TokenBundle(
      accessToken: data['access_token'] as String? ?? '',
      refreshToken: data['refresh_token'] as String? ?? refreshToken,
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 604800,
      userId: (data['user_id'] as num?)?.toInt(),
    );
    await _store.saveTokens(
      accessToken: bundle.accessToken,
      refreshToken: bundle.refreshToken,
      expiresInSeconds: bundle.expiresIn,
      userId: bundle.userId,
    );
    return bundle;
  }

  Future<bool> needsRefresh() async {
    final expiry = await _store.tokenExpiry();
    if (expiry == null) return true;
    return DateTime.now().millisecondsSinceEpoch > expiry - 3600 * 1000;
  }

  /// 从用户粘贴的回调 URL 里提取 code；也接受直接粘贴 code。
  static String? parseCode(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri != null && uri.queryParameters.containsKey('code')) {
      return uri.queryParameters['code'];
    }
    if (text.startsWith('code=')) {
      return text.substring(5);
    }
    if (text.length >= 16 && !text.contains('/') && !text.contains(' ')) {
      return text;
    }
    return null;
  }
}
