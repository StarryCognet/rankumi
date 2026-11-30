import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/mode_switcher.dart';
import 'editor_page.dart';
import 'library_page.dart';
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.coral, AppColors.amber],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: const Text(
                '谱',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('番谱'),
                Text(
                  'Rankumi · 看过的番，终有一谱',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    color: dark ? AppColors.textMuted : Colors.black45,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '设置与登录',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SettingsPage())),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              _Hero(
                username: app.displayUser,
                onNew: () => _createBoard(context),
                onImport: () => _importCollection(context),
              ),
              const SizedBox(height: 26),
              Row(
                children: [
                  Text(
                    '我的谱',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: dark ? AppColors.text : AppColors.textDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${app.boards.length}',
                    style: TextStyle(
                      fontSize: 13,
                      color: dark ? AppColors.textMuted : Colors.black45,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _createBoard(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('新建'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (app.boards.isEmpty)
                _EmptyBoards(onCreate: () => _createBoard(context))
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth > 980
                        ? 3
                        : (constraints.maxWidth > 620 ? 2 : 1);
                    const gap = 14.0;
                    final width =
                        (constraints.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final board in app.boards)
                          SizedBox(
                            width: width,
                            child: _BoardCard(
                              board: board,
                              onOpen: () => _openBoard(context, board),
                              onDuplicate: () => app.duplicateBoard(board),
                              onDelete: () => _deleteBoard(context, board),
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBoard(BuildContext context, Board board) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditorPage(board: board)));
  }

  Future<void> _createBoard(BuildContext context) async {
    final app = context.read<AppState>();
    final titleController = TextEditingController(text: '我的番谱');
    var mode = BoardMode.tier;
    final result = await showDialog<(BoardMode, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('新建一张谱'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: true,
                  decoration: const InputDecoration(hintText: '给这张谱起个名字'),
                ),
                const SizedBox(height: 18),
                const Text(
                  '先用哪种排序方式？',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in BoardMode.values)
                      ChoiceChip(
                        label: Text(value.label),
                        avatar: Icon(
                          ModeSwitcher.iconOf(value),
                          size: 16,
                          color: mode == value ? AppColors.coral : Colors.grey,
                        ),
                        selected: mode == value,
                        onSelected: (_) => setState(() => mode = value),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  mode.description,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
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
              onPressed: () =>
                  Navigator.of(dialogContext)
                      .pop((mode, titleController.text.trim())),
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    final board = await app.createBoard(
      mode: result.$1,
      title: result.$2.isEmpty ? '我的番谱' : result.$2,
      tiers: Tier.defaults(),
    );
    if (!context.mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditorPage(board: board)));
  }

  Future<void> _importCollection(BuildContext context) async {
    final app = context.read<AppState>();
    final refs = await Navigator.of(context).push<List<AnimeRef>>(
      MaterialPageRoute(builder: (_) => const LibraryPage()),
    );
    if (refs == null || refs.isEmpty || !context.mounted) return;
    final board = await app.createBoard(
      mode: BoardMode.tier,
      title: '${app.username ?? '我的'}番谱',
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditorPage(board: board, initialRefs: refs),
      ),
    );
  }

  Future<void> _deleteBoard(BuildContext context, Board board) async {
    final app = context.read<AppState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这张谱？'),
        content: Text('「${board.title}」会从本机删除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await app.deleteBoard(board.id);
    }
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.username,
    required this.onNew,
    required this.onImport,
  });

  final String username;
  final VoidCallback onNew;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF1C1A1F), Color(0xFF17191F)]
              : const [Colors.white, Color(0xFFFBF3E9)],
        ),
        border: Border.all(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 18,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          SizedBox(
            width: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kSlogan,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: dark ? AppColors.text : AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '把 Bangumi 收藏和 B 站番剧放进同一张谱：分级、数字、评分、对决，排完直接导出图片。',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: dark ? AppColors.textMuted : Colors.black54,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 16,
                      color: AppColors.coral,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      username,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: dark ? AppColors.textMuted : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onNew,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('新建谱'),
              ),
              OutlinedButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('从 Bangumi 导入'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({
    required this.board,
    required this.onOpen,
    required this.onDuplicate,
    required this.onDelete,
  });

  final Board board;
  final VoidCallback onOpen;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final avg = board.averageRate;
    final updated = DateFormat('MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(board.updatedAt));
    return Card(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.coral.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          ModeSwitcher.iconOf(board.mode),
                          size: 13,
                          color: AppColors.coral,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          board.mode.label,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.coral,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 32,
                    height: 28,
                    child: PopupMenuButton<String>(
                      tooltip: '更多',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 20,
                        color: dark ? AppColors.textMuted : Colors.black45,
                      ),
                      onSelected: (value) {
                        if (value == 'duplicate') onDuplicate();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'duplicate', child: Text('复制这张谱')),
                        PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                board.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: dark ? AppColors.text : AppColors.textDark,
                ),
              ),
              if (board.subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  board.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: dark ? AppColors.textMuted : Colors.black45,
                  ),
                ),
              ],
              const Spacer(),
              const SizedBox(height: 14),
              Row(
                children: [
                  _Stat(
                    icon: Icons.movie_filter_outlined,
                    text: '${board.items.length} 部',
                  ),
                  const SizedBox(width: 14),
                  if (avg != null)
                    _Stat(
                      icon: Icons.star_outline_rounded,
                      text: avg.toStringAsFixed(1),
                    ),
                  const Spacer(),
                  Text(
                    updated,
                    style: TextStyle(
                      fontSize: 11,
                      color: dark ? AppColors.textMuted : Colors.black38,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: dark ? AppColors.textMuted : Colors.black45,
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: dark ? AppColors.textMuted : Colors.black54,
          ),
        ),
      ],
    );
  }
}

class _EmptyBoards extends StatelessWidget {
  const _EmptyBoards({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          children: [
            const Text(
              '还没有谱',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '新建一张，把看过的番拖进去。',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('新建谱'),
            ),
          ],
        ),
      ),
    );
  }
}
