import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/core/http_json.dart';
import 'package:rankumi/data/repositories/settings_repository.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/state/app_state.dart';
import 'package:rankumi/ui/shell/app_shell.dart';
import 'package:rankumi/ui/theme.dart';

import 'helpers/test_env.dart';

Future<void> _waitForState(
  WidgetTester tester,
  Future<bool> Function() condition,
) async {
  final ready = await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (await condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return false;
  });
  expect(ready, isTrue, reason: '异步状态应在超时前完成');
  await tester.pump();
}

void main() {
  testWidgets('新建到导出预览的主要流程可完成', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var searchCalls = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/v0/search/subjects') {
        searchCalls++;
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 101,
                'type': 2,
                'name': 'Sousou no Frieren',
                'name_cn': '葬送的芙莉莲',
                'score': 9.2,
                'eps': 28,
                'date': '2023-09-29',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path == '/v0/subjects/101') {
        return http.Response(
          jsonEncode({
            'id': 101,
            'name': 'Sousou no Frieren',
            'name_cn': '葬送的芙莉莲',
            'summary': '魔法使芙莉莲与同伴们的漫长旅程。',
            'platform': 'TV',
            'date': '2023-09-29',
            'eps': 28,
            'rating': {'score': 9.2, 'rank': 12, 'total': 52840},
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
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: env.app,
        child: PrismApp(
          theme: buildPrismTheme(Brightness.light),
          darkTheme: buildPrismTheme(Brightness.dark),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [RankumiLocalizations.delegate],
          builder: (context, child) => ViewScope(
            size: const Size(360, 800),
            isMobile: true,
            child: child!,
          ),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();
    expect(find.text('新建一张谱'), findsOneWidget);
    await tester.tap(find.text('创建'));
    await _waitForState(tester, () async => env.app.boards.length == 1);
    await tester.pumpAndSettle();
    expect(env.app.boards, hasLength(1));
    expect(find.text('这张谱还是空的'), findsOneWidget);

    await tester.tap(find.text('添加番剧'));
    await tester.pumpAndSettle();
    // 「添加」现在先让用户选来源：番剧来源或本地照片。
    expect(find.text('上传本地照片'), findsOneWidget);
    await tester.tap(find.text('从番剧来源添加'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText?.startsWith('输入番名') == true,
    );
    await tester.enterText(searchField, '芙莉莲');
    await tester.pump();
    final searchButton = find.widgetWithText(FilledButton, '搜索');
    expect(tester.widget<FilledButton>(searchButton).onPressed, isNotNull);
    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    expect(searchCalls, 1);
    expect(find.text('葬送的芙莉莲'), findsOneWidget);
    await tester.tap(find.text('葬送的芙莉莲'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加入谱'));
    await tester.pumpAndSettle();
    expect(find.text('葬送的芙莉莲'), findsOneWidget);

    for (final mode in ['数字', '评分', '对决', '分级']) {
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '编辑器切换到$mode');
    }

    await tester.tap(find.text('整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('葬送的芙莉莲'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('批量操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移到档位'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('S'));
    await tester.pumpAndSettle();
    expect(env.app.boards.single.items.single.tierId, isNotNull);

    await tester.tap(find.byTooltip('条目详情'));
    await tester.pumpAndSettle();
    final bangumiDetail = find.text('查看 Bangumi 详情');
    await tester.dragUntilVisible(
      bangumiDetail,
      find.byType(Scrollable).last,
      const Offset(0, -320),
    );
    await tester.tap(bangumiDetail);
    await tester.pumpAndSettle();
    expect(find.text('葬送的芙莉莲'), findsWidgets);
    expect(find.text('简介'), findsOneWidget);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(find.text('显示模式'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(env.app.themeMode, 'dark');
    await _waitForState(
      tester,
      () async =>
          await env.app.settings.get(SettingsRepository.themeMode) == 'dark',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(IconButton).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('番谱'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('最近编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('导出'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('导出'), findsWidgets);
    expect(find.text('预览'), findsOneWidget);
    expect(find.text('导出范围'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
