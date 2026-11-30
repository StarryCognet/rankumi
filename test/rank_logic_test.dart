import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.close();
  });

  test('reorderRank 的旧 newIndex 语义（含 +1 偏移）', () {
    final board = buildTestBoard(count: 4);
    final controller = BoardController(board: board, app: env.app);
    final keys = keysOf(board.items);

    controller.reorderRank(0, 3);

    expect(keysOf(controller.board.items), [
      keys[1],
      keys[2],
      keys[0],
      keys[3],
    ]);

    controller.undo();
    expect(keysOf(controller.board.items), keys);

    controller.dispose();
  });

  test('reorderRankItem 使用已调整的 newIndex', () {
    final board = buildTestBoard(count: 4);
    final controller = BoardController(board: board, app: env.app);
    final keys = keysOf(board.items);

    controller.reorderRankItem(0, 2);

    expect(keysOf(controller.board.items), [
      keys[1],
      keys[2],
      keys[0],
      keys[3],
    ]);

    controller.dispose();
  });

  test('moveItemToRate 改分、按分组插入、保留 tierId', () {
    final board = buildTestBoard(count: 4, rates: [9, 7, null, 9]);
    final tierS = board.tiers.first.id;
    board.items.last.tierId = tierS;
    board.items.first.tierId = tierS;
    final controller = BoardController(board: board, app: env.app);
    final [first, second, third, fourth] = board.items.toList();

    controller.moveItemToRate(fourth.ref.key, 5, 0);

    expect(controller.board.itemByKey(fourth.ref.key)?.effectiveRate, 5);
    expect(controller.board.itemByKey(fourth.ref.key)?.tierId, tierS);
    expect(keysOf(controller.board.items), [
      first.ref.key,
      second.ref.key,
      fourth.ref.key,
      third.ref.key,
    ]);

    controller.moveItemToRate(first.ref.key, null, 0);

    expect(controller.board.itemByKey(first.ref.key)?.effectiveRate, 0);
    expect(keysOf(controller.board.items), [
      second.ref.key,
      fourth.ref.key,
      first.ref.key,
      third.ref.key,
    ]);

    controller.undo();
    expect(controller.board.itemByKey(first.ref.key)?.effectiveRate, 9);

    controller.dispose();
  });

  test('同分组内按 index 插入', () {
    final board = buildTestBoard(count: 3, rates: [9, 9, 7]);
    final controller = BoardController(board: board, app: env.app);
    final [first, second, third] = board.items.toList();

    controller.moveItemToRate(second.ref.key, 9, 0);

    expect(keysOf(controller.board.items), [
      second.ref.key,
      first.ref.key,
      third.ref.key,
    ]);

    controller.dispose();
  });
}
