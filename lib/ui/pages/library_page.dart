import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../data/cover_cache.dart';
import '../../core/errors.dart';
import '../../data/models/anime_ref.dart';
import '../../data/sources/bangumi_web_session.dart';
import '../../state/app_state.dart';
import '../glyphs.dart';
import '../widgets/poster_card.dart';
import 'settings_page.dart';

/// 选番页：Bangumi 收藏、B 站番剧索引、Bangumi 搜索三个入口，
/// 多选后通过 `Navigator.pop` 返回 `List<AnimeRef>`。
class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    this.existingKeys = const {},
    this.initialTab = 0,
  });

  /// 已在谱里的去重键（`bgm:id` / `bili:id` / `title:标题`）。
  final Set<String> existingKeys;

  /// 0 = Bangumi 收藏、1 = B 站、2 = 搜索。
  final int initialTab;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _selected = <String, AnimeRef>{};
  final _username = TextEditingController();
  final _collectionFilter = TextEditingController();
  final _biliFilter = TextEditingController();
  final _search = TextEditingController();

  int _tab = 0;
  int _statusIndex = 2; // 0 全部、1 想看、2 看过、3 在看、4 搁置、5 抛弃

  List<AnimeRef> _collectionItems = [];
  bool _collectionLoading = false;
  bool _collectionLoaded = false;
  String? _collectionError;
  String? _collectionProgress;

  List<AnimeRef> _biliItems = [];
  bool _biliLoading = false;
  int _biliPage = 0;
  bool _biliHasNext = false;
  String? _biliError;

  List<AnimeRef> _searchItems = [];
  bool _searchLoading = false;
  bool _searchDone = false;
  String? _searchError;

  static const _statusLabels = ['全部', '想看', '看过', '在看', '搁置', '抛弃'];
  static const _webStatuses = <String?>[
    null,
    BangumiWebStatus.wish,
    BangumiWebStatus.collect,
    BangumiWebStatus.doing,
    BangumiWebStatus.onHold,
    BangumiWebStatus.dropped,
  ];

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2).toInt();
    final app = context.read<AppState>();
    _username.text = app.webSession.username ?? app.username ?? '';
    if (app.webSession.isLoggedIn && _tab == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCollections();
      });
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _collectionFilter.dispose();
    _biliFilter.dispose();
    _search.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ 数据加载

  Future<void> _loadCollections({bool force = false}) async {
    final app = context.read<AppState>();
    final loggedIn = app.webSession.isLoggedIn;
    final username = _username.text.trim();
    if (!loggedIn && username.isEmpty) {
      setState(() => _collectionError = '先填一个 Bangumi 用户名，或先登录。');
      return;
    }
    final keepItems = force && _collectionItems.isNotEmpty;
    setState(() {
      _collectionLoading = true;
      _collectionError = null;
      _collectionProgress = null;
      if (!keepItems) {
        _collectionLoaded = false;
        _collectionItems = [];
      }
    });
    try {
      final List<AnimeRef> items;
      if (loggedIn) {
        items = await app.webSession.fetchCollections(
          status: _webStatuses[_statusIndex],
          force: force,
          onProgress: (loaded, current) {
            if (!mounted) return;
            final label = current == null
                ? ''
                : '（${BangumiWebStatus.labels[current] ?? ''}）';
            setState(() => _collectionProgress = '$loaded 部$label');
          },
        );
      } else {
        items = await app.bangumi.getAllCollections(
          username,
          type: _statusIndex == 0 ? null : _statusIndex,
          onProgress: (loaded, total) {
            if (!mounted) return;
            setState(() {
              _collectionProgress = total > 0 ? '$loaded / $total' : '$loaded';
            });
          },
        );
        if (username != app.username) await app.setUsername(username);
      }
      if (!mounted) return;
      setState(() {
        _collectionItems = items;
        _collectionLoaded = true;
      });
    } on AuthException catch (error) {
      if (mounted) setState(() => _collectionError = error.message);
    } on ApiException catch (error) {
      if (!mounted) return;
      final hint = error.statusCode == 401
          ? '\n私密收藏需要登录：点右上角「账号设置」用邮箱密码登录。'
          : '';
      setState(() => _collectionError = '${error.message}$hint');
    } catch (error) {
      if (mounted) setState(() => _collectionError = '加载收藏失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _collectionLoading = false;
          _collectionProgress = null;
        });
      }
    }
  }

  Future<void> _loadBili({bool next = false, bool force = false}) async {
    final app = context.read<AppState>();
    setState(() {
      _biliLoading = true;
      _biliError = null;
    });
    try {
      final page = next ? _biliPage + 1 : 1;
      final result = await app.bilibili.fetchIndexPage(
        page: page,
        pageSize: 24,
        forceRefresh: force,
      );
      if (!mounted) return;
      setState(() {
        if (!next) {
          _biliItems = result.items;
        } else {
          final seen = {
            for (final ref in _biliItems)
              if (ref.bilibiliSeasonId != null) ref.bilibiliSeasonId!,
          };
          _biliItems = [
            ..._biliItems,
            for (final ref in result.items)
              if (ref.bilibiliSeasonId == null ||
                  !seen.contains(ref.bilibiliSeasonId))
                ref,
          ];
        }
        _biliPage = page;
        _biliHasNext = result.hasNext;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _biliError = error.message);
    } catch (error) {
      if (mounted) setState(() => _biliError = 'B 站索引加载失败：$error');
    } finally {
      if (mounted) setState(() => _biliLoading = false);
    }
  }

  Future<void> _searchBangumi() async {
    final keyword = _search.text.trim();
    if (keyword.isEmpty) return;
    final app = context.read<AppState>();
    setState(() {
      _searchLoading = true;
      _searchDone = true;
      _searchError = null;
      _searchItems = [];
    });
    try {
      final items = await app.bangumi.search(keyword, limit: 40);
      if (mounted) setState(() => _searchItems = items);
    } on ApiException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } catch (error) {
      if (mounted) setState(() => _searchError = '搜索失败：$error');
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  Future<void> _openSettings() async {
    await BaseNavigator.push<void>(context, const SettingsPage());
    if (!mounted) return;
    setState(() {});
    final app = context.read<AppState>();
    if (app.webSession.isLoggedIn) {
      _username.text = app.webSession.username ?? _username.text;
      await _loadCollections();
    }
  }

  // ------------------------------------------------------------ 选择逻辑

  static String _selectionKey(AnimeRef ref) => ref.dedupeKeys.first;

  bool _exists(AnimeRef ref) =>
      ref.dedupeKeys.any(widget.existingKeys.contains);

  bool _isSelected(AnimeRef ref) => _selected.containsKey(_selectionKey(ref));

  void _toggle(AnimeRef ref) {
    if (_exists(ref)) return;
    final key = _selectionKey(ref);
    setState(() {
      if (_selected.containsKey(key)) {
        _selected.remove(key);
      } else {
        _selected[key] = ref;
      }
    });
  }

  void _selectAll(List<AnimeRef> items) {
    final fresh = items.where((ref) => !_exists(ref)).toList();
    if (fresh.isEmpty) return;
    final allSelected = fresh.every(
      (ref) => _selected.containsKey(_selectionKey(ref)),
    );
    setState(() {
      if (allSelected) {
        for (final ref in fresh) {
          _selected.remove(_selectionKey(ref));
        }
      } else {
        for (final ref in fresh) {
          _selected[_selectionKey(ref)] = ref;
        }
      }
    });
  }

  static List<AnimeRef> _filter(List<AnimeRef> items, String keyword) {
    final query = keyword.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items.where((ref) {
      final titles = [
        ref.displayTitle,
        ref.title,
        if (ref.titleCn != null) ref.titleCn!,
        ...ref.aliases,
      ];
      return titles.any((title) => title.toLowerCase().contains(query));
    }).toList();
  }

  void _setStatus(int index) {
    if (_statusIndex == index) return;
    setState(() => _statusIndex = index);
    final app = context.read<AppState>();
    if (app.webSession.isLoggedIn || _username.text.trim().isNotEmpty) {
      _loadCollections();
    }
  }

  // ------------------------------------------------------------ 页面

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('添加番剧'),
          actions: [
            IconButton(
              tooltip: '账号设置',
              icon: const GlyphIcon(AppGlyphs.person),
              onPressed: _openSettings,
            ),
          ],
        ),
      ),
      foot: _selected.isEmpty
          ? null
          : Surface(
              color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  10,
                  20,
                  10 + context.bottomInset,
                ),
                child: Row(
                  children: [
                    Text(
                      '已选 ${_selected.length} 部',
                      style: AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(_selected.clear),
                      child: const Text('清空'),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () =>
                          Navigator.of(context).pop(_selected.values.toList()),
                      icon: const GlyphIcon(AppGlyphs.add, size: 17),
                      label: const Text('加入谱'),
                    ),
                  ],
                ),
              ),
            ),
      body: Column(
        children: [
          SizedBox(height: context.contentTopPadding),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedControl<int>(
              segments: const [(0, 'Bangumi 收藏'), (1, 'B 站番剧'), (2, '搜索')],
              value: _tab,
              onChanged: (value) => setState(() => _tab = value),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => _collectionsTab(app),
              1 => _biliTab(),
              _ => _searchTab(),
            },
          ),
        ],
      ),
    );
  }

  Widget _collectionsTab(AppState app) {
    final scheme = context.colorScheme;
    final loggedIn = app.webSession.isLoggedIn;
    final visible = _filter(_collectionItems, _collectionFilter.text);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(
            children: [
              if (loggedIn)
                Row(
                  children: [
                    const GlyphIcon(
                      Glyphs.check,
                      size: 16,
                      color: Color(0xFF34C759),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '已登录：${app.webSession.username ?? app.displayUser}',
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    TextButton(
                      onPressed: _openSettings,
                      child: const Text('账号设置'),
                    ),
                  ],
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _username,
                        decoration: const InputDecoration(
                          hintText: 'Bangumi 用户名，例如 sai',
                        ),
                        onSubmitted: (_) => _loadCollections(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _openSettings,
                      child: const Text('登录'),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '未登录也能用：公开收藏按用户名读取；登录后可导入私密收藏。',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < _statusLabels.length; i++)
                      Chip(
                        label: _statusLabels[i],
                        selected: _statusIndex == i,
                        onPressed: () => _setStatus(i),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SearchField(
                      controller: _collectionFilter,
                      hintText: '在已加载的收藏里过滤标题',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: visible.isEmpty
                        ? null
                        : () => _selectAll(visible),
                    child: const Text('全选'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: _collectionLoading
                        ? null
                        : () => _loadCollections(force: true),
                    child: Text(_collectionLoading ? '加载中…' : '加载收藏'),
                  ),
                ],
              ),
              if (_collectionLoading && _collectionProgress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '已加载 $_collectionProgress',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
        if (_collectionLoading && _collectionItems.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        if (_collectionError != null)
          _ErrorBox(
            message: _collectionError!,
            onRetry: () => _loadCollections(force: true),
            onLogin: app.webSession.isLoggedIn ? null : _openSettings,
          ),
        Expanded(
          child: _collectionLoading && _collectionItems.isEmpty
              ? _Loading(text: '正在拉取 Bangumi 收藏…')
              : !_collectionLoaded
              ? NullStatus(
                  label: '从 Bangumi 收藏导入',
                  description:
                      '填用户名后点「加载收藏」。公开收藏不需要登录；'
                      '私密收藏要先登录。',
                  illustration: Illustration.search,
                  action: FilledButton(
                    onPressed: _loadCollections,
                    child: const Text('加载收藏'),
                  ),
                )
              : visible.isEmpty
              ? NullStatus(
                  label: _collectionItems.isEmpty ? '这个账号没有动画收藏' : '没有匹配的标题',
                  description: _collectionItems.isEmpty
                      ? '换个状态筛选，或去「搜索」里手动添加。'
                      : '清空过滤词试试。',
                  illustration: Illustration.search,
                )
              : _grid(
                  visible,
                  footer: _countFooter(
                    '共 ${_collectionItems.length} 部'
                    '${visible.length == _collectionItems.length ? '' : '，匹配 ${visible.length} 部'}',
                  ),
                ),
        ),
      ],
    );
  }

  Widget _biliTab() {
    final scheme = context.colorScheme;
    final visible = _filter(_biliItems, _biliFilter.text);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SearchField(
                      controller: _biliFilter,
                      hintText: '在已加载的番剧里过滤标题',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: visible.isEmpty
                        ? null
                        : () => _selectAll(visible),
                    child: const Text('全选'),
                  ),
                  const SizedBox(width: 4),
                  TonalButton(
                    glyph: AppGlyphs.refresh,
                    label: _biliItems.isEmpty ? '加载索引' : '重新加载',
                    onPressed: _biliLoading
                        ? null
                        : () => _loadBili(force: true),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlyphIcon(
                    AppGlyphs.star,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'B 站索引接口已不支持按年份/地区筛选，这里先加载榜单再本地过滤，每次 24 部。',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_biliError != null)
          _ErrorBox(message: _biliError!, onRetry: () => _loadBili()),
        Expanded(
          child: _biliLoading && _biliItems.isEmpty
              ? _Loading(text: '正在加载 B 站番剧索引…')
              : _biliItems.isEmpty
              ? NullStatus(
                  label: 'B 站番剧索引',
                  description: '点「加载索引」浏览热门番剧，加载后可以本地过滤标题。',
                  illustration: Illustration.search,
                  action: FilledButton(
                    onPressed: () => _loadBili(),
                    child: const Text('加载索引'),
                  ),
                )
              : visible.isEmpty
              ? const NullStatus(
                  label: '没有匹配的标题',
                  description: '清空过滤词试试。',
                  illustration: Illustration.search,
                )
              : _grid(
                  visible,
                  footer: Row(
                    children: [
                      Text(
                        '已加载 ${_biliItems.length} 部',
                        style: AppTextStyle.caption2
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const Spacer(),
                      if (_biliHasNext)
                        OutlinedButton(
                          onPressed: _biliLoading
                              ? null
                              : () => _loadBili(next: true),
                          child: Text(_biliLoading ? '加载中…' : '加载更多'),
                        )
                      else
                        Text(
                          '没有更多了',
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _searchTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: SearchField(
                  controller: _search,
                  hintText: '输入番名，例如 星际牛仔',
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _searchBangumi,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searchLoading ? null : _searchBangumi,
                child: Text(_searchLoading ? '搜索中…' : '搜索'),
              ),
            ],
          ),
        ),
        if (_searchError != null)
          _ErrorBox(message: _searchError!, onRetry: _searchBangumi),
        Expanded(
          child: _searchLoading
              ? _Loading(text: '正在搜索 Bangumi…')
              : !_searchDone
              ? const NullStatus(
                  label: '直接搜番添加',
                  description: '搜到的条目不需要加载整个收藏，选中后一起加入谱。',
                  illustration: Illustration.search,
                )
              : _searchItems.isEmpty
              ? const NullStatus(
                  label: '没有搜到',
                  description: '换个关键词，或用日文原名再试一次。',
                  illustration: Illustration.search,
                )
              : _grid(
                  _searchItems,
                  footer: _countFooter('共找到 ${_searchItems.length} 部'),
                ),
        ),
      ],
    );
  }

  Widget _grid(List<AnimeRef> items, {Widget? footer}) {
    final scheme = context.colorScheme;
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              footer == null ? context.bottomInset + 24 : 8,
            ),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 168,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              childAspectRatio: 0.56,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final ref = items[index];
              return _LibraryCard(
                ref: ref,
                selected: _isSelected(ref),
                exists: _exists(ref),
                onTap: () => _toggle(ref),
              );
            },
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: DefaultTextStyle(
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
              child: footer,
            ),
          ),
      ],
    );
  }

  Widget _countFooter(String text) => Text(text);
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    required this.ref,
    required this.selected,
    required this.exists,
    required this.onTap,
  });

  final AnimeRef ref;
  final bool selected;
  final bool exists;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final score = ref.bangumiScore ?? ref.bilibiliScore;
    final source = switch (ref.source) {
      'bangumi' => 'Bangumi',
      'bilibili' => 'B站',
      _ => '手动',
    };
    return PressRegion(
      onTap: exists ? null : onTap,
      shape: AppShape.sm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _LibraryCover(ref: ref),
                  if (exists)
                    Container(
                      color: const Color(0x99000000),
                      alignment: Alignment.center,
                      child: const Text(
                        '已在谱里',
                        style: TextStyle(
                          color: Color(0xB3FFFFFF),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else ...[
                    if (selected)
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: scheme.primary, width: 2.5),
                          borderRadius: BorderRadius.circular(10),
                          color: scheme.primary.withValues(alpha: 0.12),
                        ),
                      ),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Checkbox(
                        isCircle: true,
                        value: selected,
                        onChanged: (_) => onTap(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            ref.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(
                  height: 1.25,
                  color: exists ? scheme.onSurfaceVariant : scheme.onSurface,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            score == null ? source : '$source · ${score.toStringAsFixed(1)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _LibraryCover extends StatelessWidget {
  const _LibraryCover({required this.ref});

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
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, this.onRetry, this.onLogin});

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Surface(
        color: scheme.error.withValues(alpha: 0.10),
        shape: AppShape.md,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlyphIcon(Glyphs.close, size: 16, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.error),
                ),
              ),
              if (onLogin != null)
                TextButton(onPressed: onLogin, child: const Text('去登录')),
              if (onRetry != null)
                TextButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 220, child: const LinearProgressIndicator()),
            const SizedBox(height: 12),
            Text(
              text,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
