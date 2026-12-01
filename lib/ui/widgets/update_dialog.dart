import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/platform.dart';
import '../../data/apk_installer.dart';
import '../../data/update_service.dart';
import '../../state/app_state.dart';

Future<void> showUpdateDialog(
  BuildContext context, {
  required AppState state,
  required UpdateInfo info,
}) {
  return showFloatingDialog<void>(
    context: context,
    dismissible: false,
    child: _UpdateDialog(state: state, info: info),
  );
}

enum _Phase { idle, downloading, permission, installing, done, failed }

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.state, required this.info});

  final AppState state;
  final UpdateInfo info;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  _Phase _phase = _Phase.idle;
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  String? _error;
  File? _file;

  UpdateInfo get _info => widget.info;

  bool get _busy => _phase == _Phase.downloading || _phase == _Phase.installing;

  bool get _androidApk => isAndroid && _info.hasApk;

  bool get _windowsZip => isWindows && _info.hasWindowsZip;

  int get _sizeBytes {
    if (_androidApk) return _info.apkSize;
    if (_windowsZip) return _info.windowsZipSize;
    return 0;
  }

  String get _primaryLabel {
    if (_phase == _Phase.done) return '关闭';
    if (_phase == _Phase.permission) return '我已授权，继续';
    if (_busy) return '请稍候…';
    if (_androidApk) return '下载并安装';
    if (_windowsZip) return '下载更新包';
    return '打开 Releases';
  }

  Future<void> _later() async {
    await widget.state.dismissUpdate(_info.latest);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _primary() async {
    if (_phase == _Phase.done) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (_busy) return;
    if (_androidApk) {
      await _installApk();
      return;
    }
    if (_windowsZip) {
      await _downloadWindowsZip();
      return;
    }
    final url = _info.releaseUrl;
    if (url.isEmpty) {
      setState(() => _error = '这个 Release 没有可下载的文件。');
      return;
    }
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _installApk() async {
    if (!await ApkInstaller.canInstall()) {
      setState(() => _phase = _Phase.permission);
      return;
    }
    if (_file != null) {
      await _launchApkInstaller();
      return;
    }
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _received = 0;
      _total = _info.apkSize;
      _error = null;
    });
    try {
      final file = await widget.state.updateService.downloadApk(
        _info,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
            _progress = total > 0 ? received / total : 0;
          });
        },
      );
      if (!mounted) return;
      _file = file;
      await _launchApkInstaller();
    } catch (error) {
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _launchApkInstaller() async {
    final file = _file;
    if (file == null) return;
    setState(() {
      _phase = _Phase.installing;
      _error = null;
    });
    try {
      await ApkInstaller.install(file.path);
      if (mounted) setState(() => _phase = _Phase.done);
      await widget.state.dismissUpdate(_info.latest);
    } catch (error) {
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _downloadWindowsZip() async {
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _received = 0;
      _total = _info.windowsZipSize;
      _error = null;
    });
    try {
      final file = await widget.state.updateService.downloadWindowsZip(
        _info,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
            _progress = total > 0 ? received / total : 0;
          });
        },
      );
      if (!mounted) return;
      _file = file;
      await UpdateService.revealInExplorer(file);
      await widget.state.dismissUpdate(_info.latest);
      if (mounted) setState(() => _phase = _Phase.done);
    } catch (error) {
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _openPermission() async {
    await ApkInstaller.openInstallPermissionSettings();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notes = _info.notes.isEmpty ? '这个版本没有附带更新说明。' : _info.notes;
    final size = _sizeBytes > 0
        ? '${(_sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : null;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: '发现新版本 ${_info.latest}',
        actions: [
          TextButton(onPressed: _busy ? null : _later, child: const Text('稍后')),
          if (_phase == _Phase.permission)
            TextButton(
              onPressed: _busy ? null : _openPermission,
              child: const Text('去授权'),
            ),
          TextButton(
            onPressed: _busy ? null : _primary,
            child: Text(_primaryLabel),
          ),
        ],
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.55,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '当前 ${_info.current}',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const Spacer(),
                    if (size != null)
                      Text(
                        size,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    notes,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(height: 1.6, color: scheme.onSurfaceVariant),
                  ),
                ),
                if (isWindows && _windowsZip) ...[
                  const SizedBox(height: 10),
                  Text(
                    '下载的是便携版 zip：解压后替换旧目录即可。',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (_phase == _Phase.downloading) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: _total > 0 ? _progress : null,
                    minHeight: 6,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _total > 0
                        ? '${(_received / (1024 * 1024)).toStringAsFixed(1)}'
                              ' / ${(_total / (1024 * 1024)).toStringAsFixed(1)} MB'
                        : '正在下载…',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (_phase == _Phase.permission) ...[
                  const SizedBox(height: 12),
                  Text(
                    '需要允许 Rankumi 安装未知来源应用。授权后回来点「我已授权，继续」。',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.primary, height: 1.5),
                  ),
                ],
                if (_phase == _Phase.done) ...[
                  const SizedBox(height: 12),
                  Text(
                    _androidApk ? '已打开系统安装界面，按提示完成安装。' : '更新包已下载，已在资源管理器中定位。',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.primary, height: 1.5),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.error, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
