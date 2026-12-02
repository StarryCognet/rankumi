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

  /// 手动代理，例如 `127.0.0.1:7890`；空字符串表示跟随系统。
  static const String proxyRules = 'proxy_rules';

  /// 首页新手引导是否已关闭。
  static const String homeGuideDismissed = 'home_guide_dismissed';

  /// 低端机性能模式：关闭动画、收紧图片缓存、降低大谱首屏渲染量。
  static const String performanceMode = 'performance_mode';

  /// 排序视图的封面缩放，1.0 为默认大小；无极调节，范围 0.6–1.6。
  static const String coverScale = 'cover_scale';

  /// 示例谱只种一次：用户删光所有谱后，重启不应再自动出现。
  static const String demoSeeded = 'demo_seeded';
  static const String clientId = 'bangumi_client_id';
  static const String oauthRedirect = 'oauth_redirect';

  Future<String?> get(String key) => _db.getSetting(key);

  Future<void> set(String key, String value) => _db.setSetting(key, value);

  Future<void> remove(String key) => _db.setSetting(key, '');

  Future<Map<String, String>> all() => _db.allSettings();
}
