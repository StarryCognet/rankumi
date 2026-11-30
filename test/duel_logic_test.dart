import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/board.dart';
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

  test('对决跑完得到无重复、无遗漏的全序，并写回 items', () {
    final board = buildTestBoard(count: 6);
    final controller = BoardController(board: board, app: env.app);
    final originalKeys = keysOf(board.items).toSet();

    controller.startDuel(shuffle: false);

    var guard = 0;
    while (controller.board.duel.inProgress && guard++ < 1000) {
      controller.chooseDuel(true);
    }

    expect(controller.board.duel.finished, isTrue);
    expect(controller.board.duel.active, isFalse);
    expect(controller.board.duel.comparisons, greaterThan(0));

    final sorted = controller.board.duel.sorted;
    expect(sorted.length, 6);
    expect(sorted.toSet().length, 6);
    expect(sorted.toSet(), originalKeys);
    expect(keysOf(controller.board.items), sorted);

    controller.dispose();
  });

  test('中途序列化后能继续排完', () {
    final board = buildTestBoard(count: 5);
    final controller = BoardController(board: board, app: env.app);
    final originalKeys = keysOf(board.items).toSet();

    controller.startDuel(shuffle: false);
    controller.chooseDuel(true);
    controller.chooseDuel(false);

    final snapshot = Board.fromJson(
      jsonDecode(jsonEncode(controller.board.toJson())) as Map<String, dynamic>,
    );
    expect(snapshot.duel.inProgress, isTrue);

    final resumed = BoardController(board: snapshot, app: env.app);
    var guard = 0;
    while (resumed.board.duel.inProgress && guard++ < 1000) {
      resumed.chooseDuel(false);
    }

    expect(resumed.board.duel.finished, isTrue);
    expect(keysOf(resumed.board.items).toSet(), originalKeys);
    expect(keysOf(resumed.board.items).length, 5);

    controller.dispose();
    resumed.dispose();
  });

  test('跳过不会丢条目，跳过的排到末尾', () {
    final board = buildTestBoard(count: 4);
    final controller = BoardController(board: board, app: env.app);
    final originalKeys = keysOf(board.items).toSet();

    controller.startDuel(shuffle: false);
    final skipped = controller.board.duel.currentKey;
    expect(skipped, isNotNull);
    controller.skipDuel();

    var guard = 0;
    while (controller.board.duel.inProgress && guard++ < 1000) {
      controller.chooseDuel(true);
    }

    expect(controller.board.duel.finished, isTrue);
    expect(keysOf(controller.board.items).toSet(), originalKeys);
    expect(keysOf(controller.board.items).length, 4);
    expect(controller.board.items.last.ref.key, skipped);

    controller.dispose();
  });
}
