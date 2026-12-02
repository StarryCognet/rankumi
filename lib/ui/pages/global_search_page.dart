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

/// 全局搜索：同时搜「我的谱」和所有谱里的番剧。
class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key});

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  final _search = TextEditingController();
  final _searchDebounce = Debouncer();

  @override
  void dispose() {
    _search.dispose();
    _searchDebounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final query = _search.text.trim().toLowerCase();
    final boards = query.isEmpty
        ? app.boards.take(5).toList()
        : app.boards
              .where(
                (board) =>
                    board.title.toLowerCase().contains(query) ||
                    board.subtitle.toLowerCase().contains(query),
              )
              .toList();
    final items = <_ItemHit>[];
    if (query.isNotEmpty) {
      final seen = <String>{};
      for (final board in app.boards) {
        for (final item in board.items) {
          final titles = <String>[
            item.ref.displayTitle,
            item.ref.title,
            if (item.ref.titleCn != null) item.ref.titleCn!,
            ...item.ref.aliases,
          ];
          if (!titles.any((title) => title.toLowerCase().contains(query))) {
            continue;
          }
          final key = '${board.id}|${item.ref.key}';
          if (!seen.add(key)) continue;
          items.add(_ItemHit(ref: item.ref, board: board));
        }
      }
      items.sort(
        (a, b) => a.ref.displayTitle.compareTo(b.ref.displayTitle),
      );
    }
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('搜索'),
        ),
      ),
      body: Column(
        children: [
          SizedBox(height: context.contentTopPadding),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: SearchField(
              controller: _search,
              autofocus: true,
              hintText: '搜索谱名或番名（Ctrl/⌘ + K）',
              onChanged: (_) => _searchDebounce.run(() {
                if (mounted) setState(() {});
              }),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                context.bottomInset + 24,
              ),
              children: [
                if (query.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '最近打开的谱',
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (boards.isNotEmpty) ...[
                  Text(
                    query.isEmpty ? '我的谱' : '匹配的谱（${boards.length}）',
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final board in boards)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _BoardHitRow(
                        board: board,
                        onTap: () => BaseNavigator.push<void>(
                          context,
                          EditorPage(board: board),
                        ),
                      ),
                    ),
                ],
                if (query.isEmpty && boards.isEmpty)
                  NullStatus(
                    label: '还没有谱',
                    description: '先新建或导入一张谱。',
                    illustration: Illustration.search,
                  )
                else if (query.isEmpty && boards.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '输入番名或谱名开始搜索。',
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (query.isNotEmpty && items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    '匹配的番剧（${items.length}）',
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final hit in items.take(60))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _ItemHitRow(
                        hit: hit,
                        onTap: () => BaseNavigator.push<void>(
                          context,
                          EditorPage(board: hit.board),
                        ),
                      ),
                    ),
                ],
                if (query.isNotEmpty && boards.isEmpty && items.isEmpty)
                  NullStatus(
                    label: '没有找到',
                    description: '换个关键词试试。',
                    illustration: Illustration.search,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemHit {
  const _ItemHit({required this.ref, required this.board});

  final AnimeRef ref;
  final Board board;
}

class _BoardHitRow extends StatelessWidget {
  const _BoardHitRow({required this.board, required this.onTap});

  final Board board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.md,
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          child: Row(
            children: [
              const GlyphIcon(AppGlyphs.list, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  board.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(context),
                ),
              ),
              Text(
                '${board.mode.label} · ${board.items.length} 部',
                style: AppTextStyle.caption1.of(context).copyWith(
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

class _ItemHitRow extends StatelessWidget {
  const _ItemHitRow({required this.hit, required this.onTap});

  final _ItemHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.md,
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 34,
                  height: 48,
                  child: _Thumb(ref: hit.ref),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hit.ref.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.subheadline.of(context),
                    ),
                    Text(
                      '在《${hit.board.title}》',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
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
      imageUrl: coverUrlForWidth(url, 100),
      fit: BoxFit.cover,
      memCacheWidth: 100,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}
