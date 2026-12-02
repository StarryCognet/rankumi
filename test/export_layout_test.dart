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

  test('标题、短评、比例和来源评分开关会反映到卡片版式', () {
    final board = buildTestBoard(count: 1);
    board.items.first.note = '一句短评';
    final plan = BoardLayoutEngine.build(
      board,
      BoardStyle(
        columns: 3,
        showTitle: false,
        showNote: true,
        showSource: false,
        coverRatio: 1.5,
        gapScale: 1.5,
      ),
    );
    final card = plan.pages.first.sections.first.cards.first;

    expect(card.titleRect.height, 0);
    expect(card.noteRect, isNotNull);
    expect(card.noteRect!.height, greaterThan(0));
    expect(card.scoreRect, isNull);
    expect(
      card.coverRect.height / card.coverRect.width,
      closeTo(1.5, 0.001),
    );
  });

  test('新样式字段能 JSON 往返，旧数据跟随 showScore', () {
    final style = BoardStyle.fromJson({
      'columns': 5,
      'showTitle': false,
      'showNote': true,
      'showSource': false,
      'gapScale': 1.4,
      'radius': 18.0,
      'coverRatio': 1.5,
    });
    final copy = BoardStyle.fromJson(style.toJson());

    expect(copy.columns, 5);
    expect(copy.showTitle, isFalse);
    expect(copy.showNote, isTrue);
    expect(copy.showSource, isFalse);
    expect(copy.gapScale, closeTo(1.4, 0.001));
    expect(copy.radius, closeTo(18, 0.001));
    expect(copy.coverRatio, closeTo(1.5, 0.001));

    final legacy = BoardStyle.fromJson({'showScore': false});
    expect(legacy.showSource, isFalse);
    expect(legacy.showTitle, isTrue);
  });
}
