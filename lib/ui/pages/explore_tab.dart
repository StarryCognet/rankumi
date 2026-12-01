import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../state/app_state.dart';
import '../glyphs.dart';
import '../widgets/poster_card.dart';
import 'editor_page.dart';
import 'library_page.dart';

/// 「探索」Tab：收藏导入、B 站热门预览、搜索入口。
class ExploreTab extends StatefulWidget {
  const ExploreTab({super.key, required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
  List<AnimeRef> _preview = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview({bool force = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<AppState>().bilibili.fetchIndexPage(
        pageSize: 12,
        forceRefresh: force,
      );
      if (!mounted) return;
      setState(() => _preview = page.items);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '加载失败：$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openLibrary(int tab) async {
    final app = context.read<AppState>();
    final refs = await BaseNavigator.push<List<AnimeRef>>(
      context,
      LibraryPage(initialTab: tab),
    );
    if (refs == null || refs.isEmpty || !mounted) return;
    final board = await app.createBoard(
      mode: BoardMode.tier,
      title: '${app.username ?? '我的'}番谱',
    );
    if (!mounted) return;
    await BaseNavigator.push<void>(
      context,
      EditorPage(board: board, initialRefs: refs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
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
                Surface(
                  color: SurfaceLevel.card.colorOf(scheme),
                  shape: AppShape.xl,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '发现下一部',
                          style: AppTextStyle.title2.of(
                            context,
                            emphasized: true,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '从 Bangumi 和 B 站挑番，选中后直接生成一张新的谱。',
                          style: AppTextStyle.callout
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _openLibrary(0),
                              icon: const GlyphIcon(
                                AppGlyphs.importArrow,
                                size: 17,
                              ),
                              label: const Text('导入 Bangumi 收藏'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openLibrary(1),
                              icon: const GlyphIcon(AppGlyphs.play, size: 17),
                              label: const Text('浏览 B 站番剧'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: 'Bangumi 收藏',
                  subtitle: app.isLoggedIn
                      ? '已登录：${app.displayUser}，可导入私密收藏'
                      : '未登录也能按用户名读公开收藏；登录后可读私密收藏',
                  action: FilledButton(
                    onPressed: () => _openLibrary(0),
                    child: const Text('导入收藏'),
                  ),
                  child: Row(
                    children: [
                      GlyphIcon(
                        app.isLoggedIn ? Glyphs.check : AppGlyphs.person,
                        size: 16,
                        color: app.isLoggedIn
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          app.isLoggedIn ? '账号已连接' : '还没有登录 Bangumi',
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      if (!app.isLoggedIn)
                        TextButton(
                          onPressed: widget.onOpenSettings,
                          child: const Text('去登录'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: 'B 站热门',
                  subtitle: '按追番人数排序的当前热门番剧',
                  action: TextButton(
                    onPressed: () => _openLibrary(1),
                    child: const Text('查看全部'),
                  ),
                  child: SizedBox(height: 186, child: _buildPreview(context)),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: '搜索添加',
                  subtitle: '直接搜 Bangumi 条目，不需要先加载整个收藏',
                  action: TonalButton(
                    glyph: Glyphs.search,
                    label: '搜索',
                    onPressed: () => _openLibrary(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(BuildContext context) {
    final scheme = context.colorScheme;
    if (_loading && _preview.isEmpty) {
      return Center(
        child: SizedBox(
          width: 200,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
              Text(
                '正在加载 B 站热门…',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }
    if (_error != null && _preview.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.error),
            ),
            TextButton(
              onPressed: () => _loadPreview(force: true),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_preview.isEmpty) {
      return Center(
        child: Text(
          '暂时没有加载到内容',
          style: AppTextStyle.caption1
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: _preview.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) {
        final ref = _preview[index];
        return _PreviewCard(ref: ref, onTap: () => _openLibrary(1));
      },
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.ref, required this.onTap});

  final AnimeRef ref;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final score = ref.bilibiliScore;
    return SizedBox(
      width: 104,
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 104, child: _PreviewCover(ref: ref)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              ref.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(height: 1.25, color: scheme.onSurface),
            ),
            if (score != null)
              Text(
                'B站 ${score.toStringAsFixed(1)}',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewCover extends StatelessWidget {
  const _PreviewCover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) {
      return CoverPlaceholder(title: ref.displayTitle);
    }
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: 240,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    this.action,
    this.child,
  });

  final String title;
  final String subtitle;
  final Widget? action;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.lg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            if (child != null) ...[const SizedBox(height: 10), child!],
          ],
        ),
      ),
    );
  }
}
