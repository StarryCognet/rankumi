import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/state/board_controller.dart';

import 'helpers/test_env.dart';

void main() {
  test('只打开不修改时 flush 不写库，也不刷新更新时间', () async {
    final env = await createTestEnv();
    final board = buildTestBoard(count: 3);
    await env.app.saveBoard(board);
    final before = board.updatedAt;
    await Future<void>.delayed(const Duration(milliseconds: 5));

    final controller = BoardController(board: board, app: env.app);
    var notified = 0;
    env.app.addListener(() => notified++);
    await controller.flush();

    expect(board.updatedAt, before);
    expect(controller.saveStatus, BoardSaveStatus.idle);
    expect(controller.hasUnsavedChanges, isFalse);
    // 仍然要通知首页刷新，否则自动保存（notify:false）后列表是旧的。
    expect(notified, greaterThan(0));

    controller.dispose();
    await env.close();
  });

  test('桌面关窗 flush 会立即写入 debounce 中的修改', () async {
    final env = await createTestEnv();
    final board = buildTestBoard(count: 2);
    await env.app.saveBoard(board);
    final controller = BoardController(board: board, app: env.app);
    env.app.registerWindowCloseFlusher(controller.flush);

    controller.updateTitle('关窗前保存');
    final saved = await env.app.flushBeforeWindowClose();

    expect(saved, isTrue);
    expect((await env.app.boardsRepo.load(board.id))?.title, '关窗前保存');
    expect(controller.hasUnsavedChanges, isFalse);

    env.app.unregisterWindowCloseFlusher(controller.flush);
    controller.dispose();
    await env.close();
  });

  test('修改后 flush 会保存并清掉脏标记', () async {
    final env = await createTestEnv();
    final board = buildTestBoard(count: 3);
    final controller = BoardController(board: board, app: env.app);

    controller.updateTitle('新标题');
    expect(controller.hasUnsavedChanges, isTrue);

    await controller.flush();
    expect(controller.hasUnsavedChanges, isFalse);
    expect(controller.saveStatus, BoardSaveStatus.saved);
    expect(env.app.boards.single.title, '新标题');
    final stored = await env.app.boardsRepo.load(board.id);
    expect(stored?.title, '新标题');

    controller.dispose();
    await env.close();
  });
}
