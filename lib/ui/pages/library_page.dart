import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../data/models/anime_ref.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/poster_card.dart';
import 'settings_page.dart';

/// 选番页：Bangumi 收藏、B 站番剧索引、Bangumi 搜索三个入口，
/// 多选后通过 `Navigator.pop` 返回 `List<AnimeRef>`。
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.existingKeys = const {}});

  /// 已在谱里的去重键（`bgm:id` / `bili:id` / `title:标题`）。
  final Set<String> existingKeys;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _selected = <String, AnimeRef>{};

  final _username = TextEditingController();
  final _collectionFilter = TextEditingController();
  final _biliFilter = TextEditingController();
  final _search = TextEditingController();

  int? _collectionStatus;
  List<AnimeRef> _collectionItems = [];
  bool _collectionLoading = false;
  bool _collectionLoaded = false;
  bool _collectionNeedsLogin = false;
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

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    final app = context.read<AppState>();
    _username.text = app.username ?? '';
    if (_username.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCollections();
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _username.dispose();
    _collectionFilter.dispose();
    _biliFilter.dispose();
    _search.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ 数据加载

  Future<void> _loadCollections() async {
    final username = _username.text.trim();
    if (username.isEmpty) {
      setState(() => _collectionError = '先填一个 Bangumi 用户名。');
      return;
    }
    final app = context.read<AppState>();
    setState(() {
      _collectionLoading = true;
      _collectionLoaded = false;
      _collectionError = null;
      _collectionNeedsLogin = false;
      _collectionProgress = null;
      _collectionItems = [];
    });
    try {
      final items = await app.bangumi.getAllCollections(
        username,
        type: _collectionStatus,
        onProgress: (loaded, total) {
          if (!mounted) return;
          setState(() {
            _collectionProgress = total > 0 ? '$loaded / $total' : '$loaded';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _collectionItems = items;
        _collectionLoaded = true;
      });
      if (username != app.username) {
        await app.setUsername(username);
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      final needsLogin = error.statusCode == 401;
      final hint = needsLogin ? '\n私密收藏需要登录 Bangumi：点下面「去登录」走一遍 OAuth。' : '';
      setState(() {
        _collectionNeedsLogin = needsLogin;
        _collectionError = '${error.message}$hint';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _collectionError = '加载收藏失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _collectionLoading = false;
          _collectionProgress = null;
        });
      }
    }
  }

  Future<void> _loadBili({bool next = false}) async {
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
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const SettingsPage()));
    if (mounted) setState(() {});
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

  // ------------------------------------------------------------ 页面

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('添加番剧'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.coral,
          labelColor: AppColors.coral,
          unselectedLabelColor: dark ? AppColors.textMuted : Colors.black54,
          tabs: const [
            Tab(text: 'Bangumi 收藏'),
            Tab(text: 'B 站番剧'),
            Tab(text: 'Bangumi 搜索'),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _collectionsTab(context),
                _biliTab(context),
                _searchTab(context),
              ],
            ),
          ),
          _bottomBar(context),
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurface : Colors.white,
        border: Border(
          top: BorderSide(
            color: dark ? AppColors.inkLine : AppColors.paperLine,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Text(
              '已选 ${_selected.length} 部',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: dark ? AppColors.text : AppColors.textDark,
              ),
            ),
            if (_selected.isNotEmpty)
              TextButton(
                onPressed: () => setState(_selected.clear),
                child: const Text('清空'),
              ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(_selected.values.toList()),
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: const Text('加入谱'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Bangumi 收藏

  Widget _collectionsTab(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final visible = _filter(_collectionItems, _collectionFilter.text);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _username,
                      decoration: const InputDecoration(
                        labelText: 'Bangumi 用户名',
                        hintText: '例如 sai',
                        isDense: true,
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          size: 18,
                        ),
                      ),
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _loadCollections(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _collectionLoading ? null : _loadCollections,
                    child: Text(_collectionLoading ? '加载中…' : '加载收藏'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _StatusChip(
                      label: '全部',
                      selected: _collectionStatus == null,
                      onTap: () => _setStatus(null),
                    ),
                    for (final entry in kBangumiCollectionTypes.entries)
                      _StatusChip(
                        label: entry.value,
                        selected: _collectionStatus == entry.key,
                        onTap: () => _setStatus(entry.key),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _collectionFilter,
                      decoration: const InputDecoration(
                        hintText: '在已加载的收藏里过滤标题',
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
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
                ],
              ),
              if (_collectionLoading && _collectionProgress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '已加载 $_collectionProgress 部…',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: dark ? AppColors.textMuted : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (_collectionError != null)
          _ErrorBox(
            message: _collectionError!,
            onRetry: _loadCollections,
            onLogin: _collectionNeedsLogin ? _openSettings : null,
          ),
        Expanded(
          child: _collectionLoading && _collectionItems.isEmpty
              ? const _LoadingHint(text: '正在拉取 Bangumi 收藏…')
              : !_collectionLoaded
              ? _EmptyHint(
                  icon: Icons.cloud_download_outlined,
                  title: '从 Bangumi 收藏导入',
                  text:
                      '填用户名后点「加载收藏」。公开收藏不需要登录；'
                      '私密收藏要先在设置里完成 OAuth。',
                  action: _username.text.trim().isEmpty
                      ? null
                      : FilledButton.tonal(
                          onPressed: _loadCollections,
                          child: const Text('加载收藏'),
                        ),
                )
              : visible.isEmpty
              ? _EmptyHint(
                  icon: _collectionItems.isEmpty
                      ? Icons.inbox_outlined
                      : Icons.search_off_rounded,
                  title: _collectionItems.isEmpty ? '这个账号没有动画收藏' : '没有匹配的标题',
                  text: _collectionItems.isEmpty
                      ? '换个状态筛选，或在「Bangumi 搜索」里手动添加。'
                      : '清空过滤词试试。',
                )
              : _grid(
                  visible,
                  footer: _loadedCountFooter(
                    total: _collectionItems.length,
                    shown: visible.length,
                  ),
                ),
        ),
      ],
    );
  }

  void _setStatus(int? status) {
    if (_collectionStatus == status) return;
    setState(() => _collectionStatus = status);
    if (_username.text.trim().isNotEmpty) _loadCollections();
  }

  // ------------------------------------------------------------ B 站索引

  Widget _biliTab(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final visible = _filter(_biliItems, _biliFilter.text);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _biliFilter,
                      decoration: const InputDecoration(
                        hintText: '在已加载的番剧里过滤标题',
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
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
                  FilledButton.tonal(
                    onPressed: _biliLoading ? null : () => _loadBili(),
                    child: Text(_biliItems.isEmpty ? '加载索引' : '重新加载'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: dark ? AppColors.textMuted : Colors.black38,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'B 站索引接口已不支持按年份/地区筛选，这里先加载榜单再本地过滤，每次 24 部。',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: dark ? AppColors.textMuted : Colors.black38,
                      ),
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
              ? const _LoadingHint(text: '正在加载 B 站番剧索引…')
              : _biliItems.isEmpty
              ? _EmptyHint(
                  icon: Icons.live_tv_outlined,
                  title: 'B 站番剧索引',
                  text: '点「加载索引」浏览热门番剧，加载后可以本地过滤标题。',
                  action: FilledButton.tonal(
                    onPressed: () => _loadBili(),
                    child: const Text('加载索引'),
                  ),
                )
              : visible.isEmpty
              ? const _EmptyHint(
                  icon: Icons.search_off_rounded,
                  title: '没有匹配的标题',
                  text: '清空过滤词试试。',
                )
              : _grid(
                  visible,
                  footer: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Text(
                          '已加载 ${_biliItems.length} 部'
                          '${visible.length == _biliItems.length ? '' : '，匹配 ${visible.length} 部'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: dark ? AppColors.textMuted : Colors.black45,
                          ),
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
                            style: TextStyle(
                              fontSize: 11.5,
                              color: dark
                                  ? AppColors.textMuted
                                  : Colors.black38,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Bangumi 搜索

  Widget _searchTab(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: '输入番名，例如 星际牛仔',
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _searchBangumi(),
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
              ? const _LoadingHint(text: '正在搜索 Bangumi…')
              : !_searchDone
              ? _EmptyHint(
                  icon: Icons.manage_search_rounded,
                  title: '直接搜番添加',
                  text: '搜到的条目不需要加载整个收藏，选中后一起加入谱。',
                  action: _search.text.trim().isEmpty
                      ? null
                      : FilledButton.tonal(
                          onPressed: _searchBangumi,
                          child: const Text('搜索'),
                        ),
                )
              : _searchItems.isEmpty
              ? _EmptyHint(
                  icon: Icons.search_off_rounded,
                  title: '没有搜到',
                  text: '换个关键词，或用日文原名再试一次。',
                )
              : _grid(
                  _searchItems,
                  footer: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      '共找到 ${_searchItems.length} 部',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: dark ? AppColors.textMuted : Colors.black45,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ 通用部件

  Widget _grid(List<AnimeRef> items, {Widget? footer}) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 168,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              childAspectRatio: 0.56,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final ref = items[index];
              return _LibraryCard(
                ref: ref,
                selected: _isSelected(ref),
                exists: _exists(ref),
                onTap: () => _toggle(ref),
              );
            }, childCount: items.length),
          ),
        ),
        if (footer != null) SliverToBoxAdapter(child: footer),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Widget _loadedCountFooter({required int total, required int shown}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(
        '共 $total 部${shown == total ? '' : '，匹配 $shown 部'}',
        style: TextStyle(
          fontSize: 11.5,
          color: dark ? AppColors.textMuted : Colors.black45,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.coral.withValues(alpha: 0.16)
              : (dark ? AppColors.inkSurfaceAlt : Colors.white),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected
                ? AppColors.coral.withValues(alpha: 0.6)
                : (dark ? AppColors.inkLine : AppColors.paperLine),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? AppColors.coral
                : (dark ? AppColors.textMuted : Colors.black54),
          ),
        ),
      ),
    );
  }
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? AppColors.textMuted : Colors.black45;
    final score = ref.bangumiScore ?? ref.bilibiliScore;
    final source = switch (ref.source) {
      'bangumi' => 'Bangumi',
      'bilibili' => 'B站',
      _ => '手动',
    };
    return InkWell(
      onTap: exists ? null : onTap,
      borderRadius: BorderRadius.circular(12),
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
                      color: Colors.black.withValues(alpha: 0.62),
                      alignment: Alignment.center,
                      child: const Text(
                        '已在谱里',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else ...[
                    if (selected)
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: AppColors.coral,
                            width: 2.5,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          color: AppColors.coral.withValues(alpha: 0.12),
                        ),
                      ),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: selected ? AppColors.coral : Colors.black45,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white70, width: 1.5),
                        ),
                        child: Icon(
                          selected ? Icons.check_rounded : Icons.add_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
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
            style: TextStyle(
              fontSize: 12,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: exists
                  ? muted
                  : (dark ? AppColors.text : AppColors.textDark),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            score == null ? source : '$source · ${score.toStringAsFixed(1)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: muted),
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
      imageUrl: url,
      fit: BoxFit.cover,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      fadeInDuration: const Duration(milliseconds: 120),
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
    final needsLogin = onLogin != null;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 17,
            color: Colors.redAccent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, height: 1.45),
            ),
          ),
          if (needsLogin)
            TextButton(onPressed: onLogin, child: const Text('去登录')),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _LoadingHint extends StatelessWidget {
  const _LoadingHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              color: dark ? AppColors.textMuted : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 40,
              color: dark ? AppColors.textMuted : Colors.black26,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: dark ? AppColors.textMuted : Colors.black45,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}
