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
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  '谱',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: scheme.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    kAppChineseName,
                    style: AppTextStyle.headline.of(context),
                  ),
                  Text(
                    'Rankumi · 看过的番，终有一谱',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '设置与登录',
              icon: const GlyphIcon(AppGlyphs.settings),
              onPressed: () =>
                  BaseNavigator.push<void>(context, const SettingsPage()),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding + 8,
          16,
          context.bottomInset + 32,
        ),
        children: [
          _HeroCard(app: app),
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
                onPressed: () => _createBoard(context),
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
                onPressed: () => _createBoard(context),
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
    );
  }

  Future<void> _createBoard(BuildContext context) =>
      _HomeActions.create(context);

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

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.app});

  final AppState app;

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
                const GlyphIcon(
                  AppGlyphs.person,
                  size: 16,
                  color: Color(0xFFFF7A59),
                ),
                const SizedBox(width: 6),
                Text(
                  app.displayUser,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                if (!app.isLoggedIn) ...[
                  const SizedBox(width: 10),
                  TextButton(
                    onPressed: () =>
                        BaseNavigator.push<void>(context, const SettingsPage()),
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
                  onPressed: () => _HomeActions.create(context),
                  icon: const GlyphIcon(AppGlyphs.add, size: 17),
                  label: const Text('新建谱'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _HomeActions.import(context),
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

class _HomeActions {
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
    );
  }
}
