import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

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
  Timer? _hintTimer;
  String? _hint;

  /// 本地即时缩放，拖动时只重建编辑器；松手才写回设置。
  late double _coverScale;

  @override
  void initState() {
    super.initState();
    _controller = BoardController(
      board: widget.board,
      app: context.read<AppState>(),
    );
    _coverScale = context.read<AppState>().coverScale;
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

  Future<void> _addItems() async {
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
                              label: '批量整理',
                              glyph: AppGlyphs.grid,
                              onPressed: _organize,
                            ),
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
                    SizedBox(height: context.contentTopPadding),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: SegmentedControl<BoardMode>(
                        segments: [
                          for (final mode in BoardMode.values)
                            (mode, mode.label),
                        ],
                        value: board.mode,
                        onChanged: _controller.setMode,
                      ),
                    ),
                    if (board.mode != BoardMode.duel)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 12, 2),
                        child: Row(
                          children: [
                            Text(
                              '封面',
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                            Expanded(
                              child: Slider(
                                value: _coverScale,
                                min: 0.6,
                                max: 1.6,
                                onChanged: (value) =>
                                    setState(() => _coverScale = value),
                                onChangeEnd: (value) => context
                                    .read<AppState>()
                                    .setCoverScale(value),
                              ),
                            ),
                            PressRegion(
                              onTap: () {
                                setState(() => _coverScale = 1.0);
                                context.read<AppState>().setCoverScale(1.0);
                              },
                              shape: AppShape.sm,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  '${(_coverScale * 100).round()}%',
                                  style: AppTextStyle.caption2.of(context)
                                      .copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          _SaveIndicator(
                            controller: _controller,
                            onRetry: _controller.flush,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _hint == null
                                ? const SizedBox.shrink()
                                : Text(
                                    _hint!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.caption2
                                        .of(context)
                                        .copyWith(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${board.items.length} 部',
                            style: AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: board.items.isEmpty
                          ? _EmptyEditor(onAdd: _addItems)
                          : switch (board.mode) {
                              BoardMode.tier => TierView(
                                controller: _controller,
                                coverScale: _coverScale,
                              ),
                              BoardMode.rank => RankView(
                                controller: _controller,
                                coverScale: _coverScale,
                              ),
                              BoardMode.score => ScoreView(
                                controller: _controller,
                                coverScale: _coverScale,
                              ),
                              BoardMode.duel => DuelView(
                                controller: _controller,
                              ),
                            },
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
      BoardSaveStatus.saving => (
        AppGlyphs.refresh,
        const Color(0xFFFF9F0A),
        '保存中…',
      ),
      BoardSaveStatus.saved => (
        Glyphs.check,
        const Color(0xFF34C759),
        savedAt == null
            ? '已保存'
            : '已保存 ${savedAt.hour.toString().padLeft(2, '0')}:'
                  '${savedAt.minute.toString().padLeft(2, '0')}',
      ),
      BoardSaveStatus.failed => (Glyphs.close, scheme.error, '保存失败，点此重试'),
      BoardSaveStatus.idle => (Glyphs.check, const Color(0xFF34C759), '自动保存'),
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
  const _EmptyEditor({required this.onAdd});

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
