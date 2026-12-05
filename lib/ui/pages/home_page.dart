import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../export/export_service.dart';
import '../glyphs.dart';
import '../theme.dart';
import '../widgets/cover_image.dart';
import '../widgets/poster_card.dart';
import 'all_items_page.dart';
import 'bangumi/subject_detail_page.dart';
import 'editor_page.dart';
import 'library_page.dart';
import 'stats_page.dart';

/// 「番谱」Tab：首页内容，不含 AppBar / 底部导航（由 AppShell 提供）。
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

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
    final query = _query.text.trim().toLowerCase();
    final visibleBoards = query.isEmpty
        ? app.boards
        : app.boards
              .where((board) => board.title.toLowerCase().contains(query))
              .toList();
    final latest = query.isEmpty && visibleBoards.isNotEmpty
        ? visibleBoards.first
        : null;
    final displayedBoards = query.isEmpty && latest != null
        ? visibleBoards.skip(1).toList()
        : visibleBoards;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                RankumiSpace.page,
                context.contentTopPadding + RankumiSpace.lg,
                RankumiSpace.page,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  _BoardHeader(
                    app: app,
                    shown: visibleBoards.length,
                    wide: MediaQuery.sizeOf(context).width >= 700,
                  ),
                  if (latest != null) ...[
                    const SizedBox(height: RankumiSpace.xl),
                    _ContinueCard(
                      board: latest,
                      onOpen: () => BaseNavigator.push<void>(
                        context,
                        EditorPage(board: latest),
                      ),
                    ),
                  ],
                  if (app.boards.length > 3) ...[
                    const SizedBox(height: RankumiSpace.lg),
                    SearchField(
                      controller: _query,
                      hintText: '搜索番谱',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                  const SizedBox(height: RankumiSpace.xl),
                  if (app.boards.isEmpty)
                    _EmptyHome(
                      onCreate: () => HomeActions.create(context),
                      onImport: () => HomeActions.import(context),
                    )
                  else if (visibleBoards.isEmpty)
                    NullStatus(
                      label: '没有找到这张谱',
                      description: '换一个标题关键词试试。',
                      illustration: Illustration.search,
                    )
                  else if (displayedBoards.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          latest == null ? '搜索结果' : '其他番谱',
                          style: AppTextStyle.title3.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(width: RankumiSpace.sm),
                        Text(
                          '${displayedBoards.length}',
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: RankumiSpace.sm),
                  ],
                ],
              ),
            ),
            if (displayedBoards.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: RankumiSpace.page,
                ),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final board = displayedBoards[index];
                    return _BoardCard(
                      board: board,
                      onOpen: () => BaseNavigator.push<void>(
                        context,
                        EditorPage(board: board),
                      ),
                      onRename: () => _renameBoard(context, board),
                      onDuplicate: () => app.duplicateBoard(board),
                      onDelete: () => _deleteBoard(context, board),
                    );
                  }, childCount: displayedBoards.length),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  RankumiSpace.page,
                  RankumiSpace.xl,
                  RankumiSpace.page,
                  context.bottomInset + 32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BangumiStrip(
                      title: '今日新番',
                      subtitle: 'Bangumi 今日放送 · 按评分排序',
                      load: (state) => state.bangumi.getCalendar(),
                    ),
                    const SizedBox(height: RankumiSpace.lg),
                    _BangumiStrip(
                      title: 'Bangumi 高分',
                      subtitle: '本周新番 · 按评分排序',
                      load: (state) => state.bangumi.getCalendarTopRated(),
                    ),
                    const SizedBox(height: 30),
                    _HomeSummary(
                      boardCount: app.boards.length,
                      itemCount: app.boards.fold<int>(
                        0,
                        (sum, board) => sum + board.items.length,
                      ),
                      onStats: () =>
                          BaseNavigator.push<void>(context, const StatsPage()),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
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
    await app.dismissHomeGuide();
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
    await app.dismissHomeGuide();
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
      await app.dismissHomeGuide();
      if (!context.mounted) return;
      await showMessage(context, title: '导入成功', message: '已导入 $count 张谱。');
    } catch (error) {
      if (!context.mounted) return;
      await showMessage(context, title: '导入失败', message: '$error');
    }
  }
}

class _BoardHeader extends StatelessWidget {
  const _BoardHeader({
    required this.app,
    required this.shown,
    required this.wide,
  });

