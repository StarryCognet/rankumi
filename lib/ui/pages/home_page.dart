import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../export/export_service.dart';
import '../glyphs.dart';
import 'bangumi/bangumi_home_page.dart';
import 'editor_page.dart';
import 'library_page.dart';
import 'stats_page.dart';

/// 「我的谱」Tab：首页内容，不含 AppBar / 底部导航（由 AppShell 提供）。
class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    final totalItems = app.boards.fold<int>(
      0,
      (sum, board) => sum + board.items.length,
    );
    // 同一部番可能同时出现在多张谱里；按条目去重后再算平均分，
    // 否则多开一张谱就会把它重复计入。
    final ratedByKey = <String, int>{};
    for (final board in app.boards) {
      for (final item in board.items) {
        if (item.effectiveRate <= 0) continue;
        // 用显示标题去重，Bangumi 和 B 站导入的同一部也能合并统计。
        ratedByKey.putIfAbsent(
          item.ref.displayTitle.trim().toLowerCase(),
          () => item.effectiveRate,
        );
      }
    }
    final average = ratedByKey.isEmpty
        ? null
        : ratedByKey.values.fold<int>(0, (sum, rate) => sum + rate) /
              ratedByKey.length;
    final query = _query.text.trim().toLowerCase();
    final visibleBoards = query.isEmpty
        ? app.boards
        : app.boards
              .where((board) => board.title.toLowerCase().contains(query))
              .toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        context.contentTopPadding + 8,
        16,
        context.bottomInset + 24,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroCard(app: app, onOpenSettings: widget.onOpenSettings),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        glyph: AppGlyphs.list,
                        value: '${app.boards.length}',
                        label: '张谱',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        glyph: AppGlyphs.star,
                        value: '$totalItems',
                        label: '部番剧',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        glyph: AppGlyphs.compare,
                        value: average == null
                            ? '—'
                            : average.toStringAsFixed(1),
                        label: '平均分',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _InsightCard(
                  onTap: () => BaseNavigator.push<void>(
                    context,
                    const StatsPage(),
                  ),
                ),
                const SizedBox(height: 14),
                _BangumiModuleCard(
                  loggedIn: app.isLoggedIn,
                  userName: app.displayUser,
                  onTap: () => BaseNavigator.push<void>(
                    context,
                    const BangumiHomePage(),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Text(
                      '我的谱',
                      style: AppTextStyle.title3.of(context, emphasized: true),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      query.isEmpty
                          ? '${app.boards.length}'
                          : '${visibleBoards.length} / ${app.boards.length}',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
                if (app.boards.length > 3) ...[
                  const SizedBox(height: 8),
                  SearchField(
                    controller: _query,
                    hintText: '搜索我的谱',
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 8),
                if (app.boards.isEmpty)
                  NullStatus(
                    label: '还没有谱',
                    description: '新建一张，把看过的番拖进去。',
                    illustration: Illustration.search,
                    action: FilledButton(
                      onPressed: () => HomeActions.create(context),
                      child: const Text('新建谱'),
                    ),
                  )
                else if (visibleBoards.isEmpty)
                  NullStatus(
                    label: '没有匹配的谱',
                    description: '换个关键词试试。',
                    illustration: Illustration.search,
                  )
                else
                  generateSection(
                    items: [
                      for (final board in visibleBoards)
                        _BoardRow(
                          board: board,
                          onOpen: () => BaseNavigator.push<void>(
                            context,
                            EditorPage(board: board),
                          ),
                          onRename: () => _renameBoard(context, board),
                          onDuplicate: () => app.duplicateBoard(board),
                          onDelete: () => _deleteBoard(context, board),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _renameBoard(BuildContext context, Board board) async {
    final result = await promptTitleAndSubtitle(
      context,
      title: '编辑谱信息',
      initialTitle: board.title,
      initialSubtitle: board.subtitle,
    );
    if (result == null || !context.mounted) return;
    if (result.$1.isNotEmpty) board.title = result.$1;
    board.subtitle = result.$2;
    await context.read<AppState>().saveBoard(board);
  }

  Future<void> _deleteBoard(BuildContext context, Board board) async {
    final app = context.read<AppState>();
    final confirmed = await confirmDialog(
      context,
      title: '删除这张谱？',
      message: '「${board.title}」会移到回收站，可以在设置 → 数据与备份里恢复。',
      confirm: '移到回收站',
      destructive: true,
    );
    if (confirmed) await app.deleteBoard(board.id);
  }
}

/// 新建 / 导入的公共入口，供 AppShell 的 AppBar 与首页复用。
abstract final class HomeActions {
  static Future<void> create(BuildContext context) async {
    final app = context.read<AppState>();
    final result = await showFloatingDialog<(BoardMode, String)>(
      context: context,
      child: const _CreateBoardDialog(),
    );
    if (result == null || !context.mounted) return;
    final board = await app.createBoard(
      mode: result.$1,
      title: result.$2.isEmpty ? '我的番谱' : result.$2,
      tiers: Tier.defaults(),
    );
    if (!context.mounted) return;
    await BaseNavigator.push<void>(context, EditorPage(board: board));
  }

  static Future<void> import(BuildContext context) async {
    final app = context.read<AppState>();
    final refs = await BaseNavigator.push<List<AnimeRef>>(
      context,
      const LibraryPage(),
    );
    if (refs == null || refs.isEmpty || !context.mounted) return;
    final board = await app.createBoard(
      mode: BoardMode.tier,
      title: '${app.username ?? '我的'}番谱',
    );
    if (!context.mounted) return;
    await BaseNavigator.push<void>(
      context,
      EditorPage(board: board, initialRefs: refs),
    );
  }

  /// 首页直接导入 JSON / 全量备份，不用先新建一张空谱再进导出页。
  static Future<void> importJson(BuildContext context) async {
    final app = context.read<AppState>();
    try {
      final text = await ExportService.pickJsonText();
      if (text == null || !context.mounted) return;
      final count = await app.importBackup(text);
      if (!context.mounted) return;
      await showMessage(
        context,
        title: '导入成功',
        message: '已导入 $count 张谱。',
      );
    } catch (error) {
      if (!context.mounted) return;
      await showMessage(context, title: '导入失败', message: '$error');
    }
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.app, required this.onOpenSettings});

  final AppState app;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.xl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              kSlogan,
              style: AppTextStyle.title1.of(context, emphasized: true),
            ),
            const SizedBox(height: 8),
            Text(
              '把 Bangumi 收藏和 B 站番剧放进同一张谱：分级、数字、评分、对决，排完直接导出图片。',
              style: AppTextStyle.callout
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                GlyphIcon(
                  app.isLoggedIn ? Glyphs.check : AppGlyphs.person,
                  size: 16,
                  color: app.isLoggedIn
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  app.isLoggedIn
                      ? '已登录：${app.displayUser}'
                      : '未登录也能用 · 登录只为导入自己的收藏',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                if (!app.isLoggedIn) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: onOpenSettings,
                    child: const Text('登录'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: () => HomeActions.create(context),
                  icon: const GlyphIcon(AppGlyphs.add, size: 17),
                  label: const Text('新建谱'),
                ),
                OutlinedButton.icon(
                  onPressed: () => HomeActions.import(context),
                  icon: const GlyphIcon(AppGlyphs.importArrow, size: 17),
                  label: const Text('从 Bangumi 导入'),
                ),
                OutlinedButton.icon(
                  onPressed: () => HomeActions.importJson(context),
                  icon: const GlyphIcon(AppGlyphs.importArrow, size: 17),
                  label: const Text('导入 JSON'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.glyph,
    required this.value,
    required this.label,
  });

  final Glyph glyph;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.lg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlyphIcon(glyph, size: 18, color: scheme.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTextStyle.title3.of(context, emphasized: true),
            ),
            Text(
              label,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    const color = Color(0xFF4DABF7);
    return PressRegion(
      onTap: onTap,
      shape: AppShape.lg,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const GlyphIcon(
                  AppGlyphs.compare,
                  size: 23,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '数据洞察',
                      style: AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '评分分布、和大众口味的分歧、最高分与来源构成。',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BangumiModuleCard extends StatelessWidget {
  const _BangumiModuleCard({
    required this.loggedIn,
    required this.userName,
    required this.onTap,
  });

  final bool loggedIn;
  final String userName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    const color = Color(0xFFF09199);
    return PressRegion(
      onTap: onTap,
      shape: AppShape.lg,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const GlyphIcon(AppGlyphs.star, size: 23, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Bangumi',
                          style: AppTextStyle.headline.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              loggedIn ? '已登录 · $userName' : '账户客户端',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(
                                    color: color,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '收藏、时间线、条目详情、章节与制作人员，都在应用内查看。',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({
    required this.board,
    required this.onOpen,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
  });

  final Board board;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final avg = board.averageRate;
    final updated = DateFormat('MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(board.updatedAt));
    return DecorationListItem(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: GlyphIcon(
          _modeGlyph(board.mode),
          size: 20,
          color: scheme.primary,
        ),
      ),
      title: Text(
        board.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.subheadline.of(context, emphasized: true),
      ),
      subtitle: Text(
        '${board.mode.label} · ${board.items.length} 部'
        '${avg == null ? '' : ' · ${avg.toStringAsFixed(1)} 分'} · $updated',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: PopupAnchor(
        targetBuilder: (open) => IconButton(
          icon: const GlyphIcon(Glyphs.more, size: 20),
          onPressed: open,
        ),
        popupBuilder: (_) => PopupMenu(
          items: [
            PopupMenuItem(
              label: '编辑标题',
              glyph: AppGlyphs.edit,
              onPressed: onRename,
            ),
            PopupMenuItem(
              label: '复制这张谱',
              glyph: Glyphs.copy,
              onPressed: onDuplicate,
            ),
            PopupMenuItem(
              label: '删除',
              glyph: AppGlyphs.trash,
              danger: true,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
      onPressed: onOpen,
    );
  }

  static Glyph _modeGlyph(BoardMode mode) => switch (mode) {
    BoardMode.tier => AppGlyphs.tier,
    BoardMode.rank => AppGlyphs.list,
    BoardMode.score => AppGlyphs.star,
    BoardMode.duel => AppGlyphs.compare,
  };
}

class _CreateBoardDialog extends StatefulWidget {
  const _CreateBoardDialog();

  @override
  State<_CreateBoardDialog> createState() => _CreateBoardDialogState();
}

class _CreateBoardDialogState extends State<_CreateBoardDialog> {
  final _title = TextEditingController(text: '我的番谱');
  BoardMode _mode = BoardMode.tier;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return AlertDialog(
      title: '新建一张谱',
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop((_mode, _title.text.trim())),
          child: const Text('创建'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(hintText: '给这张谱起个名字'),
          ),
          const SizedBox(height: 14),
          SegmentedControl<BoardMode>(
            segments: [for (final mode in BoardMode.values) (mode, mode.label)],
            value: _mode,
            onChanged: (mode) => setState(() => _mode = mode),
          ),
          const SizedBox(height: 8),
          Text(
            _mode.description,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
