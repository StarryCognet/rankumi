import 'package:rankumi/data/app_database.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';
import 'package:rankumi/data/repositories/board_repository.dart';
import 'package:rankumi/data/repositories/settings_repository.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/data/sources/bangumi_auth.dart';
import 'package:rankumi/data/sources/bangumi_web_session.dart';
import 'package:rankumi/data/sources/bilibili_api.dart';
import 'package:rankumi/data/sources/secure_store.dart';
import 'package:rankumi/state/app_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class TestEnv {
  TestEnv({required this.app, required this.db});

  final AppState app;
  final AppDatabase db;

  Future<void> close() => db.close();
}

/// 用内存 SQLite 搭一个真实的 AppState；BoardController 的自动保存与
/// JSON 序列化都能照常跑，不依赖任何平台插件。
Future<TestEnv> createTestEnv() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = await AppDatabase.openAt(inMemoryDatabasePath);
  final app = AppState(
    db: db,
    boardsRepo: BoardRepository(db),
    settings: SettingsRepository(db),
    secure: SecureStore(),
    bangumi: BangumiApi(),
    bilibili: BilibiliApi(),
    auth: BangumiAuth(),
    webSession: BangumiWebSession(),
  );
  return TestEnv(app: app, db: db);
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