  final AppState app;
  final int shown;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final count = shown == app.boards.length
        ? '${app.boards.length} 张'
        : '$shown / ${app.boards.length} 张';
    final menu = PopupAnchor(
      targetBuilder: (open) => IconButton(
        tooltip: '更多',
        icon: const GlyphIcon(Glyphs.more, size: 20),
        onPressed: open,
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          if (!wide)
            PopupMenuItem(
              label: '从片库选番建谱',
              glyph: AppGlyphs.importArrow,
              onPressed: () => HomeActions.import(context),
            ),
          PopupMenuItem(
            label: '导入 JSON / 备份',
            glyph: AppGlyphs.importArrow,
            onPressed: () => HomeActions.importJson(context),
          ),
          PopupMenuItem(
            label: '全部番剧',
            glyph: AppGlyphs.grid,
            onPressed: () =>
                BaseNavigator.push<void>(context, const AllItemsPage()),
          ),
          PopupMenuItem(
            label: '统计',
            glyph: AppGlyphs.compare,
            onPressed: () =>
                BaseNavigator.push<void>(context, const StatsPage()),
          ),
        ],
      ),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '我的番谱',
                style: AppTextStyle.title2.of(context, emphasized: true),
              ),
              const Spacer(),
              Text(
                count,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => HomeActions.import(context),
                icon: const GlyphIcon(AppGlyphs.importArrow, size: 16),
                label: const Text('选番'),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () => HomeActions.create(context),
                icon: const GlyphIcon(AppGlyphs.add, size: 16),
                label: const Text('新建'),
              ),
              const Spacer(),
              menu,
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Text('我的番谱', style: AppTextStyle.title2.of(context, emphasized: true)),
        const SizedBox(width: 7),
        Text(
          count,
          style: AppTextStyle.caption1
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const Spacer(),
        OutlinedButton.icon(
          onPressed: () => HomeActions.import(context),
          icon: const GlyphIcon(AppGlyphs.importArrow, size: 16),
          label: const Text('选番建谱'),
        ),
        const SizedBox(width: 6),
        FilledButton.icon(
          onPressed: () => HomeActions.create(context),
          icon: const GlyphIcon(AppGlyphs.add, size: 16),
          label: const Text('新建'),
        ),
        menu,
      ],
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.board, required this.onOpen});

  final Board board;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final first = board.items.isEmpty ? null : board.items.first;
    final avg = board.averageRate;
    return PressRegion(
      onTap: onOpen,
      shape: AppShape.sm,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.sm,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 46,
                  height: 64,
                  child: first == null
                      ? CoverPlaceholder(title: board.title)
                      : _CoverThumb(ref: first.ref),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '最近编辑',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${board.mode.label} ${board.items.length} 部'
                      '${avg == null ? '' : ' ${avg.toStringAsFixed(1)} 分'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({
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
    final updated = DateFormat('M月d日 HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(board.updatedAt));
    final meta =
        '${board.mode.label} ${board.items.length} 部'
        '${avg == null ? '' : ' ${avg.toStringAsFixed(1)} 分'} $updated';
    return PressRegion(
      onTap: onOpen,
      shape: AppShape.sm,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: GlyphIcon(
                    switch (board.mode) {
                      BoardMode.tier => AppGlyphs.grid,
                      BoardMode.rank => AppGlyphs.list,
                      BoardMode.score => AppGlyphs.star,
                      BoardMode.duel => AppGlyphs.compare,
                    },
                    size: 18,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        board.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        board.subtitle.isEmpty
                            ? meta
                            : '${board.subtitle} · $meta',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                PopupAnchor(
                  targetBuilder: (open) => IconButton(
                    tooltip: '番谱操作',
                    icon: const GlyphIcon(Glyphs.more, size: 19),
                    onPressed: open,
                  ),
                  popupBuilder: (_) => PopupMenu(
                    items: [
                      PopupMenuItem(
                        label: '编辑谱名',
                        glyph: AppGlyphs.edit,
                        onPressed: onRename,
                      ),
                      PopupMenuItem(
                        label: '复制这张谱',
                        glyph: Glyphs.copy,
                        onPressed: onDuplicate,
                      ),
                      PopupMenuItem(
                        label: '移到回收站',
                        glyph: AppGlyphs.trash,
                        danger: true,
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: scheme.outlineVariant),
        ],
      ),
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({required this.onCreate, required this.onImport});

  final VoidCallback onCreate;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 44, 4, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '把喜欢的番，排成你的谱。',
            style: AppTextStyle.title2.of(context, emphasized: true),
          ),
          const SizedBox(height: 8),
          Text(
            '新建空谱，或从 Bangumi 收藏和 B 站追番开始。',
            style: AppTextStyle.body
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant, height: 1.45),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: onCreate,
                icon: const GlyphIcon(AppGlyphs.add, size: 17),
                label: const Text('新建空谱'),
              ),
              OutlinedButton.icon(
                onPressed: onImport,
                icon: const GlyphIcon(AppGlyphs.importArrow, size: 17),
                label: const Text('从片库选番'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeSummary extends StatelessWidget {
  const _HomeSummary({
    required this.boardCount,
    required this.itemCount,
    required this.onStats,
  });

  final int boardCount;
  final int itemCount;
  final VoidCallback onStats;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            '$boardCount 张谱 · $itemCount 部番',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: onStats,
          icon: const GlyphIcon(AppGlyphs.compare, size: 16),
          label: const Text('统计'),
        ),
      ],
    );
  }
}

class _BangumiStrip extends StatefulWidget {
  const _BangumiStrip({
    required this.title,
    required this.subtitle,
    required this.load,
  });

  final String title;
  final String subtitle;
  final Future<List<AnimeRef>> Function(AppState app) load;

  @override
  State<_BangumiStrip> createState() => _BangumiStripState();
}

class _BangumiStripState extends State<_BangumiStrip> {
  List<AnimeRef> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.load(context.read<AppState>());
      if (!mounted) return;
      setState(() => _items = items);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.title,
                style: AppTextStyle.title3.of(context, emphasized: true),
              ),
            ),
            const SizedBox(width: RankumiSpace.sm),
            Expanded(
              child: Text(
                widget.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: RankumiSpace.sm),
        if (_loading)
          const SizedBox(
            height: 72,
            child: Center(
              child: SizedBox(width: 180, child: LinearProgressIndicator()),
            ),
          )
        else if (_error != null)
          _status(_error!, offline: true)
        else if (_items.isEmpty)
          _status('暂时没有可展示的数据。联网后可以刷新 Bangumi 榜单。')
        else
          SizedBox(
            height: 218,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: RankumiSpace.md),
              itemBuilder: (context, index) {
                final ref = _items[index];
                return PosterCard(
                  ref: ref,
                  width: 112,
                  onTap: ref.bangumiId == null
                      ? null
                      : () => BaseNavigator.push<void>(
                          context,
                          SubjectDetailPage(
                            subjectId: ref.bangumiId!,
                            initialTitle: ref.displayTitle,
                          ),
                        ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _status(String message, {bool offline = false}) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.md,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: RankumiSpace.md,
          vertical: RankumiSpace.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                offline ? 'Bangumi 榜单暂时无法加载。$message' : message,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: RankumiSpace.sm),
            TextButton(
              onPressed: _loading ? null : _load,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverThumb extends StatefulWidget {
  const _CoverThumb({required this.ref});

  final AnimeRef ref;

  @override
  State<_CoverThumb> createState() => _CoverThumbState();
}

class _CoverThumbState extends State<_CoverThumb> {
  late final Key _visibilityKey = UniqueKey();
  bool _visible = false;

  @override
  void didUpdateWidget(covariant _CoverThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ref.coverUrl != widget.ref.coverUrl ||
        oldWidget.ref.localCover != widget.ref.localCover) {
      _visible = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = widget.ref;
    final placeholder = CoverPlaceholder(title: ref.displayTitle);
    final hasLocal = ref.hasLocalCover;
    final url = ref.coverUrl;
    if (!hasLocal && (url == null || url.isEmpty)) return placeholder;
    // 本地照片读盘即可，不必等滚进视口；网络封面仍按可见性懒加载。
    if (hasLocal) {
      return CoverImage(
        ref: ref,
        cacheWidth: 240,
        placeholder: placeholder,
        fadeInDuration: const Duration(milliseconds: 120),
      );
    }
    return VisibilityDetector(
      key: _visibilityKey,
      onVisibilityChanged: (info) {
        if (!_visible && info.visibleFraction > 0 && mounted) {
          setState(() => _visible = true);
        }
      },
      child: _visible
          ? CoverImage(
              ref: ref,
              cacheWidth: 240,
              placeholder: placeholder,
              fadeInDuration: const Duration(milliseconds: 120),
            )
          : placeholder,
    );
  }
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
