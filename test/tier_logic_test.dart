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

  test('跨档位移动保持条目总数不变，且可撤销', () {
    final board = buildTestBoard(count: 4);
    final controller = BoardController(board: board, app: env.app);
    final tierS = board.tiers.first.id;
    final key = board.items.last.ref.key;

    controller.moveItem(key, tierS, 0);

    expect(controller.board.itemsInTier(tierS).first.ref.key, key);
    expect(controller.itemCount, 4);
    expect(controller.canUndo, isTrue);

    controller.undo();

    expect(controller.board.itemsInTier(tierS), isEmpty);
    expect(controller.board.itemByKey(key)?.tierId, isNull);
    expect(controller.itemCount, 4);

    controller.dispose();
  });

  test('同档位排序按 index 插入', () {
    final board = buildTestBoard(count: 3);
    final controller = BoardController(board: board, app: env.app);
    final tierA = board.tiers[1].id;
    final [first, second, third] = board.items.toList();

    controller.moveItem(first.ref.key, tierA, 0);
    controller.moveItem(second.ref.key, tierA, 1);
    controller.moveItem(third.ref.key, tierA, 1);

    expect(keysOf(controller.board.itemsInTier(tierA)), [
      first.ref.key,
      third.ref.key,
      second.ref.key,
    ]);

    controller.dispose();
  });

  test('删除档位把条目退回未分级，撤销后恢复', () {
    final board = buildTestBoard(count: 2);
    final controller = BoardController(board: board, app: env.app);
    final tierB = board.tiers[2].id;
    final key = board.items.first.ref.key;

    controller.moveItem(key, tierB, 0);
    expect(controller.board.itemByKey(key)?.tierId, tierB);

    controller.deleteTier(tierB);
    expect(controller.board.tierById(tierB), isNull);
    expect(controller.board.itemByKey(key)?.tierId, isNull);

    controller.undo();
    expect(controller.board.tierById(tierB), isNotNull);
    expect(controller.board.itemByKey(key)?.tierId, tierB);

    controller.dispose();
  });
}
