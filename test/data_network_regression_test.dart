import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rankumi/core/errors.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/data/sources/bangumi_auth.dart';
import 'package:rankumi/data/sources/bangumi_web_session.dart';
import 'package:rankumi/data/sources/bilibili_web_session.dart';
import 'package:rankumi/data/sources/secure_store.dart';

import 'helpers/test_env.dart';

class _JsonClient extends http.BaseClient {
  _JsonClient(this.respond);

  final Map<String, dynamic> Function(http.BaseRequest request) respond;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = utf8.encode(jsonEncode(respond(request)));
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      HttpStatus.ok,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _MemorySecureStore extends SecureStore {
  _MemorySecureStore({
    this.token,
    this.biliSession,
    this.clientId,
    this.secret,
  });

  String? token;
  (Map<String, String>, int?, String?)? biliSession;
  final String? clientId;
  final String? secret;
  int clearBiliCount = 0;

  @override
  Future<String?> accessToken() async => token;

  @override
  Future<(String?, String?)> readClient() async => (clientId, secret);

  @override
  Future<(Map<String, String>, int?, String?)?> readBiliSession() async =>
      biliSession;

  @override
  Future<(Map<String, String>, String?)?> readWebSession() async => null;

  @override
  Future<void> clearBiliSession() async {
    clearBiliCount++;
    biliSession = null;
  }
}

class _VerifyingBiliSession extends BilibiliWebSession {
  _VerifyingBiliSession(this.result);

  final bool? result;
  final Completer<void> verifyCalled = Completer<void>();

  @override
  Future<bool?> verify() async {
    if (!verifyCalled.isCompleted) verifyCalled.complete();
    return result;
  }
}

class _BrokenRefreshAuth extends BangumiAuth {
  @override
  Future<bool> needsRefresh() async => true;

  @override
  Future<TokenBundle> refresh({
    required String clientId,
    required String clientSecret,
  }) async => throw const FormatException('invalid JSON');
}

void main() {
  test('Bangumi OAuth 刷新返回无效 JSON 不阻断启动并保留旧 token', () async {
    final secure = _MemorySecureStore(
      token: 'old-token',
      clientId: 'client',
      secret: 'secret',
    );
    final env = await createTestEnv(secure: secure, auth: _BrokenRefreshAuth());
    try {
      await env.app.init();

      expect(env.app.initialized, isTrue);
      expect(env.app.bangumi.token, 'old-token');
      expect(env.app.refreshingSession, isFalse);
    } finally {
      await env.close();
    }
  });

  test('启动校验明确判定 B 站失效时清除本机 cookie', () async {
    final secure = _MemorySecureStore(
      biliSession: ({'SESSDATA': 'cookie'}, 123, 'name'),
    );
    final session = _VerifyingBiliSession(false);
    final env = await createTestEnv(secure: secure, biliSession: session);
    try {
      await env.app.init();
      await session.verifyCalled.future;
      await Future<void>.delayed(Duration.zero);

      expect(secure.clearBiliCount, 1);
      expect(secure.biliSession, isNull);
      expect(env.app.biliSession.isLoggedIn, isFalse);
    } finally {
      await env.close();
    }
  });

  test('启动校验因网络不明返回 null 时保留 B 站会话', () async {
    final saved = ({'SESSDATA': 'cookie'}, 123, 'name');
    final secure = _MemorySecureStore(biliSession: saved);
    final session = _VerifyingBiliSession(null);
    final env = await createTestEnv(secure: secure, biliSession: session);
    try {
      await env.app.init();
      await session.verifyCalled.future;
      await Future<void>.delayed(Duration.zero);

      expect(secure.clearBiliCount, 0);
      expect(secure.biliSession, saved);
      expect(env.app.biliSession.isLoggedIn, isTrue);
    } finally {
      await env.close();
    }
  });

  test('Bangumi 收藏达到分页上限仍未拉全时显式报不完整', () async {
    final api = BangumiApi(
      http: JsonHttp(
        client: _JsonClient((request) {
          final items = [
            for (var i = 0; i < 50; i++)
              {
                'rate': 8,
                'subject': {'id': i + 1, 'name': 'title $i', 'name_cn': ''},
              },
          ];
          return {'data': items, 'total': 51};
        }),
      ),
    );

    await expectLater(
      api.getAllCollections('tester', maxPages: 1),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('结果不完整'),
        ),
      ),
    );
  });

  test('Bangumi Web 请求等待响应超时会返回明确错误', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscription = server.listen((_) {});
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await subscription.cancel();
      await server.close(force: true);
    });
    final session = BangumiWebSession(
      client: client,
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      requestTimeout: const Duration(milliseconds: 40),
    );

    await expectLater(
      session.login(email: 'a@example.com', password: 'pass'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('超时'),
        ),
      ),
    );
  });

  test('Bangumi Web 响应体读取超时会返回明确错误', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscription = server.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..contentLength = 100;
      request.response.write('<html');
      await request.response.flush();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      try {
        await request.response.close();
      } catch (_) {}
    });
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await subscription.cancel();
      await server.close(force: true);
    });
    final session = BangumiWebSession(
      client: client,
      baseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      requestTimeout: const Duration(milliseconds: 40),
    );

    await expectLater(
      session.login(email: 'a@example.com', password: 'pass'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('读取 Bangumi 响应超时'),
        ),
      ),
    );
  });
}
