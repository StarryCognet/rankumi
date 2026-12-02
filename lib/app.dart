import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants.dart';
import 'state/app_state.dart';
import 'ui/breakpoints.dart';
import 'ui/shell/app_shell.dart';
import 'ui/theme.dart';

class RankumiApp extends StatelessWidget {
  const RankumiApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PrismApp(
      title: kAppFullName,
      debugShowCheckedModeBanner: false,
      theme: buildPrismTheme(
        Brightness.light,
        style: app.themeStyle,
        seed: app.themeSeed,
      ),
      darkTheme: buildPrismTheme(
        Brightness.dark,
        style: app.themeStyle,
        seed: app.themeSeed,
      ),
      themeMode: switch (app.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [RankumiLocalizations.delegate],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final size = media.size;
        return MediaQuery(
          data: media.copyWith(
            disableAnimations:
                media.disableAnimations || app.performanceMode,
          ),
          child: ViewScope(
            size: size,
            isMobile: isCompactWidth(size.width),
            child: child!,
          ),
        );
      },
      home: const AppShell(),
    );
  }
}
