import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/data/local_photo_store.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/models/tier.dart';

import 'helpers/test_env.dart';

/// 1×1 透明 PNG，用来验证真实解码与导入流程。
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
  'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.close();
  });

  test('上传本地照片会复制文件并生成自定义条目', () async {
    final ref = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '我的假期照片.png',
    );

    expect(ref.title, '我的假期照片');
    expect(ref.source, 'local');
    expect(ref.hasLocalCover, isTrue);
    expect(ref.localCover, isNot(contains(r'\')));
    expect(ref.localCover, isNot(contains('/')));

    final file = File(
      '${env.photoDirectory.path}${Platform.pathSeparator}${ref.localCover}',
    );
    expect(await file.exists(), isTrue);
    expect((await file.readAsBytes()).length, _pngBytes.length);
  });

  test('本地照片条目按自身 key 去重，同名照片不会被合并', () async {
    final first = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '同名.png',
    );
    final second = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '同名.png',
    );

    expect(first.key, isNot(second.key));
    expect(first.dedupeKeys.first, isNot(second.dedupeKeys.first));
  });

  test('非图片内容和超限文件会被拒绝', () async {
    expect(
      () => env.localPhotos.saveBytes(
        Uint8List.fromList(utf8.encode('not an image')),
        fileName: 'fake.png',
      ),
      throwsA(isA<LocalPhotoException>()),
    );

    final tooLarge = Uint8List(LocalPhotoStore.maxBytes + 1);
    expect(
      () => env.localPhotos.saveBytes(tooLarge, fileName: 'big.png'),
      throwsA(isA<LocalPhotoException>()),
    );
  });

  test('JSON 往返保留本地照片路径', () {
    final ref = AnimeRef(title: '本地图片', source: 'local', localCover: 'abc.png');
    final restored = AnimeRef.fromJson(jsonDecode(jsonEncode(ref.toJson())));

    expect(restored.localCover, 'abc.png');
    expect(restored.source, 'local');
    expect(restored.hasLocalCover, isTrue);
  });

  test('全量备份带上照片，恢复后照片文件可用', () async {
    final ref = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '备份照片.png',
    );
    final board = Board(
      title: '照片谱',
      tiers: Tier.defaults(),
      items: [BoardItem(ref: ref)],
    );
    await env.app.boardsRepo.save(board);
    env.app.boards = [board];

    final backup = await env.app.exportBackup();
    final decoded = jsonDecode(backup) as Map<String, dynamic>;
    final images = decoded['localImages'] as Map<String, dynamic>;
    expect(images.keys, contains(ref.localCover));

    // 模拟换机：清掉本地照片和谱，再从备份恢复。
    await env.localPhotos.delete(ref.localCover!);
    await env.app.boardsRepo.delete(board.id);
    env.app.boards = [];

    await env.app.importBackup(backup);

    final importedRef = env.app.boards.first.items.first.ref;
    expect(importedRef.localCover, ref.localCover);
    final restored = await env.localPhotos.read(importedRef.localCover!);
    expect(restored, isNotNull);
    expect(restored!.length, _pngBytes.length);
  });

  test('清理只删除没有被任何谱引用的照片', () async {
    final used = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '在用.png',
    );
    final unused = await env.localPhotos.importAsRef(
      bytes: _pngBytes,
      originalName: '闲置.png',
    );
    final board = Board(
      title: '照片谱',
      tiers: Tier.defaults(),
      items: [BoardItem(ref: used)],
    );
    env.app.boards = [board];

    final removed = await env.app.pruneUnusedLocalPhotos();

    expect(removed, 1);
    expect(await env.localPhotos.read(used.localCover!), isNotNull);
    expect(await env.localPhotos.read(unused.localCover!), isNull);
  });
}
