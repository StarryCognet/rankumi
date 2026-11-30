import '../app_database.dart';

/// 非敏感设置的键值仓库。
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  static const String themeMode = 'theme_mode';
  static const String themeStyle = 'theme_style';
  static const String themeSeed = 'theme_seed';
  static const String updateCheckedAt = 'update_checked_at';
  static const String dismissedUpdateVersion = 'dismissed_update_version';
  static const String lastUsername = 'last_username';
  static const String clientId = 'bangumi_client_id';
  static const String oauthRedirect = 'oauth_redirect';

  Future<String?> get(String key) => _db.getSetting(key);

  Future<void> set(String key, String value) => _db.setSetting(key, value);

  Future<void> remove(String key) => _db.setSetting(key, '');

  Future<Map<String, String>> all() => _db.allSettings();
}
