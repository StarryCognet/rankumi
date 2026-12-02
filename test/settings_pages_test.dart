import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:rankumi/ui/pages/settings_page.dart';
import 'package:rankumi/ui/theme.dart';

import 'helpers/test_env.dart';

void main() {
  testWidgets('设置主页面显示分组，并能进入外观二级页', (tester) async {
    // sqflite FFI 在 testWidgets 的 fake-async 里初始化会卡住 pumpWidget，
    // 放到 runAsync 里用真实时钟建库。
    late TestEnv env;
    await tester.runAsync(() async {
      env = await createTestEnv();
    });
    addTearDown(env.close);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: env.app,
        child: PrismApp(
          theme: buildPrismTheme(Brightness.light),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [RankumiLocalizations.delegate],
          builder: (context, child) => ViewScope(
            size: const Size(1280, 800),
            isMobile: false,
            child: child!,
          ),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('我的内容'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('关于番谱'), findsOneWidget);
    expect(find.text('性能模式'), findsOneWidget);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('显示模式'), findsOneWidget);
    expect(find.text('主题配色'), findsOneWidget);
  });
}
