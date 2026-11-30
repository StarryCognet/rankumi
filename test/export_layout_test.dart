import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/ui/export/board_layout.dart';

import 'helpers/test_env.dart';

void main() {
  test('四种模式都把每部番排进卡片', () {
    for (final mode in BoardMode.values) {
      final board = buildTestBoard(count: 7);
      board.mode = mode;
      if (mode == BoardMode.tier) {
        for (var i = 0; i < board.items.length; i++) {
          board.items[i].tierId = board.tiers[i % board.tiers.length].id;
        }
      }
      final plan = BoardLayoutEngine.build(board, BoardStyle(columns: 3));
      final cards = plan.pages
          .expand((page) => page.sections)
          .expand((section) => section.cards)
          .toList();

      expect(cards.length, board.items.length, reason: mode.name);
      expect(cards.map((card) => card.key).toSet().length, board.items.length);

      for (final page in plan.pages) {
        for (final section in page.sections) {
          for (final card in section.cards) {
            expect(card.coverRect.left, greaterThanOrEqualTo(page.margin - 1));
            expect(card.coverRect.right, lessThanOrEqualTo(page.width));
            expect(card.coverRect.top, greaterThanOrEqualTo(0));
            expect(card.coverRect.bottom, lessThanOrEqualTo(page.height));
          }
        }
      }
    }
  });

  test('超过单页高度会自动分页，卡片不丢', () {
    final board = buildTestBoard(count: 40);
    final plan = BoardLayoutEngine.build(
      board,
      BoardStyle(columns: 4),
      maxPageHeight: 900,
    );

    expect(plan.pageCount, greaterThan(1));
    final cards = plan.pages
        .expand((page) => page.sections)
        .expand((section) => section.cards)
        .toList();
    expect(cards.length, board.items.length);
    expect(cards.map((card) => card.key).toSet().length, board.items.length);
  });
}
