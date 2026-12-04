import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/sources/bilibili_web_session.dart';
import '../glyphs.dart';
import '../../state/app_state.dart';

/// 弹出 B 站扫码登录；成功返回 true。
Future<bool> showBiliLoginDialog(
  BuildContext context, {
  required AppState app,
}) async {
  final code = await app.biliSession.generateQr();
  if (!context.mounted) return false;
  final result = await showFloatingDialog<bool>(
    context: context,
    child: _BiliLoginDialog(app: app, initial: code),
  );
  return result ?? false;
}

class _BiliLoginDialog extends StatefulWidget {
  const _BiliLoginDialog({required this.app, required this.initial});

  final AppState app;
  final BilibiliQrCode initial;

  @override
  State<_BiliLoginDialog> createState() => _BiliLoginDialogState();
}

class _BiliLoginDialogState extends State<_BiliLoginDialog> {
  late BilibiliQrCode _code = widget.initial;
  Timer? _timer;
  BilibiliQrStatus _status = BilibiliQrStatus.waiting;
  String? _error;
  bool _finishing = false;
  bool _polling = false;
  int _qrGeneration = 0;

  @override
  void initState() {
    super.initState();
    _startPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  Future<void> _poll() async {
    if (_finishing || _polling || !mounted) return;
    _polling = true;
    final generation = _qrGeneration;
    try {
      final status = await widget.app.biliSession.pollQr(_code.key);
      if (!mounted || generation != _qrGeneration) return;
      if (status == _status) return;
      setState(() => _status = status);
      if (status == BilibiliQrStatus.confirmed) {
        _finishing = true;
        _timer?.cancel();
        await widget.app.completeBiliLogin();
        if (mounted) Navigator.of(context).pop(true);
      } else if (status == BilibiliQrStatus.expired) {
        _timer?.cancel();
      }
    } catch (error) {
      if (!mounted || generation != _qrGeneration) return;
      _timer?.cancel();
      setState(() {
        _error = '$error';
        _finishing = false;
        // 已扫码但换取登录态失败：二维码已不能再用，允许刷新重试。
        if (_status == BilibiliQrStatus.confirmed) {
          _status = BilibiliQrStatus.expired;
        }
      });
    } finally {
      _polling = false;
    }
  }

  Future<void> _refresh() async {
    _timer?.cancel();
    _qrGeneration++;
    setState(() {
      _status = BilibiliQrStatus.waiting;
      _error = null;
    });
    final generation = _qrGeneration;
    try {
      final code = await widget.app.biliSession.generateQr();
      if (!mounted || generation != _qrGeneration) return;
      setState(() => _code = code);
      _startPolling();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  String get _statusText => switch (_status) {
    BilibiliQrStatus.waiting => '用哔哩哔哩 App 扫码',
    BilibiliQrStatus.scanned => '已扫码，请在手机上确认',
    BilibiliQrStatus.confirmed => '登录成功',
    BilibiliQrStatus.expired => '二维码已过期',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return AlertDialog(
      title: '扫码登录 B 站',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        if (_status == BilibiliQrStatus.expired || _error != null)
          TextButton(
            onPressed: _refresh,
            child: Text(_error == null ? '刷新二维码' : '重试'),
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(
              data: _code.url,
              version: QrVersions.auto,
              size: 210,
              backgroundColor: const Color(0xFFFFFFFF),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GlyphIcon(
                switch (_status) {
                  BilibiliQrStatus.waiting => AppGlyphs.qr,
                  BilibiliQrStatus.scanned => Glyphs.check,
                  BilibiliQrStatus.confirmed => Glyphs.check,
                  BilibiliQrStatus.expired => AppGlyphs.refresh,
                },
                size: 16,
                color: _status == BilibiliQrStatus.expired
                    ? scheme.error
                    : scheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                _statusText,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            '登录只用于读取你自己的追番列表，不保存账号密码。',
            textAlign: TextAlign.center,
            style: AppTextStyle.caption2
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
