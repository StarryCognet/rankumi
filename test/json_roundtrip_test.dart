import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

void main() {
  test('Board.demo 的 JSON 往返完全一致', () {
    final board = Board.demo();
    final restored = Board.fromJson(
      jsonDecode(jsonEncode(board.toJson())) as Map<String, dynamic>,
    );

    expect(jsonEncode(restored.toJson()), jsonEncode(board.toJson()));
    expect(restored.title, board.title);
    expect(restored.items.length, board.items.length);
    expect(restored.tiers.length, board.tiers.length);
  });

  test('AnimeRef 全字段往返', () {
    final ref = AnimeRef(
      bangumiId: 123,
      bilibiliSeasonId: 456,
      title: 'Cowboy Bebop',
      titleCn: '星际牛仔',
      coverUrl: 'https://example.com/cover.jpg',
      bangumiScore: 8.9,
      bilibiliScore: 9.6,
      collectionRate: 9,
      eps: 26,
      date: '1998-04-03',
      url: 'https://bgm.tv/subject/123',
      source: 'bangumi',
      aliases: const ['星际牛仔', 'Cowboy Bebop'],
    );

    final restored = AnimeRef.fromJson(
      jsonDecode(jsonEncode(ref.toJson())) as Map<String, dynamic>,
    );

    expect(jsonEncode(restored.toJson()), jsonEncode(ref.toJson()));
    expect(restored.dedupeKeys, ref.dedupeKeys);
  });

  test('对决进行中的状态也能完整往返并继续', () async {
    final env = await createTestEnv();
    addTearDown(env.close);
    final board = buildTestBoard(count: 5);
    final controller = BoardController(board: board, app: env.app);
    addTearDown(controller.dispose);

    controller.startDuel(shuffle: false);
    controller.chooseDuel(true);

    final restored = Board.fromJson(
      jsonDecode(jsonEncode(controller.board.toJson())) as Map<String, dynamic>,
    );
    expect(restored.duel.active, isTrue);
    expect(restored.duel.currentKey, controller.board.duel.currentKey);
    expect(restored.duel.sorted, controller.board.duel.sorted);
    expect(restored.duel.pending, controller.board.duel.pending);
    expect(restored.duel.lo, controller.board.duel.lo);
    expect(restored.duel.hi, controller.board.duel.hi);
    expect(restored.duel.comparisons, controller.board.duel.comparisons);
  });
}
