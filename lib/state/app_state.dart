import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/constants.dart';
import '../core/errors.dart';
import '../data/app_database.dart';
import '../data/models/board.dart';
import '../data/models/tier.dart';
import '../data/repositories/board_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/sources/bangumi_api.dart';
import '../data/sources/bangumi_auth.dart';
import '../data/sources/bangumi_web_session.dart';
import '../data/sources/bilibili_api.dart';
import '../data/sources/bilibili_web_session.dart';
import '../data/update_service.dart';
import '../data/sources/secure_store.dart';

/// 全局状态：数据库、仓库、API、登录态、榜单列表。
class AppState extends ChangeNotifier {
  AppState({
    required this.db,
    required this.boardsRepo,
    required this.settings,
    required this.secure,
    required this.bangumi,
    required this.bilibili,
    required this.auth,
    required this.webSession,
    BilibiliWebSession? biliSession,
    UpdateService? updateService,
  }) : biliSession = biliSession ?? BilibiliWebSession(),
       updateService = updateService ?? UpdateService();

  final AppDatabase db;
  final BoardRepository boardsRepo;
  final SettingsRepository settings;
  final SecureStore secure;
  final BangumiApi bangumi;
  final BilibiliApi bilibili;
  final BangumiAuth auth;
  final BangumiWebSession webSession;
  final BilibiliWebSession biliSession;
  final UpdateService updateService;

  List<Board> boards = [];
  String? username;
  String themeMode = 'system';
  String themeStyle = 'vivid';
  int themeSeed = 0xFFFF7A59;
  String appVersion = kAppVersion;
  DateTime? lastUpdateCheck;
  String? dismissedUpdateVersion;
  UpdateInfo? availableUpdate;
  bool checkingUpdate = false;
  String? updateError;
  bool initialized = false;
  bool refreshingSession = false;

  bool get isLoggedIn => webSession.isLoggedIn || bangumi.hasToken;

  bool get isBiliLoggedIn => biliSession.isLoggedIn;

  /// 兼容旧调用点；登录不一定来自 OAuth。
  bool get hasOAuthToken => isLoggedIn;

  String get displayUser =>
      (username == null || username!.isEmpty) ? '未登录' : username!;

  static Future<AppState> bootstrap() async {
    final db = await AppDatabase.open();
    final state = AppState(
      db: db,
      boardsRepo: BoardRepository(db),
      settings: SettingsRepository(db),
      secure: SecureStore(),
      bangumi: BangumiApi(),
      bilibili: BilibiliApi(),
      auth: BangumiAuth(),
      webSession: BangumiWebSession(),
    );
    await state.init();
    return state;
  }

  Future<void> init() async {
    themeMode = await settings.get(SettingsRepository.themeMode) ?? 'system';
    themeStyle = await settings.get(SettingsRepository.themeStyle) ?? 'vivid';
    themeSeed =
        int.tryParse(await settings.get(SettingsRepository.themeSeed) ?? '') ??
        0xFFFF7A59;
    username = await settings.get(SettingsRepository.lastUsername);
    lastUpdateCheck = DateTime.fromMillisecondsSinceEpoch(
      int.tryParse(
            await settings.get(SettingsRepository.updateCheckedAt) ?? '',
          ) ??
          0,
    );
    if (lastUpdateCheck!.millisecondsSinceEpoch == 0) lastUpdateCheck = null;
    dismissedUpdateVersion = await settings.get(
      SettingsRepository.dismissedUpdateVersion,
    );
    try {
      appVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      appVersion = kAppVersion;
    }

    final savedBili = await secure.readBiliSession();
    if (savedBili != null) {
      biliSession.restore(
        cookies: savedBili.$1,
        uid: savedBili.$2,
        username: savedBili.$3,
      );
      unawaited(_verifyBiliSession());
    }

    final savedWeb = await secure.readWebSession();
    if (savedWeb != null) {
      webSession.restore(cookies: savedWeb.$1, username: savedWeb.$2);
      if (savedWeb.$2 != null && savedWeb.$2!.isNotEmpty) {
        username = savedWeb.$2;
      }
    }

    final token = await secure.accessToken();
    if (token != null && token.isNotEmpty) {
      bangumi.setToken(token);
      await _refreshIfNeeded();
    }

    boards = await boardsRepo.loadAll();
    if (boards.isEmpty) {
      final demo = Board.demo();
      await boardsRepo.save(demo);
      boards = [demo];
    }
    boards.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    initialized = true;
    notifyListeners();

    if (webSession.isLoggedIn) {
      unawaited(_verifyWebSession());
    }
  }

