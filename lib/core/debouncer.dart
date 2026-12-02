import 'dart:async';
import 'package:flutter/foundation.dart';

/// 输入框过滤去抖：每键重建几百个卡片是低端机最常见的掉帧来源。
class Debouncer {
  Debouncer([this.delay = const Duration(milliseconds: 240)]);

  final Duration delay;
  Timer? _timer;

  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
