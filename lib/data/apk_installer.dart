import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 通过 Android PackageInstaller 打开系统安装确认页。
/// 真正的静默安装需要 device-owner/root，这里只做普通应用安装。
class ApkInstaller {
  static const MethodChannel _channel = MethodChannel('rankumi/update_bridge');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> canInstall() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('canInstallApk') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> openInstallPermissionSettings() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  static Future<void> install(String path) async {
    if (!isSupported) {
      throw const ApkInstallException('只有 Android 支持应用内安装 APK');
    }
    try {
      await _channel.invokeMethod<void>('installApk', {'path': path});
    } on PlatformException catch (error) {
      throw ApkInstallException(error.message ?? error.code);
    }
  }
}

class ApkInstallException implements Exception {
  const ApkInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}
