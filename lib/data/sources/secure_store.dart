import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 敏感信息：Bangumi Client Secret、access/refresh token。
/// Windows 走凭据管理器，Android 走 Keystore 加密的 SharedPreferences。
class SecureStore {
  SecureStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _clientId = 'bgm_client_id';
  static const String _clientSecret = 'bgm_client_secret';
  static const String _accessToken = 'bgm_access_token';
  static const String _refreshToken = 'bgm_refresh_token';
  static const String _tokenExpiry = 'bgm_token_expiry';
  static const String _userId = 'bgm_user_id';
  static const String _username = 'bgm_username';

  Future<void> saveClient(String id, String secret) async {
    await _storage.write(key: _clientId, value: id);
    await _storage.write(key: _clientSecret, value: secret);
  }

  Future<(String?, String?)> readClient() async {
    return (
      await _storage.read(key: _clientId),
      await _storage.read(key: _clientSecret),
    );
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresInSeconds,
    int? userId,
  }) async {
    final expiry = DateTime.now()
        .add(Duration(seconds: expiresInSeconds))
        .millisecondsSinceEpoch;
    await _storage.write(key: _accessToken, value: accessToken);
    await _storage.write(key: _refreshToken, value: refreshToken);
    await _storage.write(key: _tokenExpiry, value: expiry.toString());
    if (userId != null) {
      await _storage.write(key: _userId, value: userId.toString());
    }
  }

  Future<String?> accessToken() => _storage.read(key: _accessToken);
  Future<String?> refreshToken() => _storage.read(key: _refreshToken);

  /// 保存个人令牌：没有 refresh token，直接把过期时间放远，
  /// 避免启动时误走刷新流程。
  Future<void> savePersonalToken(String token, {int validDays = 3650}) async {
    final expiry = DateTime.now()
        .add(Duration(days: validDays))
        .millisecondsSinceEpoch;
    await _storage.write(key: _accessToken, value: token);
    await _storage.write(key: _tokenExpiry, value: expiry.toString());
    await _storage.delete(key: _refreshToken);
    await _storage.delete(key: _userId);
  }

  Future<int?> tokenExpiry() async {
    final raw = await _storage.read(key: _tokenExpiry);
    return raw == null ? null : int.tryParse(raw);
  }

  Future<bool> get hasSession async =>
      (await _storage.read(key: _refreshToken)) != null;

  Future<String?> username() => _storage.read(key: _username);

  Future<void> saveUsername(String username) =>
      _storage.write(key: _username, value: username);

  Future<void> clearSession() async {
    await _storage.delete(key: _accessToken);
    await _storage.delete(key: _refreshToken);
    await _storage.delete(key: _tokenExpiry);
    await _storage.delete(key: _userId);
    await _storage.delete(key: _username);
  }
}
