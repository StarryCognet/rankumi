import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/legacy.dart';

import 'app.dart';
import 'core/constants.dart';
import 'core/platform.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (isDesktop) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1280, 860),
      minimumSize: Size(980, 640),
      center: true,
      title: kAppFullName,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  final app = await AppState.bootstrap();
  runApp(ChangeNotifierProvider.value(value: app, child: const RankumiApp()));
}
