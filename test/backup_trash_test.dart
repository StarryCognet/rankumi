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

    final backup = env.app.exportBackup();
    final decoded = jsonDecode(backup) as Map<String, dynamic>;
    expect(decoded['format'], 'rankumi-backup');
    expect((decoded['boards'] as List).length, 1);

    final imported = await env.app.importBackup(backup);

    expect(imported, 1);
    expect(env.app.boards.length, 2);
    expect(
      env.app.boards.where((item) => item.title.contains('导入')).length,
      1,
    );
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
