import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/errors.dart';
import '../../core/system_proxy.dart';
import '../models/anime_ref.dart';

class BilibiliQrCode {
  const BilibiliQrCode({required this.url, required this.key});

  final String url;
  final String key;
}

enum BilibiliQrStatus { waiting, scanned, confirmed, expired }

/// B 站网页会话：扫码登录 + 自己的追番列表。
class BilibiliWebSession {
  BilibiliWebSession({HttpClient? client})
    : _client = client ?? SystemProxy.createHttpClient();

  static const String _passport = 'https://passport.bilibili.com';
  static const String _api = 'https://api.bilibili.com';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36';

  HttpClient _client;
  final Map<String, String> _cookies = {};
  int? _uid;
  String? _name;

  /// 代理变化后重建底层 HttpClient。
  void refreshClient() {
    _client.close(force: true);
    _client = SystemProxy.createHttpClient();
  }

  int? get uid => _uid;
  String? get username => _name;
  bool get isLoggedIn =>
      _cookies.containsKey('SESSDATA') && _uid != null;

  Map<String, String> get cookieSnapshot => Map.unmodifiable(_cookies);

  void restore({
    required Map<String, String> cookies,
    int? uid,
    String? username,
  }) {
    _cookies
      ..clear()
      ..addAll(cookies);
    _uid = uid;
    _name = username;
  }

  void clear() {
    _cookies.clear();
    _uid = null;
    _name = null;
  }

  Future<BilibiliQrCode> generateQr() async {
    final data = await _getJson(
      Uri.parse('$_passport/x/passport-login/web/qrcode/generate'),
      referer: 'https://www.bilibili.com/',
    );
    final payload = data['data'];
    if (payload is! Map) throw ApiException('B 站二维码生成失败');
    final url = (payload['url'] ?? '').toString();
    final key = (payload['qrcode_key'] ?? '').toString();
    if (url.isEmpty || key.isEmpty) throw ApiException('B 站二维码生成失败');
    return BilibiliQrCode(url: url, key: key);
  }

  Future<BilibiliQrStatus> pollQr(String key) async {
    final data = await _getJson(
      Uri.parse(
        '$_passport/x/passport-login/web/qrcode/poll?qrcode_key=$key',
      ),
      referer: 'https://www.bilibili.com/',
    );
    final payload = data['data'];
    if (payload is! Map) return BilibiliQrStatus.waiting;
    final code = (payload['code'] as num?)?.toInt() ?? -1;
    return switch (code) {
      0 => BilibiliQrStatus.confirmed,
      86090 => BilibiliQrStatus.scanned,
      86038 => BilibiliQrStatus.expired,
      _ => BilibiliQrStatus.waiting,
    };
  }

  /// 登录成功后拉一次 nav，拿到 UID / 昵称，并确认 cookie 有效。
  /// null 表示网络故障，不能据此判定会话失效。
  Future<bool?> verify() async {
    if (_cookies.isEmpty) return false;
    try {
      final data = await _getJson(
        Uri.parse('$_api/x/web-interface/nav'),
        referer: 'https://www.bilibili.com/',
      );
      final payload = data['data'];
      if (payload is! Map || payload['isLogin'] != true) return false;
      _uid = (payload['mid'] as num?)?.toInt() ?? _uid;
      _name = (payload['uname'] ?? '').toString();
      return _uid != null;
    } catch (_) {
      return null;
    }
  }

  /// 自己的追番列表。status: 0 全部、1 想看、2 在看、3 看过。
  Future<List<AnimeRef>> fetchFollows({
    int followStatus = 0,
    int type = 1,
    int maxPages = 300,
    void Function(int loaded)? onProgress,
  }) async {
    final uid = _uid;
    if (uid == null) throw AuthException('先扫码登录 B 站。');
    final result = <AnimeRef>[];
    final seen = <int>{};
    for (var page = 1; page <= maxPages; page++) {
      final uri = Uri.parse('$_api/x/space/bangumi/follow/list').replace(
        queryParameters: {
          'type': '$type',
          'follow_status': '$followStatus',
          'pn': '$page',
          'ps': '30',
          'vmid': '$uid',
        },
      );
      final data = await _getJson(uri, referer: 'https://space.bilibili.com/');
      final payload = data['data'];
      if (payload is! Map) break;
      final list = payload['list'];
      if (list is! List || list.isEmpty) break;
      for (final raw in list) {
        if (raw is! Map) continue;
        final id = (raw['season_id'] as num?)?.toInt();
        if (id == null || !seen.add(id)) continue;
        final newEp = raw['new_ep'];
        final indexShow =
            newEp is Map ? (newEp['index_show'] ?? '').toString() : '';
        final epsMatch = RegExp(r'(\d+)').firstMatch(indexShow);
        result.add(
          AnimeRef(
            bilibiliSeasonId: id,
            title: (raw['title'] ?? '未知番剧').toString(),
            coverUrl: _normalizeUrl(raw['cover'] as String?),
            eps: epsMatch == null
                ? (raw['total_count'] as num?)?.toInt()
                : int.tryParse(epsMatch.group(1)!),
            url: (raw['url'] ?? '').toString().isEmpty
                ? 'https://www.bilibili.com/bangumi/play/ss$id'
                : raw['url'].toString(),
            source: 'bilibili',
            aliases: [(raw['title'] ?? '').toString()],
          ),
        );
      }
      onProgress?.call(result.length);
      if (list.length < 30) break;
      if (page == maxPages) {
        throw ApiException('追番数量超过单次读取上限，请缩小范围后重试');
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    return result;
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    String? referer,
  }) async {
    final request = await _client.getUrl(uri).timeout(
      const Duration(seconds: 20),
    );
    request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (referer != null) {
      request.headers.set(HttpHeaders.refererHeader, referer);
    }
    if (_cookies.isNotEmpty) {
      request.headers.set(
        HttpHeaders.cookieHeader,
        _cookies.entries
            .map((entry) => '${entry.key}=${entry.value}')
            .join('; '),
      );
    }
    final HttpClientResponse response;
    try {
      response = await request.close().timeout(
        const Duration(seconds: 20),
      );
    } on HandshakeException catch (error) {
      throw ApiException('B 站 TLS 握手失败：${error.message}');
    } on SocketException catch (error) {
      throw ApiException('连接 B 站失败：${error.message}');
    }
    for (final cookie in response.cookies) {
      if (cookie.value.isEmpty) {
        _cookies.remove(cookie.name);
      } else {
        _cookies[cookie.name] = cookie.value;
      }
    }
    final raw = await response.fold<List<int>>(
      <int>[],
      (buffer, chunk) {
        if (buffer.length + chunk.length > 8 * 1024 * 1024) {
          throw ApiException('B 站响应数据过大');
        }
        return buffer..addAll(chunk);
      },
    ).timeout(const Duration(seconds: 20));
    final data = jsonDecode(utf8.decode(raw, allowMalformed: true));
    if (data is! Map<String, dynamic>) {
      throw ApiException('B 站返回了无法解析的响应');
    }
    final code = (data['code'] as num?)?.toInt() ?? 0;
    if (code != 0) {
      throw ApiException(
        'B 站接口失败（code $code）：${data['message'] ?? ''}',
      );
    }
    return data;
  }

  static String? _normalizeUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('http://')) {
      return raw.replaceFirst('http://', 'https://');
    }
    return raw;
  }
}
