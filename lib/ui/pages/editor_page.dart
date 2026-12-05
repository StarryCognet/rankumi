import 'dart:async';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/local_photo_store.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../../state/board_controller.dart';
import '../dialogs.dart';
import '../export/export_page.dart';
import '../glyphs.dart';
import '../modes/duel_view.dart';
import '../modes/rank_view.dart';
import '../modes/score_view.dart';
import '../modes/tier_view.dart';
import '../widgets/poster_card.dart';
import 'library_page.dart';
import 'organize_page.dart';
import '../theme.dart';

enum _AddKind { source, photo }

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.board,
    this.initialRefs = const [],
  });

  final Board board;
  final List<AnimeRef> initialRefs;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final BoardController _controller;
  late final AppState _app;
  late final Future<bool> Function() _windowCloseFlush;
  Timer? _hintTimer;
  String? _hint;

  /// 本地即时缩放，拖动时只重建编辑器；松手才写回设置。
  late double _coverScale;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _controller = BoardController(board: widget.board, app: _app);
    _windowCloseFlush = _controller.flush;
    _app.registerWindowCloseFlusher(_windowCloseFlush);
    _coverScale = _app.coverScale;
    if (widget.initialRefs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final added = _controller.addRefs(widget.initialRefs);
        if (added > 0) _flash('已加入 $added 部');
      });
    }
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _app.unregisterWindowCloseFlusher(_windowCloseFlush);
    _controller.dispose();
    super.dispose();
  }

  void _flash(String message) {
    if (!mounted) return;
    _hintTimer?.cancel();
    setState(() => _hint = message);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _hint = null);
    });
  }

  static const _imageGroup = XTypeGroup(
    label: '图片',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
    mimeTypes: [
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/gif',
      'image/bmp',
    ],
    uniformTypeIdentifiers: ['public.image'],
  );

  Future<void> _addItems() async {
    final kind = await showFloatingDialog<_AddKind>(
      context: context,
      child: AlertDialog(
        title: '添加条目',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PressRegion(
              onTap: () => Navigator.of(context).pop(_AddKind.source),
              child: const ListRow(
                leading: GlyphIcon(Glyphs.search),
                title: Text('从番剧来源添加'),
                subtitle: Text('Bangumi 收藏 / B 站 / 搜索'),
              ),
            ),
            PressRegion(
              onTap: () => Navigator.of(context).pop(_AddKind.photo),
              child: const ListRow(
                leading: GlyphIcon(AppGlyphs.add),
                title: Text('上传本地照片'),
                subtitle: Text('任意图片都能作为一条，和番剧无关也能排序'),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (kind == _AddKind.photo) {
      await _addLocalPhotos();
      return;
    }
    if (kind != _AddKind.source) return;
    final refs = await BaseNavigator.push<List<AnimeRef>>(
      context,
      LibraryPage(
        existingKeys: {
          for (final item in _controller.board.items) ...item.ref.dedupeKeys,
        },
      ),
    );
    if (refs == null || refs.isEmpty) return;
    final added = _controller.addRefs(refs);
    _flash(added == 0 ? '这些番已经在谱里了' : '已加入 $added 部');
  }

  Future<void> _addLocalPhotos() async {
    final files = await openFiles(acceptedTypeGroups: const [_imageGroup]);
    if (files.isEmpty || !mounted) return;
    final refs = <AnimeRef>[];
    var failed = 0;
    for (final file in files) {
      try {
        final bytes = await file.readAsBytes();
        refs.add(
          await _app.localPhotos.importAsRef(
            bytes: bytes,
            originalName: file.name,
          ),
        );
      } on LocalPhotoException {
        failed++;
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    if (refs.isEmpty) {
      _flash('没有可导入的照片（支持 JPG / PNG / WebP，单张不超过 15MB）');
      return;
    }
    final added = _controller.addRefs(refs);
    _flash(failed > 0 ? '已加入 $added 张照片，$failed 张无法导入' : '已加入 $added 张照片');
  }

  Future<void> _rename() async {
    final result = await promptTitleAndSubtitle(
      context,
      title: '编辑标题',
      initialTitle: _controller.board.title,
      initialSubtitle: _controller.board.subtitle,
    );
    if (result == null) return;
    if (result.$1.isNotEmpty) _controller.updateTitle(result.$1);
    _controller.updateSubtitle(result.$2);
  }

  Future<void> _export() async {
    if (!await _controller.flush()) {
      _flash('保存失败，请重试');
      return;
    }
    if (!mounted) return;
    await BaseNavigator.push<void>(
      context,
      ExportPage(controller: _controller),
    );
  }

  Future<void> _organize() async {
    await BaseNavigator.push<void>(
      context,
      OrganizePage(controller: _controller),
    );
  }

  Future<void> _openDisplaySettings() async {
    final value = await showFloatingDialog<double>(
      context: context,
      child: _CoverScaleDialog(value: _coverScale),
    );
    if (value == null || !mounted) return;
    setState(() => _coverScale = value);
    await context.read<AppState>().setCoverScale(value);
  }

  Future<void> _randomPick() async {
    final items = _controller.board.items;
    if (items.isEmpty) {
      _flash('谱里还没有番');
      return;
    }
    final item = items[math.Random().nextInt(items.length)];
    await showFloatingDialog<void>(
      context: context,
      child: AlertDialog(
        title: '随机抽一部',
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('好'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _randomPick();
            },
            child: const Text('再抽一次'),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PosterCard(
              ref: item.ref,
              width: 160,
              rate: item.effectiveRate == 0 ? null : item.effectiveRate,
            ),
            const SizedBox(height: 8),
            Text(
              item.note ?? '已随机选中',
              textAlign: TextAlign.center,
              style: AppTextStyle.footnote.of(context),
            ),
          ],
        ),
      ),
    );
  }

  /// 桌面编辑器快捷键：撤销/重做/立即保存。
  Map<ShortcutActivator, VoidCallback> _shortcuts() => {
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
        _controller.undo,
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
        _controller.redo,
    const SingleActivator(LogicalKeyboardKey.keyY, control: true):
        _controller.redo,
    const SingleActivator(LogicalKeyboardKey.keyS, control: true):
        _controller.flush,
    const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
        _controller.undo,
    const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
        _controller.redo,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final compactBar = context.isMobileView;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final board = _controller.board;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final navigator = Navigator.of(context);
            final saved = await _controller.flush();
            if (!mounted) return;
            if (saved) {
              navigator.pop();
            } else {
              _flash('保存失败，请重试');
            }
          },
          child: CallbackShortcuts(
            bindings: _shortcuts(),
            child: Focus(
              autofocus: true,
              child: PrismScaffold(
                bar: PreferredSize(
                  preferredSize: const Size.fromHeight(pageToolbarHeight),
                  child: AppBar(
                    leading: IconButton(
                      tooltip: '返回',
                      icon: const GlyphIcon(Glyphs.chevronBack),
                      onPressed: () async {
                        if (await _controller.flush()) {
                          if (context.mounted) Navigator.of(context).pop();
                        } else {
                          _flash('保存失败，请重试');
                        }
                      },
                    ),
                    title: PressRegion(
                      onTap: _rename,
                      shape: AppShape.sm,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    board.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.pageTitle.of(context),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                GlyphIcon(
                                  AppGlyphs.edit,
                                  size: 13,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                            Text(
                              board.subtitle.isEmpty
                                  ? '${board.items.length} 部番剧'
                                  : board.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    actions: [
                      // 窄屏只留常用的三个：添加、导出、更多；
                      // 撤销/重做在桌面是快捷键 + 图标，在手机上收进「更多」。
                      if (!compactBar) ...[
                        IconButton(
                          tooltip: '撤销',
                          icon: const GlyphIcon(AppGlyphs.undo, size: 21),
                          onPressed: _controller.canUndo
                              ? _controller.undo
                              : null,
                        ),
                        IconButton(
                          tooltip: '重做',
                          icon: const GlyphIcon(AppGlyphs.redo, size: 21),
                          onPressed: _controller.canRedo
                              ? _controller.redo
                              : null,
                        ),
                      ],
                      IconButton(
                        tooltip: '添加番剧',
                        icon: const GlyphIcon(AppGlyphs.add),
                        onPressed: _addItems,
                      ),
                      IconButton(
                        tooltip: '导出',
                        icon: const GlyphIcon(AppGlyphs.exportArrow),
                        onPressed: _export,
                      ),
                      PopupAnchor(
                        targetBuilder: (open) => IconButton(
                          tooltip: '更多',
                          icon: const GlyphIcon(Glyphs.more),
                          onPressed: open,
                        ),
                        popupBuilder: (_) => PopupMenu(
                          items: [
                            if (compactBar) ...[
                              PopupMenuItem(
                                label: '撤销',
                                glyph: AppGlyphs.undo,
                                onPressed: _controller.canUndo
                                    ? _controller.undo
                                    : null,
                              ),
                              PopupMenuItem(
                                label: '重做',
                                glyph: AppGlyphs.redo,
                                onPressed: _controller.canRedo
                                    ? _controller.redo
                                    : null,
                              ),
                            ],
                            PopupMenuItem(
                              label: '随机抽一部',
                              glyph: AppGlyphs.play,
                              onPressed: _randomPick,
                            ),
                            PopupMenuItem(
                              label: '编辑标题',
                              glyph: AppGlyphs.edit,
                              onPressed: _rename,
                            ),
                            PopupMenuItem(
                              label: '导出 PNG / JSON',
                              glyph: AppGlyphs.exportArrow,
                              onPressed: _export,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                body: Column(
                  children: [
                    SizedBox(height: context.contentTopPadding + 4),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                      child: SegmentedControl<BoardMode>(
                        segments: [
                          for (final mode in BoardMode.values)
                            (mode, mode.label),
                        ],
                        value: board.mode,
                        onChanged: _controller.setMode,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 8, 4),
                      child: Row(
                        children: [
                          _SaveIndicator(
                            controller: _controller,
                            onRetry: _controller.flush,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _hint ?? '${board.items.length} 部',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(
                                    color: _hint == null
                                        ? scheme.onSurfaceVariant
                                        : scheme.primary,
                                    fontWeight: _hint == null
                                        ? FontWeight.w400
                                        : FontWeight.w600,
                                  ),
                            ),
                          ),
                          if (board.mode != BoardMode.duel)
                            IconButton(
                              tooltip: '显示设置',
                              icon: const GlyphIcon(
                                AppGlyphs.settings,
                                size: 19,
                              ),
                              onPressed: _openDisplaySettings,
                            ),
                          TextButton.icon(
                            onPressed: _organize,
                            icon: const GlyphIcon(AppGlyphs.grid, size: 16),
                            label: const Text('整理'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : RankumiMotion.standard,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: board.items.isEmpty
                            ? _EmptyEditor(
                                key: const ValueKey('empty'),
                                onAdd: _addItems,
                              )
                            : switch (board.mode) {
                                BoardMode.tier => TierView(
                                  key: const ValueKey(BoardMode.tier),
                                  controller: _controller,
                                  coverScale: _coverScale,
                                ),
                                BoardMode.rank => RankView(
                                  key: const ValueKey(BoardMode.rank),
                                  controller: _controller,
                                  coverScale: _coverScale,
                                ),
                                BoardMode.score => ScoreView(
                                  key: const ValueKey(BoardMode.score),
                                  controller: _controller,
                                  coverScale: _coverScale,
                                ),
                                BoardMode.duel => DuelView(
                                  key: const ValueKey(BoardMode.duel),
                                  controller: _controller,
                                ),
                              },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CoverScaleDialog extends StatefulWidget {
  const _CoverScaleDialog({required this.value});

  final double value;

  @override
  State<_CoverScaleDialog> createState() => _CoverScaleDialogState();
}

class _CoverScaleDialogState extends State<_CoverScaleDialog> {
  late double _value = widget.value;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return AlertDialog(
      title: '显示设置',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => setState(() => _value = 1.0),
          child: const Text('重置'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_value),
          child: const Text('完成'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('封面大小'),
              const Spacer(),
              Text(
                '${(_value * 100).round()}%',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          Slider(
            value: _value,
            min: 0.6,
            max: 1.6,
            divisions: 10,
            label: '${(_value * 100).round()}%',
            onChanged: (value) => setState(() => _value = value),
          ),
        ],
      ),
    );
  }
}

class _SaveIndicator extends StatelessWidget {
  const _SaveIndicator({required this.controller, required this.onRetry});

  final BoardController controller;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final status = controller.saveStatus;
    final savedAt = controller.lastSavedAt;
    final (Glyph glyph, Color color, String text) = switch (status) {
      BoardSaveStatus.saving => (AppGlyphs.refresh, scheme.tertiary, '保存中…'),
      BoardSaveStatus.saved => (
        Glyphs.check,
        scheme.secondary,
        savedAt == null
            ? '已保存'
            : '已保存 ${savedAt.hour.toString().padLeft(2, '0')}:'
                  '${savedAt.minute.toString().padLeft(2, '0')}',
      ),
      BoardSaveStatus.failed => (Glyphs.close, scheme.error, '保存失败，点此重试'),
      BoardSaveStatus.idle => (Glyphs.check, scheme.secondary, '自动保存'),
    };
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GlyphIcon(glyph, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: AppTextStyle.caption2.of(context).copyWith(color: color),
        ),
      ],
    );
    if (status != BoardSaveStatus.failed) return content;
    return PressRegion(
      onTap: onRetry,
      shape: AppShape.sm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: content,
      ),
    );
  }
}

class _EmptyEditor extends StatelessWidget {
  const _EmptyEditor({super.key, required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return NullStatus(
      label: '这张谱还是空的',
      description: '从 Bangumi 收藏或 B 站番剧里挑几部进来。',
      illustration: Illustration.search,
      action: FilledButton.icon(
        onPressed: onAdd,
        icon: const GlyphIcon(AppGlyphs.add, size: 17),
        label: const Text('添加番剧'),
      ),
    );
  }
}
