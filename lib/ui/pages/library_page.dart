import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../data/cover_cache.dart';
import '../../core/errors.dart';
import '../../data/models/anime_ref.dart';
import '../../data/sources/bangumi_api.dart';
import '../../data/sources/bangumi_web_session.dart';
import '../../data/sources/bilibili_api.dart';
import '../../state/app_state.dart';
import '../dialogs.dart';
import '../glyphs.dart';
import '../widgets/bili_login_dialog.dart';
import '../widgets/poster_card.dart';
import 'settings_page.dart';

/// 选番页：Bangumi 收藏、B 站索引 / 追番、Bangumi 搜索三个入口，
/// 多选后通过 `Navigator.pop` 返回 `List<AnimeRef>`。
class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    this.existingKeys = const {},
    this.initialTab = 0,
    this.openBiliFollows = false,
    this.title = '添加番剧',
  });

  /// 已在谱里的去重键（`bgm:id` / `bili:id` / `title:标题`）。
  final Set<String> existingKeys;

  /// 0 = Bangumi 收藏、1 = B 站、2 = 搜索。
  final int initialTab;

  /// 打开 B 站时直接切到「我的追番」。
  final bool openBiliFollows;

  final String title;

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
  bool _biliLoaded = false;
  bool _biliBulkLoading = false;
  int _biliPage = 0;
  int _biliTotal = 0;
  bool _biliHasNext = false;
  String? _biliError;
  int _biliMode = 0; // 0 索引、1 我的追番
  BilibiliIndexSchema? _biliSchema;
  Map<String, String> _biliFilters = {};
  int _biliSortIndex = 0;
  int _biliSortAscending = 0;

  List<AnimeRef> _followItems = [];
  bool _followLoading = false;
  bool _followLoaded = false;
  String? _followError;
  String? _followProgress;
  int _followStatus = 0; // 0 全部、1 想看、2 在看、3 看过
  final _followFilter = TextEditingController();

  List<AnimeRef> _searchItems = [];
  bool _searchLoading = false;
  bool _searchDone = false;
  String? _searchError;
  BangumiSearchOptions _searchOptions = const BangumiSearchOptions();

  static const _statusLabels = ['全部', '想看', '看过', '在看', '搁置', '抛弃'];
  static const _followStatusLabels = ['全部', '想看', '在看', '看过'];
  static const _bangumiTypes = {
    1: '书籍',
    2: '动画',
    3: '音乐',
    4: '游戏',
    6: '三次元',
  };
  static const _bangumiSorts = {
    'match': '匹配度',
    'heat': '热度',
    'rank': '排名',
    'score': '评分',
  };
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
    if (widget.openBiliFollows) _biliMode = 1;
    final app = context.read<AppState>();
    _username.text = app.webSession.username ?? app.username ?? '';
    if (app.webSession.isLoggedIn && _tab == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCollections();
      });
    }
    if (_tab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _prepareBili();
      });
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _collectionFilter.dispose();
    _biliFilter.dispose();
    _followFilter.dispose();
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

  Future<void> _prepareBili() async {
    await _loadBiliSchema();
    if (!mounted) return;
    if (_biliMode == 1) {
      if (context.read<AppState>().isBiliLoggedIn && !_followLoaded) {
        await _loadFollows();
      }
    } else if (_biliItems.isEmpty) {
      await _loadBili();
    }
  }

  Future<void> _loadBiliSchema() async {
    if (_biliSchema != null) return;
    try {
      final schema = await context.read<AppState>().bilibili
          .fetchIndexSchema();
      if (!mounted) return;
      setState(() {
        _biliSchema = schema;
        _biliFilters = schema.defaultSelection;
      });
    } catch (_) {
      // fetchIndexSchema 内部已有兜底，这里只防御异常。
    }
  }

  BilibiliSortOption? get _biliSortOption {
    final sorts = _biliSchema?.sorts ?? const <BilibiliSortOption>[];
    if (sorts.isEmpty) return null;
    return sorts[_biliSortIndex.clamp(0, sorts.length - 1)];
  }

  int get _biliOrder => int.tryParse(_biliSortOption?.field ?? '3') ?? 3;

  Future<void> _loadBili({bool next = false, bool force = false}) async {
    if (_biliLoading || _biliBulkLoading) return;
    final app = context.read<AppState>();
    setState(() {
      _biliLoading = true;
      _biliError = null;
    });
    if (_biliSchema == null) await _loadBiliSchema();
    if (!mounted) return;
    final sortOption = _biliSortOption;
    try {
      final page = next ? _biliPage + 1 : 1;
      final result = await app.bilibili.fetchIndexPage(
        page: page,
        pageSize: 24,
        filters: _biliFilters,
        order: int.tryParse(sortOption?.field ?? '3') ?? 3,
        sort: _biliSortAscending,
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
        _biliTotal = result.total;
        _biliLoaded = true;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _biliError = error.message);
    } catch (error) {
      if (mounted) setState(() => _biliError = 'B 站索引加载失败：$error');
    } finally {
      if (mounted) setState(() => _biliLoading = false);
    }
  }

  Future<void> _openBiliFilter() async {
    final schema = _biliSchema;
    if (schema == null) return;
    final result = await showFormSheet<Map<String, String>>(
      context: context,
      builder: (_) => _BiliFilterSheet(
        schema: schema,
        selection: _biliFilters,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _biliFilters = result);
    await _loadBili();
  }

  Future<void> _loadFollows({bool force = false}) async {
    final app = context.read<AppState>();
    if (!app.isBiliLoggedIn) return;
    setState(() {
      _followLoading = true;
      _followError = null;
      _followProgress = null;
      if (force) _followLoaded = false;
    });
    try {
      final items = await app.biliSession.fetchFollows(
        followStatus: _followStatus,
        onProgress: (loaded) {
          if (!mounted) return;
          setState(() => _followProgress = '$loaded 部');
        },
      );
      if (!mounted) return;
      setState(() {
        _followItems = items;
        _followLoaded = true;
      });
    } on AuthException catch (error) {
      if (mounted) setState(() => _followError = error.message);
    } on ApiException catch (error) {
      if (mounted) setState(() => _followError = error.message);
    } catch (error) {
      if (mounted) setState(() => _followError = '加载 B 站追番失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _followLoading = false;
          _followProgress = null;
        });
      }
    }
  }

  Future<void> _loginBili() async {
    final app = context.read<AppState>();
    try {
      final ok = await showBiliLoginDialog(context, app: app);
      if (!ok || !mounted) return;
      setState(() => _biliMode = 1);
      await _loadFollows(force: true);
    } catch (error) {
      if (mounted) setState(() => _followError = '扫码登录失败：$error');
    }
  }

  Future<void> _logoutBili() async {
    final confirmed = await confirmDialog(
      context,
      title: '退出 B 站登录？',
      message: '只会清除本机保存的 cookie，不影响 B 站账号。',
      confirm: '退出登录',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AppState>().logoutBili();
    if (!mounted) return;
    setState(() {
      _followItems = [];
      _followLoaded = false;
      _followError = null;
    });
  }

  Future<void> _setFollowStatus(int status) async {
    if (_followStatus == status) return;
    setState(() => _followStatus = status);
    await _loadFollows(force: true);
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
      final items = await app.bangumi.search(
        keyword,
        limit: 40,
        options: _searchOptions,
      );
      if (mounted) setState(() => _searchItems = items);
    } on ApiException catch (error) {
      if (mounted) setState(() => _searchError = error.message);
    } catch (error) {
      if (mounted) setState(() => _searchError = '搜索失败：$error');
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  Future<void> _openSearchOptions() async {
    final result = await showFormSheet<BangumiSearchOptions>(
      context: context,
      builder: (_) => _BangumiSearchSheet(initial: _searchOptions),
    );
    if (result == null || !mounted) return;
    setState(() => _searchOptions = result);
    if (_search.text.trim().isNotEmpty) await _searchBangumi();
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
          title: Text(widget.title),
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
              onChanged: (value) {
                setState(() => _tab = value);
                if (value == 1) _prepareBili();
              },
            ),
          ),
          Expanded(
            child: switch (_tab) {
              0 => _collectionsTab(app),
              1 => _biliTab(app),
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

  Widget _biliTab(AppState app) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: SegmentedControl<int>(
            segments: const [(0, '番剧索引'), (1, '我的追番')],
            value: _biliMode,
            onChanged: (value) {
              setState(() => _biliMode = value);
              if (value == 0 && _biliItems.isEmpty) {
                _loadBili();
              } else if (value == 1 &&
                  app.isBiliLoggedIn &&
                  !_followLoaded) {
                _loadFollows();
              }
            },
          ),
        ),
        Expanded(
          child: _biliMode == 0 ? _biliIndexTab(app) : _biliFollowTab(app),
        ),
      ],
    );
  }

  Widget _biliIndexTab(AppState app) {
    final scheme = context.colorScheme;
    final schema = _biliSchema;
    final visible = _filter(_biliItems, _biliFilter.text);
    final activeGroups = <(BilibiliFilterGroup, BilibiliFilterOption)>[];
    if (schema != null) {
      for (final group in schema.filters) {
        final keyword = _biliFilters[group.field];
        if (keyword == null || keyword == '-1') continue;
        final option = group.optionOf(keyword);
        if (option != null) activeGroups.add((group, option));
      }
    }
    final sorts = schema?.sorts ?? const <BilibiliSortOption>[];
    final sortOption = sorts.isEmpty
        ? null
        : sorts[_biliSortIndex.clamp(0, sorts.length - 1)];
    final activeFilterCount = activeGroups.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                    onPressed:
                        _biliBulkLoading ||
                            _biliLoading ||
                            _biliItems.isEmpty
                        ? null
                        : _selectAllBili,
                    child: Text(_biliBulkLoading ? '全选中…' : '全选'),
                  ),
                  const SizedBox(width: 4),
                  TonalButton(
                    glyph: AppGlyphs.settings,
                    label: activeFilterCount == 0
                        ? '筛选'
                        : '筛选 $activeFilterCount',
                    onPressed: schema == null ? null : _openBiliFilter,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: activeGroups.isEmpty
                        ? Text(
                            '按类型 / 地区 / 年份 / 风格筛选，结果来自 B 站官方索引。',
                            style: AppTextStyle.caption2.of(context).copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final (group, option) in activeGroups)
                                Chip(
                                  label: '${group.name}：${option.name}',
                                  selected: true,
                                  onPressed: _openBiliFilter,
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 6),
                  PopupAnchor(
                    targetBuilder: (open) => OutlinedButton.icon(
                      onPressed: open,
                      icon: const GlyphIcon(Glyphs.sort, size: 15),
                      label: Text(
                        sortOption == null
                            ? '排序'
                            : '${sortOption.name}${_biliSortAscending == 1 ? ' ↑' : ' ↓'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    popupBuilder: (_) => PopupMenu(
                      maxVisibleItems: 6,
                      items: [
                        for (var i = 0; i < sorts.length; i++) ...[
                          PopupMenuItem(
                            label: '${sorts[i].name}${sorts[i].ascendingAllowed ? ' · 从高到低' : ''}',
                            checked:
                                _biliSortIndex == i && _biliSortAscending == 0,
                            onPressed: () => _setBiliSort(i, 0),
                          ),
                          if (sorts[i].ascendingAllowed)
                            PopupMenuItem(
                              label: '${sorts[i].name} · 从低到高',
                              checked:
                                  _biliSortIndex == i &&
                                  _biliSortAscending == 1,
                              onPressed: () => _setBiliSort(i, 1),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  TonalButton(
                    glyph: AppGlyphs.refresh,
                    label: _biliLoading
                        ? '加载中…'
                        : (_biliItems.isEmpty ? '加载索引' : '刷新'),
                    onPressed: _biliLoading || _biliBulkLoading
                        ? null
                        : () => _loadBili(force: true),
                  ),
                  if (_biliBulkLoading) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: _biliTotal <= 0
                            ? null
                            : (_biliItems.length / _biliTotal).clamp(0, 1),
                        minHeight: 4,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '已加载 ${_biliItems.length}'
                      '${_biliTotal > 0 ? ' / $_biliTotal' : ''}',
                      style: AppTextStyle.caption2.of(context).copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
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
              ? (activeFilterCount > 0 || _biliLoaded)
                    ? NullStatus(
                        label: '没有符合条件的番剧',
                        description: '把年份、地区或风格放宽一点，或清空筛选再看看。',
                        illustration: Illustration.search,
                        action: OutlinedButton(
                          onPressed: () {
                            final defaults = schema?.defaultSelection;
                            if (defaults == null) return;
                            setState(() => _biliFilters = defaults);
                            _loadBili();
                          },
                          child: const Text('清空筛选'),
                        ),
                      )
                    : NullStatus(
                        label: 'B 站番剧索引',
                        description: '按类型、地区、年份、风格筛选；加载后可以多选导入。',
                        illustration: Illustration.search,
                        action: FilledButton(
                          onPressed: () => _loadBili(),
                          child: const Text('加载索引'),
                        ),
                      )
              : visible.isEmpty
              ? const NullStatus(
                  label: '没有匹配的标题',
                  description: '清空过滤词，或调整筛选条件试试。',
                  illustration: Illustration.search,
                )
              : _grid(
                  visible,
                  onLoadMore: () {
                    if (!_biliLoading &&
                        !_biliBulkLoading &&
                        _biliHasNext) {
                      _loadBili(next: true);
                    }
                  },
                  footer: Row(
                    children: [
                      Text(
                        '已加载 ${_biliItems.length} 部'
                        '${visible.length == _biliItems.length ? '' : '，匹配 ${visible.length} 部'}',
                      ),
                      const Spacer(),
                      if (_biliHasNext)
                        OutlinedButton(
                          onPressed: _biliLoading || _biliBulkLoading
                              ? null
                              : () => _loadBili(next: true),
                          child: Text(_biliLoading ? '加载中…' : '加载更多'),
                        )
                      else
                        Text('没有更多了'),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  void _setBiliSort(int index, int ascending) {
    setState(() {
      _biliSortIndex = index;
      _biliSortAscending = ascending;
    });
    _loadBili();
  }

  /// 「全选」不是只选已加载的 24 部：先把当前筛选下的全部索引页拉完，
  /// 再按本地标题过滤一起选中。
  Future<void> _selectAllBili() async {
    if (_biliBulkLoading || _biliLoading) return;
    if (_biliTotal > 500) {
      final confirmed = await confirmDialog(
        context,
        title: '全选 $_biliTotal 部番剧？',
        message: '会先加载当前筛选下的全部索引，再全部选中；条目很多时耗时会久一些。',
        confirm: '全选',
      );
      if (!confirmed || !mounted) return;
    }
    final app = context.read<AppState>();
    final keyword = _biliFilter.text;
    setState(() {
      _biliBulkLoading = true;
      _biliError = null;
    });
    final all = <AnimeRef>[];
    final seen = <int>{};
    var page = 1;
    var hasNext = true;
    try {
      while (hasNext && page <= 60) {
        final result = await app.bilibili.fetchIndexPage(
          page: page,
          pageSize: 100,
          filters: _biliFilters,
          order: _biliOrder,
          sort: _biliSortAscending,
        );
        if (!mounted) return;
        for (final ref in result.items) {
          final id = ref.bilibiliSeasonId;
          if (id == null || seen.add(id)) all.add(ref);
        }
        hasNext = result.hasNext;
        setState(() {
          _biliItems = List.of(all);
          _biliLoaded = true;
          _biliPage = page;
          _biliHasNext = hasNext;
          _biliTotal = result.total;
        });
        page++;
        if (hasNext) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (!mounted) return;
        }
      }
      if (!mounted) return;
      final selectable = _filter(all, keyword).where((ref) => !_exists(ref));
      setState(() {
        for (final ref in selectable) {
          _selected[_selectionKey(ref)] = ref;
        }
        _biliHasNext = false;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _biliError = error.message);
    } catch (error) {
      if (mounted) setState(() => _biliError = '加载全部番剧失败：$error');
    } finally {
      if (mounted) setState(() => _biliBulkLoading = false);
    }
  }

  Widget _biliFollowTab(AppState app) {
    final scheme = context.colorScheme;
    if (!app.isBiliLoggedIn) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Surface(
            color: SurfaceLevel.card.colorOf(scheme),
            shape: AppShape.xl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFB7299).withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const GlyphIcon(
                      AppGlyphs.person,
                      size: 26,
                      color: Color(0xFFFB7299),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '登录 B 站，导入自己的追番',
                    style: AppTextStyle.title3.of(context, emphasized: true),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '用哔哩哔哩 App 扫码即可，只读取追番列表，不保存账号密码。'
                    '登出后本机 cookie 会一起清除。',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _loginBili,
                    icon: const GlyphIcon(AppGlyphs.qr, size: 17),
                    label: const Text('扫码登录 B 站'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '也可以继续使用「番剧索引」，不需要登录。',
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final visible = _filter(_followItems, _followFilter.text);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(
            children: [
              Row(
                children: [
                  const GlyphIcon(
                    Glyphs.check,
                    size: 16,
                    color: Color(0xFFFB7299),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '已登录：${app.biliSession.username ?? 'B 站用户'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  TextButton(
                    onPressed: _logoutBili,
                    child: Text(
                      '退出',
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                  FilledButton(
                    onPressed: _followLoading
                        ? null
                        : () => _loadFollows(force: true),
                    child: Text(_followLoading ? '加载中…' : '刷新'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < _followStatusLabels.length; i++)
                      Chip(
                        label: _followStatusLabels[i],
                        selected: _followStatus == i,
                        onPressed: () => _setFollowStatus(i),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SearchField(
                      controller: _followFilter,
                      hintText: '在已加载的追番里过滤标题',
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
              if (_followLoading && _followProgress != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '已加载 $_followProgress',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_followLoading && _followItems.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        if (_followError != null)
          _ErrorBox(
            message: _followError!,
            onRetry: () => _loadFollows(force: true),
          ),
        Expanded(
          child: _followLoading && _followItems.isEmpty
              ? _Loading(text: '正在读取 B 站追番…')
              : !_followLoaded
              ? NullStatus(
                  label: '读取我的追番',
                  description: '按「全部 / 想看 / 在看 / 看过」读取 B 站追番列表。',
                  illustration: Illustration.search,
                  action: FilledButton(
                    onPressed: () => _loadFollows(),
                    child: const Text('开始读取'),
                  ),
                )
              : visible.isEmpty
              ? NullStatus(
                  label: _followItems.isEmpty ? '这个状态下没有追番' : '没有匹配的标题',
                  description: _followItems.isEmpty
                      ? '换个状态筛选看看。'
                      : '清空过滤词试试。',
                  illustration: Illustration.search,
                )
              : _grid(
                  visible,
                  footer: _countFooter(
                    '共 ${_followItems.length} 部'
                    '${visible.length == _followItems.length ? '' : '，匹配 ${visible.length} 部'}',
                  ),
                ),
        ),
      ],
    );
  }

  Widget _searchTab() {
    final scheme = context.colorScheme;
    final options = _searchOptions;
    final yearLabel = options.yearFrom == null && options.yearTo == null
        ? '年份'
        : options.yearFrom == options.yearTo
        ? '${options.yearFrom}'
        : '${options.yearFrom ?? '…'}-${options.yearTo ?? '…'}';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    label: '类型：${_bangumiTypes[options.type] ?? options.type}',
                    selected: true,
                    onPressed: _openSearchOptions,
                  ),
                  Chip(
                    label: '排序：${_bangumiSorts[options.sort] ?? options.sort}',
                    selected: true,
                    onPressed: _openSearchOptions,
                  ),
                  Chip(
                    label: yearLabel,
                    selected: options.yearFrom != null ||
                        options.yearTo != null,
                    onPressed: _openSearchOptions,
                  ),
                  Chip(
                    label: options.minRating == null
                        ? '评分'
                        : '≥ ${options.minRating!.toStringAsFixed(1)} 分',
                    selected: options.minRating != null,
                    onPressed: _openSearchOptions,
                  ),
                  TextButton(
                    onPressed: _openSearchOptions,
                    child: const Text('更多筛选'),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '在 Bangumi 全站搜索；类型、年份、评分和排序都会带到接口。',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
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

  Widget _grid(
    List<AnimeRef> items, {
    Widget? footer,
    VoidCallback? onLoadMore,
  }) {
    final scheme = context.colorScheme;
    final scrollable = GridView.builder(
      scrollCacheExtent: const ScrollCacheExtent.pixels(900),
      addAutomaticKeepAlives: false,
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
    );
    return Column(
      children: [
        Expanded(
          child: onLoadMore == null
              ? scrollable
              : NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.metrics.axis == Axis.vertical &&
                        notification.metrics.extentAfter < 600) {
                      onLoadMore();
                    }
                    return false;
                  },
                  child: scrollable,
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
      memCacheWidth: coverMemCacheWidth(context, 168),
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

class _BiliFilterSheet extends StatefulWidget {
  const _BiliFilterSheet({required this.schema, required this.selection});

  final BilibiliIndexSchema schema;
  final Map<String, String> selection;

  @override
  State<_BiliFilterSheet> createState() => _BiliFilterSheetState();
}

class _BiliFilterSheetState extends State<_BiliFilterSheet> {
  late final Map<String, String> _temp = Map.of(widget.selection);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  '筛选番剧',
                  style: AppTextStyle.title3.of(context, emphasized: true),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      for (final group in widget.schema.filters) {
                        _temp[group.field] = group.values.first.keyword;
                      }
                    });
                  },
                  child: const Text('重置'),
                ),
              ],
            ),
            Text(
              '条件直接交给 B 站官方索引，支持年份区间与风格组合。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (final group in widget.schema.filters) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Text(
                  group.name,
                  style: AppTextStyle.subheadline.of(
                    context,
                    emphasized: true,
                  ),
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final option in group.values)
                    Chip(
                      label: option.name,
                      selected:
                          (_temp[group.field] ?? '-1') == option.keyword,
                      onPressed: () {
                        setState(() => _temp[group.field] = option.keyword);
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(Map<String, String>.of(_temp)),
                    child: const Text('应用筛选'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BangumiSearchSheet extends StatefulWidget {
  const _BangumiSearchSheet({required this.initial});

  final BangumiSearchOptions initial;

  @override
  State<_BangumiSearchSheet> createState() => _BangumiSearchSheetState();
}

class _BangumiSearchSheetState extends State<_BangumiSearchSheet> {
  static const _types = {
    1: '书籍',
    2: '动画',
    3: '音乐',
    4: '游戏',
    6: '三次元',
  };
  static const _sorts = {
    'match': '匹配度',
    'heat': '热度',
    'rank': '排名',
    'score': '评分',
  };
  static const _years = <String, (int, int)?>{
    '全部': null,
    '2026': (2026, 2026),
    '2025': (2025, 2025),
    '2024': (2024, 2024),
    '2023': (2023, 2023),
    '2022': (2022, 2022),
    '2021': (2021, 2021),
    '2020 年代': (2020, 2029),
    '2010 年代': (2010, 2019),
    '2000 年代': (2000, 2009),
    '90 年代': (1990, 1999),
  };
  static const _ratings = <String, double?>{
    '不限': null,
    '≥ 6': 6,
    '≥ 7': 7,
    '≥ 8': 8,
    '≥ 9': 9,
  };

  late int _type = widget.initial.type;
  late String _sort = widget.initial.sort;
  late int? _yearFrom = widget.initial.yearFrom;
  late int? _yearTo = widget.initial.yearTo;
  late double? _rating = widget.initial.minRating;
  late final TextEditingController _tags = TextEditingController(
    text: widget.initial.tags.join('、'),
  );

  @override
  void dispose() {
    _tags.dispose();
    super.dispose();
  }

  String get _yearKey {
    for (final entry in _years.entries) {
      final range = entry.value;
      if (range == null && _yearFrom == null && _yearTo == null) {
        return entry.key;
      }
      if (range != null &&
          range.$1 == _yearFrom &&
          range.$2 == _yearTo) {
        return entry.key;
      }
    }
    return '全部';
  }

  String get _ratingKey {
    for (final entry in _ratings.entries) {
      if (entry.value == _rating) return entry.key;
    }
    return '不限';
  }

  List<String> get _parsedTags => _tags.text
      .split(RegExp(r'[,，、\s]+'))
      .map((tag) => tag.trim())
      .where((tag) => tag.isNotEmpty)
      .take(5)
      .toList();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Bangumi 搜索筛选',
              style: AppTextStyle.title3.of(context, emphasized: true),
            ),
            Text(
              '按条目类型、开播年份、评分和排序查询；搜索词仍走 Bangumi 全站搜索。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            _groupTitle(context, '条目类型'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _types.entries)
                  Chip(
                    label: entry.value,
                    selected: _type == entry.key,
                    onPressed: () => setState(() => _type = entry.key),
                  ),
              ],
            ),
            _groupTitle(context, '排序'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _sorts.entries)
                  Chip(
                    label: entry.value,
                    selected: _sort == entry.key,
                    onPressed: () => setState(() => _sort = entry.key),
                  ),
              ],
            ),
            _groupTitle(context, '开播年份'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _years.entries)
                  Chip(
                    label: entry.key,
                    selected: _yearKey == entry.key,
                    onPressed: () {
                      setState(() {
                        _yearFrom = entry.value?.$1;
                        _yearTo = entry.value?.$2;
                      });
                    },
                  ),
              ],
            ),
            _groupTitle(context, '最低评分'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in _ratings.entries)
                  Chip(
                    label: entry.key,
                    selected: _ratingKey == entry.key,
                    onPressed: () => setState(() => _rating = entry.value),
                  ),
              ],
            ),
            _groupTitle(context, '标签（可选）'),
            TextField(
              controller: _tags,
              decoration: const InputDecoration(
                hintText: '例如 科幻、日常，最多 5 个',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(
                      BangumiSearchOptions(
                        type: _type,
                        sort: _sort,
                        yearFrom: _yearFrom,
                        yearTo: _yearTo,
                        minRating: _rating,
                        tags: _parsedTags,
                      ),
                    ),
                    child: const Text('应用'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: AppTextStyle.subheadline.of(context, emphasized: true),
    ),
  );
}
