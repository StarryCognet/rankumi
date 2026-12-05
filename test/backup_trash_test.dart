import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/repositories/settings_repository.dart';

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.close();
  });

  test('删除先进回收站，恢复后回到列表', () async {
    final board = buildTestBoard(count: 2);
    await env.app.boardsRepo.save(board);
    env.app.boards = [board];

    await env.app.deleteBoard(board.id);

    expect(env.app.boards, isEmpty);
    expect(env.app.trashedBoards.map((item) => item.id), [board.id]);

    await env.app.restoreBoard(board.id);

    expect(env.app.boards.map((item) => item.id), [board.id]);
    expect(env.app.trashedBoards, isEmpty);
  });

  test('恢复 ID 与活动谱冲突时生成新 ID，不覆盖活动谱', () async {
    final active = buildTestBoard(count: 1)..title = '活动谱';
    final trashed = Board.fromJson({
      ...buildTestBoard(count: 2).toJson(),
      'id': active.id,
      'title': '回收站谱',
    });
    await env.app.boardsRepo.save(active);
    await env.db.trashBoard(trashed.toJson());
    env.app.boards = [active];
    env.app.trashedBoards = [trashed];

    await env.app.restoreBoard(active.id);

    expect(env.app.boards, hasLength(2));
    expect(env.app.boards.map((board) => board.id).toSet(), hasLength(2));
    expect(
      env.app.boards.singleWhere((board) => board.id == active.id).title,
      '活动谱',
    );
    expect(
      env.app.boards.singleWhere((board) => board.id != active.id).title,
      '回收站谱（恢复）',
    );
    expect((await env.app.boardsRepo.load(active.id))?.title, '活动谱');
    expect(await env.db.loadTrashedBoards(), isEmpty);
  });

  test('备份事务失败时谱和设置都回滚', () async {
    final board = buildTestBoard(count: 1).toJson();

    await expectLater(
      env.db.importBackupData(
        boards: [board, board],
        settings: {SettingsRepository.themeMode: 'dark'},
      ),
      throwsA(anything),
    );

    expect(await env.db.loadBoards(), isEmpty);
    expect(await env.app.settings.get(SettingsRepository.themeMode), isNull);
  });

  test('坏设置在验证阶段失败，不导入任何榜单', () async {
    final board = buildTestBoard(count: 1).toJson();
    final backup = jsonEncode({
      'format': 'rankumi-backup',
      'version': 1,
      'boards': [board],
      'settings': {'proxyRules': 'not a proxy'},
    });

    await expectLater(env.app.importBackup(backup), throwsFormatException);

    expect(env.app.boards, isEmpty);
    expect(await env.db.loadBoards(), isEmpty);
  });

  test('彻底删除与清空回收站', () async {
    final first = buildTestBoard(count: 1);
    final second = buildTestBoard(count: 2);
    await env.app.boardsRepo.save(first);
    await env.app.boardsRepo.save(second);
    env.app.boards = [first, second];

    await env.app.deleteBoard(first.id);
    await env.app.deleteBoard(second.id);
    expect(env.app.trashedBoards.length, 2);

    await env.app.purgeTrashedBoard(first.id);
    expect(env.app.trashedBoards.length, 1);

    await env.app.emptyTrash();
    expect(env.app.trashedBoards, isEmpty);
  });

  test('全量备份可以重新导入，同 id 生成副本', () async {
    final board = buildTestBoard(count: 3);
    await env.app.boardsRepo.save(board);
    env.app.boards = [board];

    final backup = await env.app.exportBackup();
    final decoded = jsonDecode(backup) as Map<String, dynamic>;
    expect(decoded['format'], 'rankumi-backup');
    expect((decoded['boards'] as List).length, 1);

    final imported = await env.app.importBackup(backup);

    expect(imported, 1);
    expect(env.app.boards.length, 2);
    expect(env.app.boards.where((item) => item.title.contains('导入')).length, 1);
  });

  test('单张谱 JSON 也能从备份入口导入', () async {
    final board = Board.fromJson(buildTestBoard(count: 2).toJson());
    final imported = await env.app.importBackup(jsonEncode(board.toJson()));

    expect(imported, 1);
    expect(env.app.boards.length, 1);
    expect(env.app.boards.first.items.length, 2);
  });

  test('首页引导关闭后持久化', () async {
    expect(env.app.homeGuideDismissed, isFalse);

    await env.app.dismissHomeGuide();

    expect(env.app.homeGuideDismissed, isTrue);
    expect(
      await env.app.settings.get(SettingsRepository.homeGuideDismissed),
      'true',
    );
  });

  test('性能模式持久化', () async {
    expect(env.app.performanceMode, isFalse);

    await env.app.setPerformanceMode(true);

    expect(env.app.performanceMode, isTrue);
    expect(
      await env.app.settings.get(SettingsRepository.performanceMode),
      'true',
    );
  });
}
