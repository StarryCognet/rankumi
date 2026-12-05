import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/state/app_state.dart';
import 'package:rankumi/state/board_controller.dart';
import 'package:rankumi/ui/export/export_page.dart';
import 'package:rankumi/ui/pages/bangumi/subject_detail_page.dart';
import 'package:rankumi/ui/pages/editor_page.dart';
import 'package:rankumi/ui/pages/library_page.dart';
import 'package:rankumi/ui/pages/organize_page.dart';
import 'package:rankumi/ui/pages/settings_page.dart';
import 'package:rankumi/ui/shell/app_shell.dart';
import 'package:rankumi/ui/theme.dart';

import '../test/helpers/test_env.dart';

const _captureFont = 'RankumiCapture';
const _sizes = [('360x800', Size(360, 800)), ('1280x900', Size(1280, 900))];
late Directory _outputDirectory;
String? _captureFontFamily;

Widget _host(Widget page, Size size, Key captureKey) {
  return PrismApp(
    theme: buildPrismTheme(Brightness.light)
        .copyWith(fontFamily: _captureFontFamily),
    darkTheme: buildPrismTheme(Brightness.dark)
        .copyWith(fontFamily: _captureFontFamily),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [RankumiLocalizations.delegate],
    builder: (context, child) =>
        ViewScope(size: size, isMobile: size.width < 700, child: child!),
    home: RepaintBoundary(key: captureKey, child: page),
  );
}

void _capturePage(
  String name,
  Widget Function(AppState, Board, BoardController) build,
) {
  for (final (label, size) in _sizes) {
    testWidgets('capture $name $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = MockClient((request) async {
        if (request.url.path == '/v0/subjects/101') {
          return http.Response(
            jsonEncode({
              'id': 101,
              'name': 'Sousou no Frieren',
              'name_cn': '葬送的芙莉莲',
              'summary':
                  '魔法使芙莉莲与同伴们打倒魔王后，漫长的旅程才刚刚开始。'
                  '在时间尺度远超人类的精灵眼中，人与人的相遇意味着什么？',
              'platform': 'TV',
              'date': '2023-09-29',
              'eps': 28,
              'rating': {
                'score': 9.2,
                'rank': 12,
                'total': 52840,
                'count': {
                  '10': 31000,
                  '9': 15000,
                  '8': 5000,
                  '7': 1200,
                  '6': 400,
                  '5': 150,
                  '4': 60,
                  '3': 20,
                  '2': 8,
                  '1': 2,
                },
              },
              'tags': [
                {'name': '奇幻', 'count': 1240},
                {'name': '旅行', 'count': 960},
                {'name': '治愈', 'count': 820},
              ],
              'infobox': [
                {'key': '原作', 'value': '山田钟人 / 阿部司'},
                {'key': '导演', 'value': '斋藤圭一郎'},
                {'key': '动画制作', 'value': 'MADHOUSE'},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/v0/episodes') {
          return http.Response(
            jsonEncode({
              'total': 2,
              'data': [
                {
                  'id': 1,
                  'type': 0,
                  'sort': 1,
                  'name': '冒険の終わり',
                  'name_cn': '冒险的结束',
                  'airdate': '2023-09-29',
                  'duration': '24 分',
                },
                {
                  'id': 2,
                  'type': 0,
                  'sort': 2,
                  'name': '別に魔法じゃなくたって…',
                  'name_cn': '不一定非得是魔法…',
                  'airdate': '2023-10-06',
                  'duration': '24 分',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path.endsWith('/comments')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'user': {'username': 'sai', 'nickname': 'sai'},
                  'rate': 10,
                  'comment': '温柔又辽阔，像一段迟来的告别。',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('[]', 200);
      });
      addTearDown(client.close);
      late final TestEnv env;
      await tester.runAsync(() async {
        env = await createTestEnv(
          bangumi: BangumiApi(http: JsonHttp(client: client)),
        );
      });
      // ignore: avoid_print
      print('capture $name $label: state ready');
      addTearDown(env.close);

      final app = env.app;
      final board = buildTestBoard(
        count: 8,
        rates: const [10, 9, 8, 8, 7, 6, 5, 4],
      )..title = '2026 春季动画';
      app.boards = [board];
      final controller = BoardController(board: board.copy(), app: app);
      addTearDown(controller.dispose);
      final key = ValueKey(name);
      final output = _outputDirectory;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _host(build(app, board, controller), size, key),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      if (name == 'export') {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 4)),
        );
        await tester.pump();
      }
      // ignore: avoid_print
      print('capture $name $label: frame ready');
      expect(tester.takeException(), isNull, reason: '$name $label overflow');

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final destination = File(
        '${output.path}${Platform.pathSeparator}$name-$label.png',
      );
      final alreadyExists = await tester.runAsync(destination.exists);
      if (alreadyExists != false) {
        fail(
          'Refusing to overwrite an existing screenshot: ${destination.path}',
        );
      }
      await tester.runAsync(
        () => destination.writeAsBytes(bytes!.buffer.asUint8List()),
      );
      // ignore: avoid_print
      print('capture $name $label: file written');
      image.dispose();
      // ignore: avoid_print
      print('capture $name $label: complete');
    });
  }
}

void main() {
  setUpAll(() async {
    final configuredOutput = Platform.environment['RANKUMI_CAPTURE_OUTPUT_DIR']
        ?.trim();
    if (configuredOutput == null || configuredOutput.isEmpty) {
      _outputDirectory = await Directory.systemTemp.createTemp(
        'rankumi-design-capture-',
      );
    } else {
      _outputDirectory = Directory(configuredOutput);
      await _outputDirectory.create(recursive: true);
    }

    final configuredFont = Platform.environment['RANKUMI_CAPTURE_FONT_PATH']
        ?.trim();
    if (configuredFont != null &&
        configuredFont.isNotEmpty &&
        !File(configuredFont).existsSync()) {
      throw FileSystemException(
        'Configured capture font does not exist',
        configuredFont,
      );
    }
    final defaultWindowsFont = r'C:\Windows\Fonts\simhei.ttf';
    final fontPath = configuredFont != null && configuredFont.isNotEmpty
        ? configuredFont
        : Platform.isWindows && File(defaultWindowsFont).existsSync()
        ? defaultWindowsFont
        : null;
    if (fontPath != null) {
      final font = await File(fontPath).readAsBytes();
      final loader = FontLoader(_captureFont)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(font)));
      await loader.load();
      _captureFontFamily = _captureFont;
    }

    // ignore: avoid_print
    print('Design captures will be written to ${_outputDirectory.path}');
  });

  _capturePage('home', (_, _, _) => const AppShell());
  _capturePage('editor', (_, board, _) => EditorPage(board: board.copy()));
  _capturePage('selection', (_, _, _) => const LibraryPage());
  _capturePage(
    'detail',
    (_, _, _) =>
        const SubjectDetailPage(subjectId: 101, initialTitle: '葬送的芙莉莲'),
  );
  _capturePage(
    'organize',
    (_, _, controller) => OrganizePage(controller: controller),
  );
  _capturePage(
    'export',
    (_, _, controller) => ExportPage(controller: controller),
  );
  _capturePage('settings', (_, _, _) => const SettingsPage());
}
