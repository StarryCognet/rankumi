import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart';
import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../../state/board_controller.dart';
import '../theme.dart';
import 'export_service.dart';

/// 导出页：样式选项 + 实时预览 + PNG/JSON 导入导出。
class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.controller});

  final BoardController controller;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  Timer? _previewDebounce;
  Uint8List? _preview;
  int _pageCount = 0;
  int _generation = 0;
  bool _previewLoading = false;
  bool _exporting = false;
  String? _previewError;

  BoardStyle get _style => widget.controller.board.style;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _schedulePreview(immediate: true);
    });
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    _generation++;
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _updateStyle(void Function(BoardStyle style) mutate) {
    final style = widget.controller.board.style.copy();
    mutate(style);
    widget.controller.updateStyle(style, record: false);
    _schedulePreview();
  }

  void _schedulePreview({bool immediate = false}) {
    _previewDebounce?.cancel();
    _previewDebounce = Timer(
      Duration(milliseconds: immediate ? 0 : 380),
      () => _generatePreview(),
    );
  }

  Future<void> _generatePreview() async {
    final generation = ++_generation;
    setState(() {
      _previewLoading = true;
      _previewError = null;
    });
    try {
      final pngs = await ExportService.renderPngs(widget.controller.board);
      if (!mounted || generation != _generation) return;
      setState(() {
        _preview = pngs.isEmpty ? null : pngs.first;
        _pageCount = pngs.length;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _previewError = error is ExportException
            ? error.message
            : '预览生成失败：$error';
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _previewLoading = false);
      }
    }
  }

  Future<void> _savePng() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final pngs = await ExportService.renderPngs(widget.controller.board);
      final path = await ExportService.savePngs(
        pngs,
        widget.controller.board.title,
      );
      if (!mounted) return;
      if (isDesktop) {
        if (path == null) return;
        _toast('已保存到 $path');
      } else {
        _toast('已保存 ${pngs.length} 张图片到相册');
      }
    } catch (error) {
      _toast(error is ExportException ? error.message : '导出失败：$error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _sharePng() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final pngs = await ExportService.renderPngs(widget.controller.board);
      await ExportService.sharePngs(pngs, widget.controller.board.title);
    } catch (error) {
      _toast(error is ExportException ? error.message : '分享失败：$error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportJson() async {
    final app = context.read<AppState>();
    try {
      final json = app.encodeBoard(widget.controller.board);
      final path = await ExportService.saveJson(
        json,
        widget.controller.board.title,
      );
      if (!mounted) return;
      if (isDesktop) {
        if (path == null) return;
        _toast('已导出 JSON：$path');
      } else {
        _toast('已打开分享面板');
      }
    } catch (error) {
      _toast(error is ExportException ? error.message : '导出 JSON 失败：$error');
    }
  }

  Future<void> _importJson() async {
    try {
      final text = await ExportService.pickJsonText();
      if (text == null || !mounted) return;
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
        throw const FormatException('不是番谱导出的 JSON（缺少 items 列表）');
      }
      final app = context.read<AppState>();
      await app.addBoardFromJson(decoded);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final title = decoded['title'] as String? ?? '未命名谱';
      Navigator.of(context).popUntil((route) => route.isFirst);
      messenger.showSnackBar(SnackBar(content: Text('已导入「$title」，回到首页查看')));
    } catch (error) {
      _toast(error is ExportException ? error.message : '导入失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.controller.board;
    return Scaffold(
      appBar: AppBar(
        title: const Text('导出'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${board.mode.label} · ${board.items.length} 部',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.textMuted
                      : Colors.black45,
                ),
              ),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          final options = _optionsPanel(context);
          final preview = _previewPanel(context);
          if (!wide) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
              children: [
                SizedBox(height: 440, child: preview),
                const SizedBox(height: 14),
                options,
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 344,
                  child: SingleChildScrollView(child: options),
                ),
                const SizedBox(width: 14),
                Expanded(child: preview),
              ],
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------ 选项

  Widget _optionsPanel(BuildContext context) {
    final style = _style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(
          context,
          title: '画面',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 1080, label: Text('1080 宽')),
                  ButtonSegment(value: 1440, label: Text('1440 宽')),
                ],
                selected: {style.width},
                onSelectionChanged: (values) =>
                    _updateStyle((s) => s.width = values.first),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Text('列数', style: TextStyle(fontSize: 13)),
                  Expanded(
                    child: Slider(
                      value: style.columns.toDouble(),
                      min: 2,
                      max: 6,
                      divisions: 4,
                      label: '${style.columns} 列',
                      onChanged: (value) =>
                          _updateStyle((s) => s.columns = value.round()),
                    ),
                  ),
                  SizedBox(
                    width: 16,
                    child: Text(
                      '${style.columns}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
              _switchTile(
                '深色背景',
                style.dark,
                (value) => _updateStyle((s) => s.dark = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          context,
          title: '内容',
          child: Column(
            children: [
              _switchTile(
                '显示评分',
                style.showScore,
                (value) => _updateStyle((s) => s.showScore = value),
              ),
              _switchTile(
                '显示名次',
                style.showRank,
                (value) => _updateStyle((s) => s.showRank = value),
              ),
              _switchTile(
                '水印',
                style.watermark,
                (value) => _updateStyle((s) => s.watermark = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          context,
          title: '导出',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _exporting ? null : _savePng,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(_exporting ? '处理中…' : '保存 PNG 长图'),
              ),
              if (!isDesktop) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _exporting ? null : _sharePng,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('分享图片'),
                ),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _exporting ? null : _exportJson,
                icon: const Icon(Icons.data_object_rounded, size: 18),
                label: const Text('导出 JSON'),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _exporting ? null : _importJson,
                icon: const Icon(Icons.file_open_outlined, size: 18),
                label: const Text('导入 JSON 到首页'),
              ),
              const SizedBox(height: 6),
              Text(
                'PNG 超过约 12000px 会自动切成多页；'
                'JSON 包含四种模式的全部数据，可以跨设备迁移整张谱。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.textMuted
                      : Colors.black45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _switchTile(String title, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: VisualDensity.compact,
      title: Text(title, style: const TextStyle(fontSize: 13)),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _panel(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  // ------------------------------------------------------------ 预览

  Widget _previewPanel(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                const Text(
                  '预览',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 8),
                if (_pageCount > 1)
                  Text(
                    '共 $_pageCount 页',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: dark ? AppColors.textMuted : Colors.black45,
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: '重新生成预览',
                  onPressed: _previewLoading ? null : _generatePreview,
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Container(
              width: double.infinity,
              color: dark ? AppColors.ink : AppColors.paper,
              child: _previewContent(context, dark),
            ),
          ),
          if (_previewLoading) const LinearProgressIndicator(minHeight: 3),
        ],
      ),
    );
  }

  Widget _previewContent(BuildContext context, bool dark) {
    if (_previewError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _previewError!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, height: 1.5),
          ),
        ),
      );
    }
    final preview = _preview;
    if (preview == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: 12),
            Text(
              '正在生成预览…',
              style: TextStyle(
                fontSize: 12.5,
                color: dark ? AppColors.textMuted : Colors.black45,
              ),
            ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          preview,
          width: double.infinity,
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          cacheWidth: 900,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}
