import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

Board buildScoredBoard() {
  final items = [
    BoardItem(
      ref: AnimeRef(
        title: '高分',
        bangumiScore: 9.2,
        collectionRate: 9,
      ),
    ),
    BoardItem(
      ref: AnimeRef(
        title: '中分',
        bangumiScore: 7.4,
        collectionRate: 7,
      ),
    ),
    BoardItem(
      ref: AnimeRef(
        title: '低分',
        bangumiScore: 5.1,
        collectionRate: 5,
      ),
    ),
    BoardItem(ref: AnimeRef(title: '无评分')),
  ];
  return Board(title: '批量测试', tiers: Tier.defaults(), items: items);
}

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.close();
  });

  test('批量评分只产生一次撤销，且能整体还原', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    final keys = board.items.map((item) => item.ref.key).toList();

    final changed = controller.setRateMany(keys, 8);

    expect(changed, 4);
    expect(
      controller.board.items.every((item) => item.effectiveRate == 8),
      isTrue,
    );
    controller.undo();
    expect(
      controller.board.items.every((item) => item.effectiveRate == 0),
      isTrue,
    );

    controller.dispose();
  });

  test('批量移档保持顺序，撤销后全部回到未分级', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    final tier = board.tiers[1].id;
    final keys = board.items.map((item) => item.ref.key).toList();

    controller.moveItemsToTier(keys, tier);

    expect(
      controller.board.itemsInTier(tier).map((item) => item.ref.key),
      keys,
    );
    expect(
      controller.board.items.where((item) => item.tierId == null),
      isEmpty,
    );

    controller.undo();
    expect(
      controller.board.items.every((item) => item.tierId == null),
      isTrue,
    );

    controller.dispose();
  });

  test('批量移除同步清理对决队列', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    controller.startDuel(shuffle: false);
    final key = board.items.first.ref.key;

    controller.removeItems([key]);

    expect(controller.board.itemByKey(key), isNull);
    expect(controller.board.duel.pending.contains(key), isFalse);
    expect(controller.board.duel.sorted.contains(key), isFalse);

    controller.undo();
    expect(controller.board.itemByKey(key), isNotNull);

    controller.dispose();
  });

  test('用收藏评分填充未评分条目', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);

    final changed = controller.fillRatesFromCollection();

    expect(changed, 3);
    expect(board.items[0].effectiveRate, 9);
    expect(board.items[1].effectiveRate, 7);
    expect(board.items[2].effectiveRate, 5);
    expect(board.items[3].effectiveRate, 0);

    controller.dispose();
  });

  test('按评分自动预分档：高分进前面的档位，未评分留在未分级', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    final high = board.items[0].ref.key;
    final mid = board.items[1].ref.key;
    final low = board.items[2].ref.key;
    final none = board.items[3].ref.key;

    final changed = controller.autoAssignTiersByScore();

    expect(changed, 3);
    expect(controller.board.itemByKey(high)?.tierId, controller.board.tiers[0].id);
    expect(controller.board.itemByKey(mid)?.tierId, controller.board.tiers[1].id);
    expect(controller.board.itemByKey(low)?.tierId, controller.board.tiers[3].id);
    expect(controller.board.itemByKey(none)?.tierId, isNull);

    controller.dispose();
  });

  test('按评分排序把未评分放最后', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    // 先把高分挪到末尾，制造一个需要重排的初始顺序。
    controller.reorderRank(0, 4);

    final changed = controller.autoRankByScore();

    expect(changed, 4);
    expect(
      controller.board.items.map((item) => item.ref.title),
      ['高分', '中分', '低分', '无评分'],
    );

    controller.dispose();
  });

  test('短评写入与撤销', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    final key = board.items.first.ref.key;

    controller.setNote(key, '  神作  ');
    expect(controller.board.itemByKey(key)?.note, '神作');

    controller.setNote(key, '   ');
    expect(controller.board.itemByKey(key)?.note, isNull);

    controller.undo();
    expect(controller.board.itemByKey(key)?.note, '神作');

    controller.dispose();
  });

  test('档位预设按原序号映射，已有分档不丢', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    final first = board.items[0].ref.key;
    final second = board.items[1].ref.key;
    controller.moveItemsToTier([first], board.tiers[0].id);
    controller.moveItemsToTier([second], board.tiers[1].id);

    controller.applyTierPreset(Tier.memePreset());

    expect(controller.board.tiers.map((tier) => tier.name), [
      '夯',
      '顶级',
      '人上人',
      '一般',
      '拉',
    ]);
    expect(controller.board.itemByKey(first)?.tierId, controller.board.tiers[0].id);
    expect(
      controller.board.itemByKey(second)?.tierId,
      controller.board.tiers[1].id,
    );

    controller.dispose();
  });

  test('清空分档只改 tierId，不动条目和评分', () {
    final board = buildScoredBoard();
    final controller = BoardController(board: board, app: env.app);
    controller.moveItemsToTier(
      board.items.map((item) => item.ref.key),
      board.tiers.first.id,
    );
    controller.setRateMany(
      board.items.map((item) => item.ref.key),
      8,
    );

    final changed = controller.clearTierAssignments();

    expect(changed, 4);
    expect(controller.board.items.every((item) => item.tierId == null), isTrue);
    expect(
      controller.board.items.every((item) => item.effectiveRate == 8),
      isTrue,
    );

    controller.dispose();
  });
}
