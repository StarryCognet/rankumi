import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../export/export_service.dart';
import '../glyphs.dart';
import '../widgets/poster_card.dart';
import 'all_items_page.dart';
import 'bangumi/bangumi_home_page.dart';
import 'bangumi/subject_detail_page.dart';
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
  bool _showAllBoards = false;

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
    final latest = app.boards.isEmpty ? null : app.boards.first;
    final showGuide =
        !app.homeGuideDismissed && app.boards.length <= 1;
    final displayedBoards =
        query.isEmpty && !_showAllBoards && visibleBoards.length > 12
        ? visibleBoards.take(12).toList()
        : visibleBoards;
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final columns = constraints.maxWidth >= 1000
                    ? 3
                    : (constraints.maxWidth >= 680 ? 2 : 1);
                const gap = 12.0;
                final cardWidth =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 「我的谱」放在最上面：首页第一眼应该是谱，而不是引导或统计。
                    _BoardHeader(
                      app: app,
                      shown: visibleBoards.length,
                      wide: wide,
                    ),
                    if (latest != null) ...[
                      const SizedBox(height: 10),
                      _ContinueCard(
                        board: latest,
                        onOpen: () => BaseNavigator.push<void>(
                          context,
                          EditorPage(board: latest),
                        ),
                      ),
                    ],
                    if (app.boards.length > 3) ...[
                      const SizedBox(height: 8),
                      SearchField(
                        controller: _query,
                        hintText: '搜索我的谱',
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const SizedBox(height: 10),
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final board in displayedBoards)
                                SizedBox(
                                  width: cardWidth,
                                  child: _BoardCard(
                                    board: board,
                                    onOpen: () => BaseNavigator.push<void>(
                                      context,
                                      EditorPage(board: board),
                                    ),
                                    onRename: () =>
                                        _renameBoard(context, board),
                                    onDuplicate: () =>
                                        app.duplicateBoard(board),
                                    onDelete: () =>
                                        _deleteBoard(context, board),
                                  ),
                                ),
                            ],
                          ),
                          if (displayedBoards.length < visibleBoards.length)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => setState(
                                  () => _showAllBoards = true,
                                ),
                                child: Text(
                                  '显示全部 ${visibleBoards.length} 张谱',
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (showGuide) ...[
                      const SizedBox(height: 16),
                      _OnboardingCard(
                        app: app,
                        onOpenSettings: widget.onOpenSettings,
                        onDismiss: app.dismissHomeGuide,
                      ),
                    ],
                    const SizedBox(height: 26),
                    _SeasonStrip(
                      title: '今日新番',
                      subtitle: 'Bangumi · 按评分',
                      load: (app) => app.bangumi.getCalendar(),
                    ),
                    const SizedBox(height: 22),
                    _SeasonStrip(
                      title: 'Bangumi 高分',
                      subtitle: '本周新番 · 按评分',
                      load: (app) => app.bangumi.getCalendarTopRated(),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      '统计与工具',
                      style: AppTextStyle.title3.of(context, emphasized: true),
                    ),
                    const SizedBox(height: 10),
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
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _InsightCard(
                              onTap: () => BaseNavigator.push<void>(
                                context,
                                const StatsPage(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _BangumiModuleCard(
                              loggedIn: app.isLoggedIn,
                              userName: app.displayUser,
                              onTap: () => BaseNavigator.push<void>(
                                context,
                                const BangumiHomePage(),
                              ),
                            ),
                          ),
                        ],
                      )
                    else ...[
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
                    ],
                    if (!app.isLoggedIn) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: widget.onOpenSettings,
                          icon: const GlyphIcon(AppGlyphs.person, size: 16),
                          label: Text(
                            '未登录也能用 · 登录只为导入私密收藏',
                            style: AppTextStyle.caption1.of(context).copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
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
        ? '${app.boards.length}'
        : '$shown / ${app.boards.length}';
    return Row(
      children: [
        Text(
          '我的谱',
          style: AppTextStyle.title3.of(context, emphasized: true),
        ),
        const SizedBox(width: 8),
        Text(
          count,
          style: AppTextStyle.caption1.of(context).copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        if (wide) ...[
          OutlinedButton.icon(
            onPressed: () => HomeActions.import(context),
            icon: const GlyphIcon(AppGlyphs.importArrow, size: 16),
            label: const Text('导入'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => HomeActions.create(context),
            icon: const GlyphIcon(AppGlyphs.add, size: 16),
            label: const Text('新建'),
          ),
        ] else
          FilledButton(
            onPressed: () => HomeActions.create(context),
            child: const Text('新建'),
          ),
        PopupAnchor(
          targetBuilder: (open) => IconButton(
            tooltip: '更多',
            icon: const GlyphIcon(Glyphs.more, size: 20),
            onPressed: open,
          ),
          popupBuilder: (_) => PopupMenu(
            items: [
              if (!wide)
                PopupMenuItem(
                  label: '从 Bangumi / B 站导入',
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
                onPressed: () => BaseNavigator.push<void>(
                  context,
                  const AllItemsPage(),
                ),
              ),
              PopupMenuItem(
                label: '数据洞察',
                glyph: AppGlyphs.compare,
                onPressed: () => BaseNavigator.push<void>(
                  context,
                  const StatsPage(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.app,
    required this.onOpenSettings,
    required this.onDismiss,
  });

  final AppState app;
  final VoidCallback onOpenSettings;
  final Future<void> Function() onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.xl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '三步做出一张谱',
                    style: AppTextStyle.title2.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => onDismiss(),
                  child: const Text('知道了'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '导入收藏 → 选一种排法 → 导出分享。未登录也能用。',
              style: AppTextStyle.callout.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            const _StepRow(
              index: '1',
              title: '导入或添加番剧',
              subtitle: '从 Bangumi 收藏、B 站追番，或直接搜索。',
            ),
            const SizedBox(height: 8),
            const _StepRow(
              index: '2',
              title: '选一种排法',
              subtitle: '分级、数字、评分、两两对决，随时切换。',
            ),
            const SizedBox(height: 8),
            const _StepRow(
              index: '3',
              title: '导出分享',
              subtitle: 'PNG 长图、JSON 备份，多模式一次导出。',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    await onDismiss();
                    if (context.mounted) await HomeActions.import(context);
                  },
                  icon: const GlyphIcon(AppGlyphs.importArrow, size: 17),
                  label: const Text('从 Bangumi 导入'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await onDismiss();
                    if (context.mounted) await HomeActions.create(context);
                  },
                  icon: const GlyphIcon(AppGlyphs.add, size: 17),
                  label: const Text('新建谱'),
                ),
                TextButton(
                  onPressed: () async {
                    await onDismiss();
                    if (context.mounted) await HomeActions.importJson(context);
                  },
                  child: const Text('导入 JSON'),
                ),
              ],
            ),
            if (!app.isLoggedIn) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onOpenSettings,
                child: Text(
                  '登录 Bangumi（只为导入私密收藏）',
                  style: AppTextStyle.caption1.of(context).copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.title,
    required this.subtitle,
  });

  final String index;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Text(
            index,
            style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
              Text(
                subtitle,
                style: AppTextStyle.caption1.of(context).copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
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
      shape: AppShape.xl,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.xl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 54,
                  height: 76,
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
                      '继续编辑',
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${board.mode.label} · ${board.items.length} 部'
                      '${avg == null ? '' : ' · ${avg.toStringAsFixed(1)} 分'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onOpen,
                child: const Text('打开'),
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
    final updated = DateFormat('MM-dd HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(board.updatedAt));
    final meta = '${board.mode.label} · ${board.items.length} 部'
        '${avg == null ? '' : ' · ${avg.toStringAsFixed(1)} 分'} · $updated';
    return PressRegion(
      onTap: onOpen,
      shape: AppShape.lg,
      child: Surface(
        color: SurfaceLevel.card.colorOf(scheme),
        shape: AppShape.lg,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 96,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _BoardMosaic(board: board),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        board.mode.label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0x99000000),
                        shape: BoxShape.circle,
                      ),
                      child: PopupAnchor(
                        targetBuilder: (open) => IconButton(
                          tooltip: '更多',
                          padding: EdgeInsets.zero,
                          icon: const GlyphIcon(
                            Glyphs.more,
                            size: 18,
                            color: Color(0xFFFFFFFF),
                          ),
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
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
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
                    style: AppTextStyle.caption1.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoardMosaic extends StatelessWidget {
  const _BoardMosaic({required this.board});

  final Board board;

  @override
  Widget build(BuildContext context) {
    final items = board.items.take(3).toList();
    if (items.isEmpty) {
      return CoverPlaceholder(title: board.title);
    }
    return Row(
      children: [
        for (final item in items)
          Expanded(child: _CoverThumb(ref: item.ref)),
        if (items.length < 3)
          for (var i = items.length; i < 3; i++)
            const Expanded(child: CoverPlaceholder(title: '番')),
      ],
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
    if (oldWidget.ref.coverUrl != widget.ref.coverUrl) _visible = false;
  }

  @override
  Widget build(BuildContext context) {
    final ref = widget.ref;
    final placeholder = CoverPlaceholder(title: ref.displayTitle);
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) return placeholder;
    return VisibilityDetector(
      key: _visibilityKey,
      onVisibilityChanged: (info) {
        if (!_visible && info.visibleFraction > 0 && mounted) {
          setState(() => _visible = true);
        }
      },
      child: _visible
          ? CachedNetworkImage(
              cacheManager: rankumiCacheManager,
              imageUrl: coverUrlForWidth(url, 240),
              fit: BoxFit.cover,
              memCacheWidth: 240,
              httpHeaders: const {
                'User-Agent': kUserAgent,
                'Referer': kBilibiliReferer,
              },
              fadeInDuration: const Duration(milliseconds: 120),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            )
          : placeholder,
    );
  }
}

/// 首页的番剧封面区：从 Bangumi `/calendar` 取今日新番，按评分排序。
/// 加载失败或没有数据时整块隐藏，不给首页增加错误噪声。
class _SeasonStrip extends StatefulWidget {
  const _SeasonStrip({
    required this.title,
    required this.subtitle,
    required this.load,
  });

  final String title;
  final String subtitle;
  final Future<List<AnimeRef>> Function(AppState app) load;

  @override
  State<_SeasonStrip> createState() => _SeasonStripState();
}

class _SeasonStripState extends State<_SeasonStrip> {
  List<AnimeRef> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      final items = await widget.load(app);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _items.isEmpty) return const SizedBox.shrink();
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              widget.title,
              style: AppTextStyle.title3.of(context, emphasized: true),
            ),
            const SizedBox(width: 8),
            Text(
              widget.subtitle,
              style: AppTextStyle.caption1.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) => _SeasonCard(ref: _items[index]),
          ),
        ),
      ],
    );
  }
}

class _SeasonCard extends StatelessWidget {
  const _SeasonCard({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final score = ref.bangumiScore;
    final subjectId = ref.bangumiId;
    return SizedBox(
      width: 92,
      child: PressRegion(
        onTap: subjectId == null
            ? null
            : () => BaseNavigator.push<void>(
                context,
                SubjectDetailPage(
                  subjectId: subjectId,
                  initialTitle: ref.displayTitle,
                ),
              ),
        shape: AppShape.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 92,
                height: 130,
                child: _CoverThumb(ref: ref),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              ref.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(height: 1.25, color: scheme.onSurface),
            ),
            if (score != null && score > 0) ...[
              const SizedBox(height: 2),
              Text(
                '${score.toStringAsFixed(1)} 分',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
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