  Future<void> _verifyBiliSession() async {
    if (!biliSession.isLoggedIn) return;
    final ok = await biliSession.verify();
    if (!ok) return;
    final uid = biliSession.uid;
    if (uid != null) {
      await secure.saveBiliSession(
        biliSession.cookieSnapshot,
        uid,
        biliSession.username ?? '',
      );
      notifyListeners();
    }
  }

  Future<void> completeBiliLogin() async {
    final ok = await biliSession.verify();
    if (!ok) throw AuthException('B 站登录状态无效，请重新扫码。');
    final uid = biliSession.uid;
    if (uid == null) throw AuthException('B 站没有返回 UID。');
    await secure.saveBiliSession(
      biliSession.cookieSnapshot,
      uid,
      biliSession.username ?? '',
    );
    notifyListeners();
  }

  Future<void> logoutBili() async {
    await secure.clearBiliSession();
    biliSession.clear();
    notifyListeners();
  }

  Future<void> _verifyWebSession() async {
    final previous = webSession.username;
    final valid = await webSession.verify();
    if (valid == false) {
      webSession.clear();
      await secure.clearWebSession();
      notifyListeners();
      return;
    }
    if (valid == true) {
      final name = webSession.username ?? previous;
      if (name != null && name.isNotEmpty) {
        if (name != username) {
          await setUsername(name);
          await secure.saveUsername(name);
        }
        await secure.saveWebSession(webSession.cookieSnapshot, name);
      }
      notifyListeners();
    }
  }

  Future<void> _refreshIfNeeded() async {
    try {
      if (!await auth.needsRefresh()) return;
      final (clientId, clientSecret) = await secure.readClient();
      if (clientId == null || clientSecret == null) return;
      refreshingSession = true;
      notifyListeners();
      final bundle = await auth.refresh(
        clientId: clientId,
        clientSecret: clientSecret,
      );
      bangumi.setToken(bundle.accessToken);
    } on AuthException {
      // 刷新失败不致命：保留旧 token，等 401 时再提示重新登录。
    } finally {
      refreshingSession = false;
      notifyListeners();
    }
  }

  Future<Board> createBoard({
    BoardMode mode = BoardMode.tier,
    String title = '新的谱',
    List<Tier>? tiers,
  }) async {
    final board = Board(title: title, mode: mode, tiers: tiers);
    await boardsRepo.save(board);
    boards.insert(0, board);
    notifyListeners();
    return board;
  }

  Future<void> addBoardFromJson(Map<String, dynamic> json) async {
    final board = Board.fromJson(json);
    await boardsRepo.save(board);
    boards.removeWhere((b) => b.id == board.id);
    boards.insert(0, board);
    notifyListeners();
  }

  /// 编辑器自动保存时用 `notify: false`：只落库和更新内存，
  /// 不必每 500ms 让首页/探索/设置一起重建；返回首页时 flush 会统一通知。
  Future<void> saveBoard(Board board, {bool notify = true}) async {
    await boardsRepo.save(board);
    final index = boards.indexWhere((b) => b.id == board.id);
    if (index >= 0) {
      boards[index] = board;
    } else {
      boards.insert(0, board);
    }
    boards.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (notify) notifyListeners();
  }

  Future<void> deleteBoard(String id) async {
    await boardsRepo.delete(id);
    boards.removeWhere((b) => b.id == id);
    notifyListeners();
  }

  Future<void> duplicateBoard(Board source) async {
    final copy = source.copy();
    final newBoard = Board(
      title: '${source.title} 副本',
      subtitle: source.subtitle,
      mode: source.mode,
      tiers: copy.tiers,
      items: copy.items,
      style: copy.style,
    );
    await boardsRepo.save(newBoard);
    boards.insert(0, newBoard);
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
    await settings.set(SettingsRepository.themeMode, mode);
    notifyListeners();
  }

  Future<void> setThemeStyle(String style) async {
    themeStyle = style;
    await settings.set(SettingsRepository.themeStyle, style);
    notifyListeners();
  }

  Future<void> setThemeSeed(int seed) async {
    themeSeed = seed;
    await settings.set(SettingsRepository.themeSeed, '$seed');
    notifyListeners();
  }

  Future<void> setUsername(String value) async {
    username = value.trim();
    await settings.set(SettingsRepository.lastUsername, username ?? '');
    notifyListeners();
  }

  Future<void> saveClientConfig({
    required String clientId,
    required String clientSecret,
  }) async {
    await secure.saveClient(clientId, clientSecret);
  }

