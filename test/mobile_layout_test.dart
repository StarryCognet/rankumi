import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/data/models/anime_ref.dart';
import 'package:rankumi/data/models/board.dart';
import 'package:rankumi/data/sources/bangumi_api.dart';
import 'package:rankumi/state/board_controller.dart';
import 'package:rankumi/ui/modes/duel_view.dart';
import 'package:rankumi/ui/modes/rank_view.dart';
import 'package:rankumi/ui/modes/score_view.dart';
import 'package:rankumi/ui/modes/tier_view.dart';
import 'package:rankumi/ui/pages/all_items_page.dart';
import 'package:rankumi/ui/pages/editor_page.dart';
import 'package:rankumi/ui/pages/global_search_page.dart';
import 'package:rankumi/ui/pages/library_page.dart';
import 'package:rankumi/ui/pages/organize_page.dart';
import 'package:rankumi/ui/pages/settings/about_page.dart';
import 'package:rankumi/ui/pages/settings/account_settings_page.dart';
import 'package:rankumi/ui/pages/settings/appearance_settings_page.dart';
import 'package:rankumi/ui/pages/settings/network_settings_page.dart';
import 'package:rankumi/ui/pages/settings_page.dart';
import 'package:rankumi/ui/pages/stats_page.dart';
import 'package:rankumi/ui/pages/trash_page.dart';
import 'package:rankumi/ui/shell/app_shell.dart';
import 'package:rankumi/ui/theme.dart';

import 'helpers/test_env.dart';

class _EmptyBangumiApi extends BangumiApi {
  @override
  Future<List<AnimeRef>> getCalendar({int? weekday}) async => const [];

  @override
  Future<List<AnimeRef>> getCalendarTopRated() async => const [];
}

Widget _host(Widget home, {double textScaleFactor = 1, double width = 360}) {
  return PrismApp(
    theme: buildPrismTheme(Brightness.light),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [RankumiLocalizations.delegate],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScaleFactor)),
      child: ViewScope(size: Size(width, 800), isMobile: true, child: child!),
    ),
    home: home,
  );
}

void _usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('360 宽下首页与底部导航不溢出', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(const AppShell()),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('360 宽下「我的」页不溢出', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv();
    });
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(const SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('360 宽下编辑器不溢出', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv();
    });
    addTearDown(env.close);
    final board = buildTestBoard(count: 6)..mode = BoardMode.tier;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(EditorPage(board: board)),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('360 宽下模式切换、显示设置与批量整理可用', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv();
    });
    addTearDown(env.close);
    final board = buildTestBoard(count: 6)..mode = BoardMode.tier;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(EditorPage(board: board)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('显示设置'));
    await tester.pumpAndSettle();
    expect(find.text('封面大小'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    for (final mode in ['数字', '评分', '对决']) {
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '编辑器切换到$mode时溢出');
    }

    await tester.tap(find.text('整理'));
    await tester.pumpAndSettle();
    expect(find.text('批量整理'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360 宽下 1.35 倍系统字体缩放不溢出', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);
    final board = buildTestBoard(count: 6)..mode = BoardMode.tier;
    final controller = BoardController(board: board, app: env.app);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(const AppShell(), textScaleFactor: 1.35),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '首页在放大字体时溢出');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(EditorPage(board: board), textScaleFactor: 1.35),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '编辑器在放大字体时溢出');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(
          OrganizePage(controller: controller),
          textScaleFactor: 1.35,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '整理页在放大字体时溢出');
  });

  testWidgets('360 宽下各二级页与列表页不溢出', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv();
    });
    addTearDown(env.close);
    final controller = BoardController(
      board: buildTestBoard(count: 8),
      app: env.app,
    );
    addTearDown(controller.dispose);

    Future<void> check(Widget page) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: env.app, child: _host(page)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: '${page.runtimeType} 在 360 宽下溢出',
      );
    }

    await check(const AppearanceSettingsPage());
    await check(const AccountSettingsPage());
    await check(const NetworkSettingsPage());
    await check(const AboutPage());
    await check(const LibraryPage());
    await check(OrganizePage(controller: controller));
    await check(const AllItemsPage());
    await check(const StatsPage());
    await check(const GlobalSearchPage());
    await check(const TrashPage());
    await check(TierView(controller: controller));
    await check(RankView(controller: controller));
    await check(ScoreView(controller: controller));
    await check(DuelView(controller: controller));
  });

  testWidgets('700 与 920 宽度切换导航侧栏形态', (tester) async {
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);
    env.app.lastUpdateCheck = DateTime.now();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final width in [699.0, 700.0, 919.0, 920.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: env.app,
          child: _host(AppShell(), width: width),
        ),
      );
      await tester.pumpAndSettle();
      if (width < 700) {
        expect(find.byType(NavigationDock), findsOneWidget);
        expect(find.byType(NavigationSidebar), findsNothing);
      } else {
        expect(find.byType(NavigationDock), findsNothing);
        expect(find.byType(NavigationSidebar), findsOneWidget);
        expect(
          tester
              .widget<NavigationSidebar>(find.byType(NavigationSidebar))
              .expanded,
          width >= 920,
        );
      }
      expect(tester.takeException(), isNull);
    }
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('整理页零结果可以清除搜索与筛选', (tester) async {
    _usePhoneSize(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv(bangumi: _EmptyBangumiApi());
    });
    addTearDown(env.close);
    final controller = BoardController(
      board: buildTestBoard(count: 3),
      app: env.app,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: _host(OrganizePage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == '搜索标题、别名或原名',
    );
    await tester.enterText(search, '不存在的标题');
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    expect(find.text('没有符合当前条件的条目'), findsOneWidget);
    expect(find.text('清除搜索和筛选'), findsOneWidget);

    await tester.tap(find.text('清除搜索和筛选'));
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    expect(find.text('没有符合当前条件的条目'), findsNothing);
    expect(find.text('测试番 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
