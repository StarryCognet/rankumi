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
import '../glyphs.dart';
import 'editor_page.dart';
import 'library_page.dart';

/// 「我的谱」Tab：首页内容，不含 AppBar / 底部导航（由 AppShell 提供）。
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    final totalItems = app.boards.fold<int>(
      0,
      (sum, board) => sum + board.items.length,
    );
    final rated = app.boards
        .expand((board) => board.items)
        .where((item) => item.effectiveRate > 0)
        .toList();
    final average = rated.isEmpty
        ? null
        : rated.fold<int>(0, (sum, item) => sum + item.effectiveRate) /
              rated.length;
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
                _HeroCard(app: app, onOpenSettings: onOpenSettings),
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
                        glyph: AppGlyphs.star,
                        value: average == null
                            ? '—'
                            : average.toStringAsFixed(1),
                        label: '平均分',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Text(
                      '数据源',
                      style: AppTextStyle.title3.of(context, emphasized: true),
                    ),
                    const Spacer(),
                    Text(
                      '登录后可直接导入自己的收藏',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final bangumi = _SourceModuleCard(
                      glyph: AppGlyphs.star,
                      color: const Color(0xFFF09199),
                      title: 'Bangumi',
                      status: app.isLoggedIn
                          ? '已登录 · ${app.displayUser}'
                          : '收藏 / 搜索',
                      description: '按用户名读取公开收藏，登录后导入自己的私密收藏。',
                      onTap: () => _openSource(
                        context,
                        const LibraryPage(title: 'Bangumi 收藏', initialTab: 0),
                      ),
                    );
                    final bilibili = _SourceModuleCard(
                      glyph: AppGlyphs.qr,
                      color: const Color(0xFFFB7299),
                      title: '哔哩哔哩',
                      status: app.isBiliLoggedIn
                          ? '已登录 · ${app.biliSession.username ?? 'B 站用户'}'
                          : '扫码登录 / 追番',
                      description: '官方索引按类型、年份、风格筛选；扫码后读取我的追番。',
                      onTap: () => _openSource(
                        context,
                        const LibraryPage(
                          title: '哔哩哔哩',
                          initialTab: 1,
                          openBiliFollows: true,
                        ),
                      ),
                    );
                    if (constraints.maxWidth < 580) {
                      return Column(
                        children: [
                          bangumi,
                          const SizedBox(height: 10),
                          bilibili,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: bangumi),
                        const SizedBox(width: 10),
                        Expanded(child: bilibili),
                      ],
                    );
                  },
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
                      '${app.boards.length}',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const Spacer(),
                    TonalButton(
                      glyph: AppGlyphs.add,
                      label: '新建',
                      onPressed: () => HomeActions.create(context),
                    ),
                  ],
                ),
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
                else
                  generateSection(
                    items: [
                      for (final board in app.boards)
                        _BoardRow(
                          board: board,
                          onOpen: () => BaseNavigator.push<void>(
                            context,
                            EditorPage(board: board),
                          ),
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

  Future<void> _openSource(BuildContext context, LibraryPage page) async {
    final refs = await BaseNavigator.push<List<AnimeRef>>(context, page);
    if (refs == null || refs.isEmpty || !context.mounted) return;
    final app = context.read<AppState>();
    final board = await app.createBoard(
      mode: BoardMode.tier,
      title: '${page.title} · 番谱',
    );
    if (!context.mounted) return;
    await BaseNavigator.push<void>(
      context,
      EditorPage(board: board, initialRefs: refs),
    );
  }

  Future<void> _deleteBoard(BuildContext context, Board board) async {
    final app = context.read<AppState>();
    final confirmed = await confirmDialog(
      context,
      title: '删除这张谱？',
      message: '「${board.title}」会从本机删除，无法恢复。',
      confirm: '删除',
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

class _SourceModuleCard extends StatelessWidget {
  const _SourceModuleCard({
    required this.glyph,
    required this.color,
    required this.title,
    required this.status,
    required this.description,
    required this.onTap,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final String status;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PressRegion(
      onTap: onTap,
      shape: AppShape.lg,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: GlyphIcon(glyph, size: 21, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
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
                              status,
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
                      description,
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
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: GlyphIcon(
                  Glyphs.chevronForward,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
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
    required this.onDuplicate,
    required this.onDelete,
  });

  final Board board;
  final VoidCallback onOpen;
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
