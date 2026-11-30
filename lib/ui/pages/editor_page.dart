import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../../state/board_controller.dart';
import '../export/export_page.dart';
import '../modes/duel_view.dart';
import '../modes/rank_view.dart';
import '../modes/score_view.dart';
import '../modes/tier_view.dart';
import '../theme.dart';
import '../widgets/mode_switcher.dart';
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
        if (added > 0) _toast('已加入 $added 部');
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addItems() async {
    final refs = await Navigator.of(context).push<List<AnimeRef>>(
      MaterialPageRoute(
        builder: (_) => LibraryPage(
          existingKeys: {
            for (final item in _controller.board.items) ...item.ref.dedupeKeys,
          },
        ),
      ),
    );
    if (refs == null || refs.isEmpty) return;
    final added = _controller.addRefs(refs);
    _toast(added == 0 ? '这些番已经在谱里了' : '已加入 $added 部');
  }

  Future<void> _rename() async {
    final titleController = TextEditingController(
      text: _controller.board.title,
    );
    final subtitleController = TextEditingController(
      text: _controller.board.subtitle,
    );
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('编辑标题'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: '标题'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subtitleController,
                decoration: const InputDecoration(
                  labelText: '副标题（可选）',
                  hintText: '例如：2026 年我看过的番',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop((
              titleController.text.trim(),
              subtitleController.text.trim(),
            )),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    if (result.$1.isNotEmpty) _controller.updateTitle(result.$1);
    _controller.updateSubtitle(result.$2);
  }

  Future<void> _export() async {
    await _controller.flush();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ExportPage(controller: _controller)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final board = _controller.board;
        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _controller.flush();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: '返回',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () async {
                  await _controller.flush();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
              title: InkWell(
                onTap: _rename,
                borderRadius: BorderRadius.circular(8),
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
                      ),
                      Text(
                        board.subtitle.isEmpty
                            ? '${board.items.length} 部 · 点标题可改名'
                            : board.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                          color: dark ? AppColors.textMuted : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                IconButton(
                  tooltip: '撤销',
                  onPressed: _controller.canUndo ? _controller.undo : null,
                  icon: const Icon(Icons.undo_rounded),
                ),
                IconButton(
                  tooltip: '重做',
                  onPressed: _controller.canRedo ? _controller.redo : null,
                  icon: const Icon(Icons.redo_rounded),
                ),
                IconButton(
                  tooltip: '添加番剧',
                  onPressed: _addItems,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
                PopupMenuButton<String>(
                  tooltip: '更多',
                  onSelected: (value) {
                    if (value == 'rename') _rename();
                    if (value == 'export') _export();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('编辑标题')),
                    PopupMenuItem(value: 'export', child: Text('导出')),
                  ],
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    children: [
                      ModeSwitcher(
                        mode: board.mode,
                        onChanged: _controller.setMode,
                      ),
                      const Spacer(),
                      _SaveBadge(controller: _controller),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: _export,
                        icon: const Icon(Icons.ios_share_rounded, size: 17),
                        label: const Text('导出'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.coral.withValues(
                            alpha: 0.16,
                          ),
                          foregroundColor: AppColors.coral,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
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

class _SaveBadge extends StatelessWidget {
  const _SaveBadge({required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.check_circle_outline_rounded,
          size: 14,
          color: dark ? AppColors.textMuted : Colors.black38,
        ),
        const SizedBox(width: 4),
        Text(
          '自动保存',
          style: TextStyle(
            fontSize: 11,
            color: dark ? AppColors.textMuted : Colors.black38,
          ),
        ),
      ],
    );
  }
}

class _EmptyEditor extends StatelessWidget {
  const _EmptyEditor({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '这张谱还是空的',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            '从 Bangumi 收藏或 B 站番剧里挑几部进来。',
            style: TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加番剧'),
          ),
        ],
      ),
    );
  }
}
