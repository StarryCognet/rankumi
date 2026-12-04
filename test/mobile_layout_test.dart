import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/data/models/board.dart';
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
import 'package:rankumi/ui/theme.dart';

import 'helpers/test_env.dart';

Widget _host(Widget home) {
  return PrismApp(
    theme: buildPrismTheme(Brightness.light),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [RankumiLocalizations.delegate],
    builder: (context, child) => ViewScope(
      size: const Size(360, 800),
      isMobile: true,
      child: child!,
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
        ChangeNotifierProvider.value(
          value: env.app,
          child: _host(page),
        ),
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
}
