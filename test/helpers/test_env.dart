import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/app_database.dart';
import 'package:rankumi/data/local_photo_store.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';
import 'package:rankumi/data/repositories/board_repository.dart';
import 'package:rankumi/data/repositories/settings_repository.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/data/sources/bangumi_auth.dart';
import 'package:rankumi/data/sources/bangumi_web_session.dart';
import 'package:rankumi/data/sources/bilibili_api.dart';
import 'package:rankumi/data/sources/bilibili_web_session.dart';
import 'package:rankumi/data/sources/secure_store.dart';
import 'package:rankumi/data/update_service.dart';
import 'package:rankumi/state/app_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 默认断网：未显式注入 mock 的请求立刻得到 400，测试不会访问真实网络。
/// 用 400 而不是 5xx，避免 JsonHttp 对这些请求做有限重试、拖慢 widget 测试。
http.Client _offlineClient() =>
    MockClient((_) async => http.Response('{"error":"offline"}', 400));

class TestEnv {
  TestEnv({
    required this.app,
    required this.db,
    required this.photoDirectory,
    required this.localPhotos,
  });

  final AppState app;
  final AppDatabase db;
  final Directory photoDirectory;
  final LocalPhotoStore localPhotos;

  Future<void> close() async {
    await db.close();
    try {
      await photoDirectory.delete(recursive: true);
    } catch (_) {
      // 临时目录可能已被清理，忽略。
    }
  }
}

/// 用内存 SQLite 搭一个真实的 AppState；BoardController 的自动保存与
/// JSON 序列化都能照常跑，不依赖任何平台插件。
Future<TestEnv> createTestEnv({
  BangumiApi? bangumi,
  BilibiliApi? bilibili,
  BangumiAuth? auth,
  SecureStore? secure,
  BangumiWebSession? webSession,
  BilibiliWebSession? biliSession,
  UpdateService? updateService,
}) async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = await AppDatabase.openAt(inMemoryDatabasePath);
  final offline = _offlineClient();
  // 本地照片写到临时目录：不碰真实应用数据，也不依赖 path_provider 插件。
  final photoDirectory = await Directory.systemTemp.createTemp(
    'rankumi_photos_',
  );
  final localPhotos = LocalPhotoStore(root: photoDirectory);
  LocalPhotoStore.useForTest(photoDirectory);
  final app = AppState(
    db: db,
    boardsRepo: BoardRepository(db),
    settings: SettingsRepository(db),
    secure: secure ?? SecureStore(),
    bangumi: bangumi ?? BangumiApi(http: JsonHttp(client: offline)),
    bilibili: bilibili ?? BilibiliApi(http: JsonHttp(client: offline)),
    auth: auth ?? BangumiAuth(client: offline),
    webSession: webSession ?? BangumiWebSession(),
    biliSession: biliSession,
    updateService: updateService ?? UpdateService(client: offline),
    localPhotos: localPhotos,
  );
  return TestEnv(
    app: app,
    db: db,
    photoDirectory: photoDirectory,
    localPhotos: localPhotos,
  );
}

/// 不带网络、带各自评分的测试榜单。
Board buildTestBoard({int count = 5, List<int?>? rates}) {
  final items = <BoardItem>[];
  for (var i = 0; i < count; i++) {
    items.add(
      BoardItem(
        ref: AnimeRef(title: '测试番 $i', source: 'manual'),
        myRate: rates != null && i < rates.length ? rates[i] : null,
      ),
    );
  }
  return Board(title: '测试谱', tiers: Tier.defaults(), items: items);
}

List<String> keysOf(List<BoardItem> items) =>
    items.map((item) => item.ref.key).toList();
