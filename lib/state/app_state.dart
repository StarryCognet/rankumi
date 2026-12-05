import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/constants.dart';
import '../core/errors.dart';
import '../core/system_proxy.dart';
import '../data/app_database.dart';
import '../data/cover_cache.dart';
import '../data/local_photo_store.dart';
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
    LocalPhotoStore? localPhotos,
  }) : biliSession = biliSession ?? BilibiliWebSession(),
       updateService = updateService ?? UpdateService(),
       localPhotos = localPhotos ?? LocalPhotoStore.instance;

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

  /// 用户上传的本地照片（自定义图片条目）。
  final LocalPhotoStore localPhotos;

  List<Board> boards = [];
  List<Board> trashedBoards = [];
  String? username;
  String themeMode = 'system';
  String themeStyle = 'vivid';
  int themeSeed = 0xFFFF7A59;
  String proxyRules = '';
  bool homeGuideDismissed = false;
  bool performanceMode = false;

  /// 排序视图封面缩放：0.6–1.6，1.0 为默认。
  double coverScale = 1.0;
  String appVersion = kAppVersion;
  DateTime? lastUpdateCheck;
  String? dismissedUpdateVersion;
  UpdateInfo? availableUpdate;
  bool checkingUpdate = false;
  String? updateError;
  bool initialized = false;
  bool refreshingSession = false;
  final List<Future<bool> Function()> _windowCloseFlushers = [];

  bool get isLoggedIn => webSession.isLoggedIn || bangumi.hasToken;

  /// 编辑器注册保存回调，桌面关窗时先等待当前编辑谱落库。
  void registerWindowCloseFlusher(Future<bool> Function() flush) {
    _windowCloseFlushers.remove(flush);
    _windowCloseFlushers.add(flush);
  }

  void unregisterWindowCloseFlusher(Future<bool> Function() flush) {
    _windowCloseFlushers.remove(flush);
  }

  Future<bool> flushBeforeWindowClose() async {
    for (final flush in _windowCloseFlushers.reversed.toList()) {
      try {
        if (!await flush()) return false;
      } catch (error) {
        debugPrint('关窗前保存失败: $error');
        return false;
      }
    }
    return true;
  }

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
    final storedThemeMode = await settings.get(SettingsRepository.themeMode);
    themeMode = storedThemeMode ?? 'system';
    themeStyle = await settings.get(SettingsRepository.themeStyle) ?? 'vivid';
    themeSeed =
        int.tryParse(await settings.get(SettingsRepository.themeSeed) ?? '') ??
        0xFFFF7A59;
    homeGuideDismissed =
        await settings.get(SettingsRepository.homeGuideDismissed) == 'true';
    performanceMode =
        await settings.get(SettingsRepository.performanceMode) == 'true';
    coverScale =
        (double.tryParse(
                  await settings.get(SettingsRepository.coverScale) ?? '',
                ) ??
                1.0)
            .clamp(0.6, 1.6)
            .toDouble();
    _applyImageCacheLimits();
    proxyRules = await settings.get(SettingsRepository.proxyRules) ?? '';
    if (proxyRules.trim().isNotEmpty) {
      SystemProxy.setOverride(proxyRules);
      // bootstrap 时网络客户端已经按系统代理建好了，这里立刻换成手动代理。
      bangumi.refreshClient();
      bilibili.refreshClient();
      webSession.refreshClient();
      biliSession.refreshClient();
      auth.refreshClient();
      resetRankumiCacheManager();
    }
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
    trashedBoards = [];
    for (final entry in await db.loadTrashedBoards()) {
      try {
        trashedBoards.add(Board.fromJson(entry));
      } catch (error) {
        debugPrint('跳过无法读取的回收站记录：$error');
      }
    }
    final demoSeeded =
        await settings.get(SettingsRepository.demoSeeded) == 'true';
    if (!demoSeeded) {
      // 第一次启动只处理一次：老用户已有谱或改过设置就只记标记；
      // 只有真正的新用户才种一张示例谱，之后删光也不会复活。
      final hadProfile =
          storedThemeMode != null ||
          (username != null && username!.isNotEmpty) ||
          webSession.isLoggedIn ||
          biliSession.isLoggedIn;
      if (boards.isEmpty && !hadProfile) {
        final demo = Board.demo();
        await boardsRepo.save(demo);
        boards = [demo];
      }
      await settings.set(SettingsRepository.demoSeeded, 'true');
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
    if (ok == false) {
      await secure.clearBiliSession();
      biliSession.clear();
      notifyListeners();
      return;
    }
    // 网络/解析错误时无法判断登录态，保留原 cookie 供下次重试。
    if (ok == true) {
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
  }

  Future<void> completeBiliLogin() async {
    final ok = await biliSession.verify();
    if (ok != true) {
      throw AuthException(ok == null ? '网络异常，请重新验证 B 站登录' : 'B 站登录状态无效，请重新扫码。');
    }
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
    } catch (error) {
      // 网络、超时或无效 JSON 都不能阻断启动；保留旧 token，等后续请求决定是否重登。
      debugPrint('Bangumi OAuth 启动刷新失败，保留旧令牌: $error');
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

  /// 从 JSON 导入一张谱。
  /// 同 id 已存在时不覆盖，而是生成新 id、标题加「（导入）」，返回实际导入的谱。
  Future<Board> addBoardFromJson(Map<String, dynamic> json) async {
    final parsed = _parseImportedBoard(json);
    final existingIds = {
      ...boards.map((board) => board.id),
      ...trashedBoards.map((board) => board.id),
    };
    final conflict = existingIds.contains(parsed.id);
    final board = conflict
        ? Board.fromJson({
            ...json,
            'id': null,
            'title': parsed.title.trim().isEmpty
                ? '导入的谱'
                : '${parsed.title}（导入）',
          })
        : parsed;
    board.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await db.insertBoard(board.toJson());
    boards.insert(0, board);
    boards.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
    return board;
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

  /// 不写库，只让首页/探索重建。
  /// 编辑器自动保存已经落库，返回时若没有新改动就走这里，避免刷新 updatedAt。
  void notifyBoardListChanged() => notifyListeners();

  /// 删除先移入回收站，用户可以在设置里恢复或彻底清空。
  Future<void> deleteBoard(String id) async {
    final index = boards.indexWhere((board) => board.id == id);
    if (index >= 0) {
      final board = boards[index];
      await db.moveBoardToTrash(board.toJson());
      boards.removeAt(index);
      trashedBoards.insert(0, board);
    } else {
      await boardsRepo.delete(id);
    }
    notifyListeners();
  }

  Future<void> restoreBoard(String id) async {
    final index = trashedBoards.indexWhere((board) => board.id == id);
    if (index < 0) return;
    final trashed = trashedBoards[index];
    final conflictsWithActive = boards.any((board) => board.id == id);
    final restored = conflictsWithActive
        ? Board.fromJson({
            ...trashed.toJson(),
            'id': null,
            'title': trashed.title.trim().isEmpty
                ? '恢复的谱'
                : '${trashed.title}（恢复）',
          })
        : trashed;
    await db.restoreBoardFromTrash(restored.toJson(), trashId: id);
    trashedBoards.removeAt(index);
    boards.insert(0, restored);
    boards.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
  }

  Future<void> purgeTrashedBoard(String id) async {
    await db.removeTrashedBoard(id);
    trashedBoards.removeWhere((board) => board.id == id);
    notifyListeners();
  }

  Future<void> emptyTrash() async {
    await db.clearTrash();
    trashedBoards.clear();
    notifyListeners();
  }

  /// 删除没有被任何谱（含回收站）引用的本地照片，返回删除数量。
  /// 不做自动清理：撤销或从回收站恢复后封面仍要可用。
  Future<int> pruneUnusedLocalPhotos() async {
    final referenced = _referencedLocalCovers();
    final all = await localPhotos.listNames();
    var removed = 0;
    for (final name in all) {
      if (referenced.contains(name)) continue;
      await localPhotos.delete(name);
      removed++;
    }
    return removed;
  }

  /// 本地照片占用情况，供设置页展示。
  Future<({int count, int bytes})> localPhotoUsage() async {
    final names = await localPhotos.listNames();
    var bytes = 0;
    for (final name in names) {
      final data = await localPhotos.read(name);
      bytes += data?.length ?? 0;
    }
    return (count: names.length, bytes: bytes);
  }

  /// 全量备份：所有谱 + 非敏感设置 + 本地照片，便于换机和灾难恢复。
  /// 照片以 base64 内嵌，保证单个备份文件就是完整数据。
  Future<String> exportBackup() async {
    final photos = await localPhotos.encodeAll(_referencedLocalCovers());
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'rankumi-backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'boards': [for (final board in boards) board.toJson()],
      'settings': {
        'themeMode': themeMode,
        'themeStyle': themeStyle,
        'themeSeed': themeSeed,
        'username': username ?? '',
        'proxyRules': proxyRules,
        'coverScale': coverScale,
      },
      if (photos.isNotEmpty) 'localImages': photos,
    });
  }

  /// 当前所有谱（含回收站）引用到的本地照片文件名。
  Set<String> _referencedLocalCovers() {
    final result = <String>{};
    for (final board in [...boards, ...trashedBoards]) {
      for (final item in board.items) {
        final name = item.ref.localCover;
        if (name != null && name.isNotEmpty) result.add(name);
      }
    }
    return result;
  }

  /// 导入备份。兼容单张谱的 JSON 和全量备份；同 id 的谱会生成新 id。
  Future<int> importBackup(String raw) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('不是有效的番谱备份文件');
    }
    if (decoded['format'] == 'rankumi-backup') {
      if (decoded['version'] != 1) {
        throw const FormatException('不支持此版本的番谱备份');
      }
      final list = decoded['boards'];
      if (list is! List) throw const FormatException('备份里没有 boards 列表');

      // 先完整解析并验证，再进入事务。任意一张谱或设置无效都不落库。
      final importedSettings = _validateBackupSettings(decoded['settings']);
      final importedBoards = <Board>[];
      final existingIds = {
        ...boards.map((board) => board.id),
        ...trashedBoards.map((board) => board.id),
      };
      for (final rawBoard in list) {
        if (rawBoard is! Map<String, dynamic>) {
          throw const FormatException('备份中存在无效榜单');
        }
        final parsed = _parseImportedBoard(rawBoard);
        final board = existingIds.contains(parsed.id)
            ? Board.fromJson({
                ...rawBoard,
                'id': null,
                'title': parsed.title.isEmpty ? '导入的谱' : '${parsed.title}（导入）',
              })
            : parsed;
        if (!existingIds.add(board.id)) {
          throw const FormatException('无法为导入的榜单分配唯一 ID');
        }
        importedBoards.add(board);
      }

      await db.importBackupData(
        boards: [for (final board in importedBoards) board.toJson()],
        settings: importedSettings,
      );
      // 照片先于界面恢复：谱落库后立即把封面写回，避免刷新时闪占位图。
      final rawImages = decoded['localImages'];
      if (rawImages is Map) {
        await localPhotos.restoreAll({
          for (final entry in rawImages.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
        });
      }
      boards.insertAll(0, importedBoards);
      boards.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _applyImportedSettings(importedSettings);
      notifyListeners();
      return importedBoards.length;
    }
    if (decoded['items'] is! List) {
      throw const FormatException('不是番谱导出的 JSON（缺少 items 列表）');
    }
    await addBoardFromJson(decoded);
    return 1;
  }

  Board _parseImportedBoard(Map<String, dynamic> json) {
    if (json['items'] is! List) {
      throw const FormatException('榜单缺少有效的 items 列表');
    }
    final board = Board.fromJson(json);
    if (board.id.trim().isEmpty) {
      throw const FormatException('榜单 ID 不能为空');
    }
    final tierIds = {for (final tier in board.tiers) tier.id};
    if (tierIds.length != board.tiers.length) {
      throw const FormatException('备份中存在重复档位 ID');
    }
    final itemKeys = <String>{};
    final rawItems = json['items'] as List;
    for (var index = 0; index < board.items.length; index++) {
      final item = board.items[index];
      final rawItem = rawItems[index];
      if (rawItem is! Map) {
        throw const FormatException('备份中存在无效条目');
      }
      final rawRate = rawItem['myRate'];
      if (rawRate != null &&
          (rawRate is! num ||
              !rawRate.isFinite ||
              rawRate != rawRate.toInt() ||
              rawRate < 0 ||
              rawRate > 10)) {
        throw const FormatException('备份中存在非法评分');
      }
      if (!itemKeys.add(item.ref.key) ||
          (item.tierId != null && !tierIds.contains(item.tierId)) ||
          item.effectiveRate < 0 ||
          item.effectiveRate > 10) {
        throw const FormatException('备份中存在重复条目或非法评分/档位');
      }
    }
    return board;
  }

  Map<String, String> _validateBackupSettings(Object? raw) {
    if (raw == null) return {};
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('备份中的设置格式无效');
    }
    final result = <String, String>{};
    final mode = raw['themeMode'];
    if (mode != null) {
      if (mode is! String || !{'system', 'light', 'dark'}.contains(mode)) {
        throw const FormatException('备份中的主题模式无效');
      }
      result[SettingsRepository.themeMode] = mode;
    }
    final style = raw['themeStyle'];
    if (style != null) {
      if (style is! String || style.trim().isEmpty) {
        throw const FormatException('备份中的主题样式无效');
      }
      result[SettingsRepository.themeStyle] = style;
    }
    final seed = raw['themeSeed'];
    if (seed != null) {
      if (seed is! num || !seed.isFinite) {
        throw const FormatException('备份中的主题颜色无效');
      }
      result[SettingsRepository.themeSeed] = '${seed.toInt()}';
    }
    final name = raw['username'];
    if (name != null) {
      if (name is! String) throw const FormatException('备份中的用户名无效');
      if (name.trim().isNotEmpty) {
        result[SettingsRepository.lastUsername] = name.trim();
      }
    }
    final proxy = raw['proxyRules'];
    if (proxy != null) {
      if (proxy is! String) throw const FormatException('备份中的代理设置无效');
      final value = proxy.trim();
      if (value.isNotEmpty) {
        final uri = Uri.tryParse(
          value.contains('://') ? value : 'http://$value',
        );
        if (uri == null ||
            uri.scheme != 'http' ||
            uri.host.isEmpty ||
            !uri.hasPort ||
            uri.userInfo.isNotEmpty ||
            (uri.path.isNotEmpty && uri.path != '/') ||
            uri.hasQuery ||
            uri.hasFragment) {
          throw const FormatException('备份中的代理地址无效');
        }
      }
      result[SettingsRepository.proxyRules] = value;
    }
    final cover = raw['coverScale'];
    if (cover != null) {
      if (cover is! num || !cover.isFinite) {
        throw const FormatException('备份中的封面大小无效');
      }
      result[SettingsRepository.coverScale] =
          '${cover.toDouble().clamp(0.6, 1.6)}';
    }
    return result;
  }

  void _applyImportedSettings(Map<String, String> imported) {
    final mode = imported[SettingsRepository.themeMode];
    final style = imported[SettingsRepository.themeStyle];
    final seed = imported[SettingsRepository.themeSeed];
    final name = imported[SettingsRepository.lastUsername];
    final cover = imported[SettingsRepository.coverScale];
    if (mode != null) themeMode = mode;
    if (style != null) themeStyle = style;
    if (seed != null) themeSeed = int.parse(seed);
    if (name != null) username = name;
    if (cover != null) coverScale = double.parse(cover);

    if (imported.containsKey(SettingsRepository.proxyRules)) {
      final proxy = imported[SettingsRepository.proxyRules]!;
      if (proxy != proxyRules) {
        SystemProxy.setOverride(proxy);
        proxyRules = proxy;
        bangumi.refreshClient();
        bilibili.refreshClient();
        webSession.refreshClient();
        biliSession.refreshClient();
        auth.refreshClient();
        resetRankumiCacheManager();
      }
    }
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

  Future<void> dismissHomeGuide() async {
    if (homeGuideDismissed) return;
    homeGuideDismissed = true;
    await settings.set(SettingsRepository.homeGuideDismissed, 'true');
    notifyListeners();
  }

  Future<void> setCoverScale(double value) async {
    final next = value.clamp(0.6, 1.6).toDouble();
    if (coverScale == next) return;
    coverScale = next;
    await settings.set(SettingsRepository.coverScale, '$next');
    notifyListeners();
  }

  Future<void> setPerformanceMode(bool value) async {
    if (performanceMode == value) return;
    performanceMode = value;
    await settings.set(SettingsRepository.performanceMode, '$value');
    _applyImageCacheLimits();
    notifyListeners();
  }

  void _applyImageCacheLimits() {
    try {
      final cache = PaintingBinding.instance.imageCache;
      if (performanceMode) {
        // 低端机：减少解码后位图常驻，滚动时更不容易 OOM/掉帧。
        cache.maximumSize = 200;
        cache.maximumSizeBytes = 48 << 20;
      } else {
        cache.maximumSize = 1000;
        cache.maximumSizeBytes = 100 << 20;
      }
    } catch (_) {
      // 纯单元测试没有 Flutter binding；真实 App 里一定会初始化。
    }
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

  /// 保存手动代理并立刻重建所有网络客户端，不用重启 App。
  Future<void> setProxyRules(String raw) async {
    final next = raw.trim();
    // 先验证地址，避免将错误配置写入设置导致下次启动失败。
    SystemProxy.setOverride(next);
    proxyRules = next;
    await settings.set(SettingsRepository.proxyRules, proxyRules);
    bangumi.refreshClient();
    bilibili.refreshClient();
    webSession.refreshClient();
    biliSession.refreshClient();
    auth.refreshClient();
    resetRankumiCacheManager();
    notifyListeners();
  }

  /// 四项连通性自检：Bangumi API、B 站 API、封面 CDN、GitHub Releases。
  Future<List<NetworkProbe>> diagnoseNetwork() async {
    final client = SystemProxy.createHttpClient();
    Future<NetworkProbe> probe(String name, String url) async {
      try {
        final request = await client
            .headUrl(Uri.parse(url))
            .timeout(const Duration(seconds: 12));
        final response = await request.close().timeout(
          const Duration(seconds: 12),
        );
        await response.drain<void>();
        return NetworkProbe(
          name,
          response.statusCode >= 200 && response.statusCode < 400,
          'HTTP ${response.statusCode}',
        );
      } catch (error) {
        return NetworkProbe(name, false, '$error');
      }
    }

    try {
      return await Future.wait([
        probe('Bangumi API', '$kBangumiApiBase/v0/subjects/2'),
        probe('B 站 API', '$kBilibiliApiBase/x/web-interface/nav'),
        probe('Bangumi 封面 CDN', 'https://lain.bgm.tv'),
        probe(
          'GitHub Releases',
          'https://github.com/StarryCognet/rankumi/releases.atom',
        ),
      ]);
    } finally {
      client.close(force: true);
    }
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
    if (bangumi.hasToken) {
      // 网页 Cookie 与令牌若属于不同账号，禁止使用旧令牌写入新账号的收藏。
      String? tokenUser;
      try {
        tokenUser = (await bangumi.getMe())?.username;
      } catch (_) {}
      if (tokenUser?.toLowerCase() != name.toLowerCase()) {
        await secure.clearSession();
        bangumi.setToken(null);
      }
    }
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
      if (webSession.isLoggedIn &&
          webSession.username?.toLowerCase() != me.username.toLowerCase()) {
        await secure.clearWebSession();
        webSession.clear();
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
        if (webSession.isLoggedIn &&
            webSession.username?.toLowerCase() != me.username.toLowerCase()) {
          await secure.clearWebSession();
          webSession.clear();
        }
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
      if (webSession.isLoggedIn &&
          webSession.username?.toLowerCase() != me.username.toLowerCase()) {
        await secure.clearWebSession();
        webSession.clear();
      }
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

/// 只允许最新一次异步请求提交结果，旧请求完成时会被忽略。
class RequestEpoch {
  int _value = 0;

  int next() => ++_value;

  int invalidate() => ++_value;

  bool isCurrent(int value) => value == _value;
}

class NetworkProbe {
  const NetworkProbe(this.name, this.ok, this.detail);

  final String name;
  final bool ok;
  final String detail;
}
