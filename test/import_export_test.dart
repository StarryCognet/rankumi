import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/board.dart';

import 'helpers/test_env.dart';

void main() {
  test('导入同 id 的谱不会覆盖已有谱，而是另存为副本', () async {
    final env = await createTestEnv();
    final json = Board.demo().toJson();

    final first = await env.app.addBoardFromJson(json);
    final second = await env.app.addBoardFromJson(json);

    expect(second.id, isNot(first.id));
    expect(second.title, contains('（导入）'));
    expect(second.items.length, first.items.length);
    expect(env.app.boards.map((board) => board.id).toSet().length, 2);
    expect(env.app.boards.length, 2);

    await env.close();
  });
}
