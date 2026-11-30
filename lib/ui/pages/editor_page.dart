import 'dart:async';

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
import 'library_page.dart';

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

  @override
  void initState() {
    super.initState();
    _controller = BoardController(
      board: widget.board,
      app: context.read<AppState>(),
    );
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
    await _controller.flush();
    if (!mounted) return;
    await BaseNavigator.push<void>(
      context,
      ExportPage(controller: _controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final board = _controller.board;
        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _controller.flush();
          },
          child: PrismScaffold(
            bar: PreferredSize(
              preferredSize: const Size.fromHeight(pageToolbarHeight),
              child: AppBar(
                leading: IconButton(
                  tooltip: '返回',
                  icon: const GlyphIcon(Glyphs.chevronBack),
                  onPressed: () async {
                    await _controller.flush();
                    if (context.mounted) Navigator.of(context).pop();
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
                        Text(
                          board.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.pageTitle.of(context),
                        ),
                        Text(
                          board.subtitle.isEmpty
                              ? '${board.items.length} 部 · 点标题可改名'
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
                  IconButton(
                    tooltip: '撤销',
                    icon: const GlyphIcon(AppGlyphs.undo, size: 21),
                    onPressed: _controller.canUndo ? _controller.undo : null,
                  ),
                  IconButton(
                    tooltip: '重做',
                    icon: const GlyphIcon(AppGlyphs.redo, size: 21),
                    onPressed: _controller.canRedo ? _controller.redo : null,
                  ),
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
                      for (final mode in BoardMode.values) (mode, mode.label),
                    ],
                    value: board.mode,
                    onChanged: _controller.setMode,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      const GlyphIcon(
                        Glyphs.check,
                        size: 14,
                        color: Color(0xFF34C759),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '自动保存',
                        style: AppTextStyle.caption2
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                      if (_hint != null) ...[
                        const SizedBox(width: 12),
                        Text(
                          _hint!,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                      const Spacer(),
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
                          BoardMode.tier => TierView(controller: _controller),
                          BoardMode.rank => RankView(controller: _controller),
                          BoardMode.score => ScoreView(controller: _controller),
                          BoardMode.duel => DuelView(controller: _controller),
                        },
                ),
              ],
            ),
          ),
        );
      },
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
