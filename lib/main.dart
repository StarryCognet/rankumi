import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/legacy.dart';

import 'app.dart';
import 'core/constants.dart';
import 'core/platform.dart';
import 'core/system_proxy.dart';
import 'data/local_photo_store.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SystemProxy.initialize();
    // 本地照片目录必须在首帧前定位好：卡片渲染时同步取文件路径。
    await LocalPhotoStore.initialize();

    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await windowManager.ensureInitialized();
      const options = WindowOptions(
        size: Size(1280, 860),
        minimumSize: Size(600, 640),
        center: true,
        title: kAppFullName,
        backgroundColor: Color(0x00000000),
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.normal,
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
    }

    final app = await AppState.bootstrap();
    if (isDesktop) {
      await windowManager.setPreventClose(true);
      windowManager.addListener(_DesktopWindowCloseListener(app));
    }
    runApp(ChangeNotifierProvider.value(value: app, child: const RankumiApp()));
  } catch (error, stack) {
    debugPrint('启动失败: $error\n$stack');
    runApp(_StartupErrorApp(error: error));
  }
}

/// 启动失败时也别留白屏：直接把错误显示出来。
class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFFF6F4EF),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Rankumi 启动失败\n\n$error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: Color(0xFF1B1C1F),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopWindowCloseListener extends WindowListener {
  _DesktopWindowCloseListener(this.app);

  final AppState app;
  bool _closing = false;

  @override
  void onWindowClose() {
    if (_closing) return;
    _closing = true;
    unawaited(_flushThenClose());
  }

  Future<void> _flushThenClose() async {
    try {
      if (!await app.flushBeforeWindowClose()) {
        _closing = false;
        return;
      }
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (error) {
      debugPrint('关窗前保存失败，窗口保持打开: $error');
      _closing = false;
    }
  }
}
