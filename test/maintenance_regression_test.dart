import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/sources/title_match.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

void main() {
  test('不同 ID 的同名作品不应直接去重', () {
    final a = AnimeRef(bangumiId: 100, title: '同名作品');
    final b = AnimeRef(bangumiId: 200, title: '同名作品');
    expect(a.dedupeKeys.toSet().intersection(b.dedupeKeys.toSet()), isEmpty);
  });

  test('季数、剧场版与年份不能被自动丢弃', () {
    expect(TitleMatcher.isLikelySame('作品 第一季', '作品 第二季'), isFalse);
    expect(TitleMatcher.isLikelySame('作品', '作品 剧场版'), isFalse);
    expect(TitleMatcher.isLikelySame('作品 (2006)', '作品 (2014)'), isFalse);
  });

  test('对决时新增作品应使旧排序状态失效', () async {
    final env = await createTestEnv();
    try {
      final board = buildTestBoard(count: 4);
      final controller = BoardController(board: board, app: env.app);
      controller.startDuel(shuffle: false);
      expect(controller.board.duel.active, isTrue);
      final added = controller.addRefs([
        AnimeRef(bangumiId: 9999, title: '新作品'),
      ]);
      expect(added, 1);
      expect(controller.board.duel.active, isFalse);
      controller.dispose();
    } finally {
      await env.close();
    }
  });
}
