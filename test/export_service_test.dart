import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';
import 'package:rankumi/ui/export/board_layout.dart';
import 'package:rankumi/ui/export/export_service.dart';

Board _buildBoard({int count = 5}) => Board(
  title: '测试谱',
  tiers: Tier.defaults(),
  items: [
    for (var index = 0; index < count; index++)
      BoardItem(
        ref: AnimeRef(title: '测试番 $index', source: 'manual'),
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('逐页渲染依次回调，页数完整且不汇总 PNG', () async {
    final board = _buildBoard(count: 12)..style.columns = 2;
    final expectedPages = BoardLayoutEngine.build(
      board,
      board.style,
      maxPageHeight: 900,
    ).pageCount;
    final indices = <int>[];
    var activeCallbacks = 0;
    var maxConcurrentCallbacks = 0;

    final result = await ExportService.renderPages(
      board,
      pageHeightLimit: 900,
      onPage: (png, index, pageCount) async {
        activeCallbacks++;
        if (activeCallbacks > maxConcurrentCallbacks) {
          maxConcurrentCallbacks = activeCallbacks;
        }
        indices.add(index);
        expect(pageCount, expectedPages);
        expect(png.take(4).toList(), [137, 80, 78, 71]);
        await Future<void>.delayed(Duration.zero);
        activeCallbacks--;
      },
    );

    expect(expectedPages, greaterThan(1));
    expect(indices, List<int>.generate(expectedPages, (index) => index));
    expect(result.pageCount, expectedPages);
    expect(result.missingCovers, 0);
    expect(maxConcurrentCallbacks, 1);
  });

  test('逐页保存文件并保留多模式命名规则', () async {
    final directory = await Directory.systemTemp.createTemp(
      'rankumi-export-test-',
    );
    try {
      final boards = [
        for (final mode in BoardMode.values) _buildBoard(count: 1)..mode = mode,
      ];

      final result = await ExportService.saveBoardsToDirectory(
        boards,
        directoryPath: directory.path,
      );
      final expectedNames = [
        for (final board in boards) '${board.title}-${board.mode.label}.png',
      ];
      final files = directory
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .toList();

      expect(result.pageCount, boards.length);
      expect(result.path, directory.path);
      expect(files, unorderedEquals(expectedNames));
      for (final file in directory.listSync().whereType<File>()) {
        expect((await file.readAsBytes()).take(4).toList(), [137, 80, 78, 71]);
      }
      for (final board in boards) {
        expect(
          ExportService.pageName(board, 0, 1),
          '${board.title}-${board.mode.label}',
        );
        expect(
          ExportService.pageName(board, 0, 2),
          '${board.title}-${board.mode.label}-1',
        );
        expect(
          ExportService.pageName(board, 1, 2),
          '${board.title}-${board.mode.label}-2',
        );
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
