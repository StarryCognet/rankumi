import 'dart:async';

import 'package:flutter/widgets.dart';

/// 拖拽卡片时让列表跟随指针自动滚动。
///
/// Flutter 的 [Draggable] 不会滚动外层列表；分级/评分的长列表里，
/// 不自动滚动就意味着卡片只能在同一屏内移动。这里用拖拽回调里的
/// 全局坐标，靠近上下边缘时按距离加速滚动。
class DragAutoScroller {
  DragAutoScroller({
    required this.controller,
    required this.viewportKey,
    this.edge = 96,
    this.maxStep = 18,
  });

  final ScrollController controller;
  final GlobalKey viewportKey;

  /// 距离上下边缘多少像素开始滚动。
  final double edge;

  /// 每帧最大滚动距离。
  final double maxStep;

  Timer? _timer;
  Offset? _pointer;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void update(Offset globalPosition) => _pointer = globalPosition;

  void stop() {
    _timer?.cancel();
    _timer = null;
    _pointer = null;
  }

  void dispose() => stop();

  void _tick() {
    final pointer = _pointer;
    final viewport = viewportKey.currentContext?.findRenderObject();
    if (pointer == null || viewport is! RenderBox || !viewport.hasSize) {
      return;
    }
    if (!controller.hasClients) return;

    final local = viewport.globalToLocal(pointer);
    final height = viewport.size.height;
    double delta = 0;
    if (local.dy < edge) {
      final strength = ((edge - local.dy) / edge).clamp(0.15, 1.0);
      delta = -maxStep * strength;
    } else if (local.dy > height - edge) {
      final strength = ((local.dy - (height - edge)) / edge).clamp(0.15, 1.0);
      delta = maxStep * strength;
    }
    if (delta == 0) return;

    final position = controller.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) controller.jumpTo(target);
  }
}
