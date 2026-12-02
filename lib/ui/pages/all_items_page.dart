import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../core/debouncer.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../glyphs.dart';
import '../widgets/poster_card.dart';
import 'editor_page.dart';

/// 全部番剧：把所有谱里的条目聚合去重，看「我有哪些番、分别在哪些谱里」。
///
/// 这是视图层聚合，不改变「每张谱自带条目」的存储模型。
class AllItemsPage extends StatefulWidget {
  const AllItemsPage({super.key});

  @override
  State<AllItemsPage> createState() => _AllItemsPageState();
}

class _AllItemsPageState extends State<AllItemsPage> {
  final _search = TextEditingController();
  final _searchDebounce = Debouncer();
  String _source = 'all';

  @override
  void dispose() {
    _search.dispose();
    _searchDebounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final entries = _aggregate(app);
    final query = _search.text.trim().toLowerCase();
    final visible = entries.where((entry) {
      if (_source != 'all' && entry.ref.source != _source) return false;
      if (query.isEmpty) return true;
      final titles = <String>[
        entry.ref.displayTitle,
        entry.ref.title,
        if (entry.ref.titleCn != null) entry.ref.titleCn!,
        ...entry.ref.aliases,
      ];
      return titles.any((title) => title.toLowerCase().contains(query));
    }).toList();
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text('全部番剧（${entries.length}）'),
        ),
      ),
      body: Column(
        children: [
          SizedBox(height: context.contentTopPadding),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Column(
              children: [
                SearchField(
                  controller: _search,
                  hintText: '搜索番名、原名或别名',
                  onChanged: (_) => _searchDebounce.run(() {
                    if (mounted) setState(() {});
                  }),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final item in const [
                        ('all', '全部'),
                        ('bangumi', 'Bangumi'),
                        ('bilibili', 'B 站'),
                        ('manual', '手动'),
                      ])
                        Chip(
                          label: item.$2,
                          selected: _source == item.$1,
                          onPressed: () => setState(() => _source = item.$1),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? NullStatus(
                    label: entries.isEmpty ? '还没有番剧' : '没有匹配的番剧',
                    description: entries.isEmpty
                        ? '先从 Bangumi 或 B 站导入一些番。'
                        : '换个关键词或来源试试。',
                    illustration: Illustration.search,
                  )
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      context.bottomInset + 24,
                    ),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final entry = visible[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _EntryRow(
                          entry: entry,
                          onTap: () => _showBoards(context, entry),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  List<_Entry> _aggregate(AppState app) {
    final map = <String, _Entry>{};
    for (final board in app.boards) {
      for (final item in board.items) {
        final key = item.ref.displayTitle.trim().toLowerCase();
        final existing = map[key];
        if (existing == null) {
          map[key] = _Entry(
            ref: item.ref,
            boards: [board],
            bestRate: item.effectiveRate,
            note: item.note,
          );
        } else {
          if (!existing.boards.any((b) => b.id == board.id)) {
            existing.boards.add(board);
          }
          if (item.effectiveRate > existing.bestRate) {
            existing.bestRate = item.effectiveRate;
          }
          existing.note ??= item.note;
        }
      }
    }
    final list = map.values.toList();
    list.sort((a, b) => b.bestRate.compareTo(a.bestRate));
    return list;
  }

  Future<void> _showBoards(BuildContext context, _Entry entry) async {
    await showFloatingDialog<void>(
      context: context,
      child: AlertDialog(
        title: entry.ref.displayTitle,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (entry.bestRate > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '我的最高分：${entry.bestRate}',
                    style: AppTextStyle.caption1.of(context),
                  ),
                ),
              for (final board in entry.boards)
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.list),
                  title: Text(board.title),
                  subtitle: Text(
                    '${board.mode.label} · ${board.items.length} 部',
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    BaseNavigator.push<void>(context, EditorPage(board: board));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry {
  _Entry({
    required this.ref,
    required this.boards,
    required this.bestRate,
    this.note,
  });

  final AnimeRef ref;
  final List<Board> boards;
  int bestRate;
  String? note;
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.onTap});

  final _Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final ref = entry.ref;
    final source = switch (ref.source) {
      'bangumi' => 'Bangumi',
      'bilibili' => 'B 站',
      _ => '手动',
    };
    final meta = <String>[
      source,
      if (entry.bestRate > 0) '我 ${entry.bestRate} 分',
      if (ref.bangumiScore != null)
        'BGM ${ref.bangumiScore!.toStringAsFixed(1)}',
      if (entry.boards.length > 1) '在 ${entry.boards.length} 张谱',
      if (entry.note != null) '有短评',
    ].join(' · ');
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.md,
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: SizedBox(
                  width: 40,
                  height: 56,
                  child: _Thumb(ref: ref),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ref.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) {
      return CoverPlaceholder(title: ref.displayTitle);
    }
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: coverUrlForWidth(url, 120),
      fit: BoxFit.cover,
      memCacheWidth: 120,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}