  /// 邮箱密码登录：登录 Bangumi 网页，保存 cookie（不保存密码）。
  /// 仅用于导入自己的收藏；未登录也能使用 App。
  Future<void> loginWithPassword({
    required String email,
    required String password,
    String? captcha,
  }) async {
    final name = await webSession.login(
      email: email,
      password: password,
      captcha: captcha,
    );
    await secure.saveWebSession(webSession.cookieSnapshot, name);
    await setUsername(name);
    await secure.saveUsername(name);
    notifyListeners();
  }

  /// 个人令牌登录：不需要 OAuth 应用，直接验证 access token。
  Future<void> loginWithToken(String token) async {
    final value = token.trim();
    if (value.isEmpty) {
      throw AuthException('先粘贴 Bangumi 个人令牌。');
    }
    final previous = bangumi.token;
    bangumi.setToken(value);
    try {
      final me = await bangumi.getMe();
      if (me == null || me.username.isEmpty) {
        throw AuthException('令牌无效：拿不到用户信息。');
      }
      await secure.savePersonalToken(value);
      await setUsername(me.username);
      await secure.saveUsername(me.username);
      notifyListeners();
    } on ApiException catch (error) {
      bangumi.setToken(previous);
      if (error.statusCode == 401 || error.statusCode == 403) {
        throw AuthException('令牌无效或已过期，请重新生成一个。');
      }
      throw AuthException('验证令牌失败：${error.message}');
    } catch (error) {
      bangumi.setToken(previous);
      rethrow;
    }
  }

  /// 桌面端：本地回环收 code → 换 token → 拉用户名。
  Future<void> loginDesktop({
    required String clientId,
    required String clientSecret,
  }) async {
    await secure.saveClient(clientId, clientSecret);
    final bundle = await auth.loginDesktop(
      clientId: clientId,
      clientSecret: clientSecret,
    );
    bangumi.setToken(bundle.accessToken);
    try {
      final me = await bangumi.getMe();
      if (me != null && me.username.isNotEmpty) {
        await setUsername(me.username);
        await secure.saveUsername(me.username);
      }
    } on ApiException {
      // token 已经到手，用户信息拉取失败不阻塞登录。
    }
    notifyListeners();
  }

  Future<void> completeOAuth({
    required String clientId,
    required String clientSecret,
    required String code,
    required String redirectUri,
  }) async {
    await secure.saveClient(clientId, clientSecret);
    final bundle = await auth.exchangeCode(
      clientId: clientId,
      clientSecret: clientSecret,
      code: code,
      redirectUri: redirectUri,
    );
    bangumi.setToken(bundle.accessToken);
    final me = await bangumi.getMe();
    if (me != null && me.username.isNotEmpty) {
      await setUsername(me.username);
      await secure.saveUsername(me.username);
    }
    notifyListeners();
  }

  bool get shouldAutoCheckUpdate {
    final last = lastUpdateCheck;
    return last == null ||
        DateTime.now().difference(last) >= const Duration(hours: 24);
  }

  bool isUpdateDismissed(String version) => dismissedUpdateVersion == version;

  Future<void> dismissUpdate(String version) async {
    dismissedUpdateVersion = version;
    await settings.set(SettingsRepository.dismissedUpdateVersion, version);
    notifyListeners();
  }

  /// 检查 GitHub 最新 Release；非 force 时 24h 内只查一次。
  Future<UpdateInfo?> checkForUpdate({bool force = false}) async {
    if (!force && !shouldAutoCheckUpdate) return null;
    checkingUpdate = true;
    updateError = null;
    notifyListeners();
    try {
      final info = await updateService.check();
      lastUpdateCheck = DateTime.now();
      await settings.set(
        SettingsRepository.updateCheckedAt,
        '${lastUpdateCheck!.millisecondsSinceEpoch}',
      );
      availableUpdate = info.hasUpdate ? info : null;
      return info;
    } catch (error) {
      updateError = error.toString();
      rethrow;
    } finally {
      checkingUpdate = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await secure.clearSession();
    await secure.clearWebSession();
    bangumi.setToken(null);
    webSession.clear();
    await setUsername('');
    notifyListeners();
  }

  /// 把收藏条目批量加入榜单时的去重判断。
  static bool shareKey(Board board, String key) =>
      board.items.any((item) => item.ref.key == key);

  Future<void> disposeAll() async {
    await db.close();
  }

  String encodeBoard(Board board) =>
      const JsonEncoder.withIndent('  ').convert(board.toJson());

  Board decodeBoard(String raw) =>
      Board.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
