import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

void main() {
  test('导入条目取消评分后不会被 Bangumi 收藏评分复活', () async {
    final env = await createTestEnv();
    final board = Board(
      title: 'probe',
      tiers: Tier.defaults(),
      items: [
        BoardItem(
          ref: AnimeRef(title: '已评过', source: 'bangumi', collectionRate: 8),
          myRate: 8,
        ),
      ],
    );
    final controller = BoardController(board: board, app: env.app);
    final key = board.items.first.ref.key;

    controller.setRate(key, null);
    expect(controller.board.items.first.effectiveRate, 0);

    controller.moveItemToRate(key, 7, 0);
    expect(controller.board.items.first.effectiveRate, 7);

    controller.moveItemToRate(key, null, 0);
    expect(controller.board.items.first.effectiveRate, 0);

    // 存盘再读回来也不能回落到 8。
    final restored = Board.fromJson(controller.board.toJson())
        .items
        .first
        .effectiveRate;
    expect(restored, 0);

    controller.dispose();
    await env.close();
  });

  test('旧数据没有 myRate 时迁移为收藏评分', () {
    final json = <String, dynamic>{
      'ref': {'title': '旧条目', 'source': 'bangumi', 'collectionRate': 9},
    };
    final item = BoardItem.fromJson(json);
    expect(item.myRate, 9);
    expect(item.effectiveRate, 9);
  });
}
