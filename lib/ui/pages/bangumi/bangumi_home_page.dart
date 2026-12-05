import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors.dart';
import '../../../data/models/anime_ref.dart';
import '../../../data/models/bangumi_client.dart';
import '../../../data/models/board.dart';
import '../../../data/sources/bangumi_web_session.dart';
import '../../../state/app_state.dart';
import '../../glyphs.dart';
import '../../widgets/bangumi_image.dart';
import '../../widgets/poster_card.dart';
import '../editor_page.dart';
import '../library_page.dart';
import '../settings_page.dart';
import 'subject_detail_page.dart';

enum _BangumiTab { collections, timeline, profile }

/// 真正的 Bangumi 客户端主页：账户收藏、时间线、个人资料。
class BangumiHomePage extends StatefulWidget {
  const BangumiHomePage({super.key});

  @override
  State<BangumiHomePage> createState() => _BangumiHomePageState();
}

class _BangumiHomePageState extends State<BangumiHomePage> {
  static const _statusOrder = [
    BangumiWebStatus.doing,
    BangumiWebStatus.collect,
    BangumiWebStatus.wish,
    BangumiWebStatus.onHold,
    BangumiWebStatus.dropped,
  ];

  late final AppState _app;
  late String _user;

  _BangumiTab _tab = _BangumiTab.collections;
  String _subjectType = 'anime';
  String _status = BangumiWebStatus.doing;

  List<AnimeRef> _items = [];
  int _page = 1;
  int _pageTotal = 1;
  bool _loading = false;
  bool _loadingMore = false;
  final _collectionRequestEpoch = RequestEpoch();
  String? _error;

  BangumiProfile? _profile;
  bool _profileLoading = false;
  final _profileRequestEpoch = RequestEpoch();
  String? _profileError;

  List<BangumiTimelineItem> _timeline = [];
  int _timelinePage = 1;
  bool _timelineLoading = false;
  bool _timelineLoadingMore = false;
  bool _timelineHasMore = true;
  final _timelineRequestEpoch = RequestEpoch();
  String? _timelineError;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _user = _currentUser();
    if (_user.isNotEmpty) _bootstrap();
  }

  String _currentUser() => _app.webSession.username ?? _app.username ?? '';

  void _bootstrap() {
    _loadProfile();
    _loadCollections(refresh: true);
  }

  // ------------------------------------------------------------ 数据

  Future<void> _loadProfile({bool force = false}) async {
    final user = _user;
    if (user.isEmpty) return;
    final generation = _profileRequestEpoch.next();
    setState(() {
      _profileLoading = true;
      _profileError = null;
    });
    bool isCurrent() =>
        mounted && _profileRequestEpoch.isCurrent(generation) && user == _user;
    try {
      final profile = await _app.webSession.fetchProfile(force: force);
      if (isCurrent()) setState(() => _profile = profile);
    } on AuthException catch (error) {
      if (isCurrent()) setState(() => _profileError = error.message);
    } on ApiException catch (error) {
      if (isCurrent()) setState(() => _profileError = error.message);
    } catch (error) {
      if (isCurrent()) setState(() => _profileError = '读取主页失败：$error');
    } finally {
      if (isCurrent()) setState(() => _profileLoading = false);
    }
  }

  Future<void> _loadCollections({bool refresh = false}) async {
    final user = _user;
    if (user.isEmpty) return;
    if ((_loading || _loadingMore) && !refresh) return;
    final generation = _collectionRequestEpoch.next();
    final subjectType = _subjectType;
    final status = _status;
    final page = refresh ? 1 : _page + 1;
    if (!refresh && page > _pageTotal) return;
    setState(() {
      if (refresh) {
        _loading = true;
        _loadingMore = false;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    bool isCurrent() =>
        mounted &&
        _collectionRequestEpoch.isCurrent(generation) &&
        user == _user &&
        subjectType == _subjectType &&
        status == _status;
    try {
      final result = await _app.webSession.fetchCollectionPage(
        subjectType: subjectType,
        status: status,
        page: page,
        force: refresh,
      );
      if (!isCurrent()) return;
      setState(() {
        if (refresh) {
          _items = List.of(result.items);
        } else {
          final seen = {
            for (final item in _items)
              if (item.bangumiId != null) item.bangumiId!,
          };
          _items = [
            ..._items,
            for (final item in result.items)
              if (item.bangumiId == null || !seen.contains(item.bangumiId))
                item,
          ];
        }
        _page = result.page;
        _pageTotal = result.pageTotal;
      });
    } on AuthException catch (error) {
      if (isCurrent()) setState(() => _error = error.message);
    } on ApiException catch (error) {
      if (isCurrent()) setState(() => _error = error.message);
    } catch (error) {
      if (isCurrent()) setState(() => _error = '加载收藏失败：$error');
    } finally {
      if (mounted && _collectionRequestEpoch.isCurrent(generation)) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _loadTimeline({bool refresh = false}) async {
    final user = _user;
    if (user.isEmpty) return;
    if ((_timelineLoading || _timelineLoadingMore) && !refresh) return;
    final generation = _timelineRequestEpoch.next();
    final page = refresh ? 1 : _timelinePage + 1;
    if (!refresh && !_timelineHasMore) return;
    setState(() {
      if (refresh) {
        _timelineLoading = true;
        _timelineLoadingMore = false;
        _timelineError = null;
      } else {
        _timelineLoadingMore = true;
      }
    });
    bool isCurrent() =>
        mounted && _timelineRequestEpoch.isCurrent(generation) && user == _user;
    try {
      final result = await _app.webSession.fetchTimeline(
        page: page,
        force: refresh,
      );
      if (!isCurrent()) return;
      setState(() {
        if (refresh) {
          _timeline = List.of(result.items);
        } else {
          final seen = {for (final item in _timeline) item.id};
          _timeline = [
            ..._timeline,
            for (final item in result.items)
              if (!seen.contains(item.id)) item,
          ];
        }
        _timelinePage = result.page;
        _timelineHasMore = result.hasMore;
      });
    } on ApiException catch (error) {
      if (isCurrent()) setState(() => _timelineError = error.message);
    } catch (error) {
      if (isCurrent()) setState(() => _timelineError = '加载时间线失败：$error');
    } finally {
      if (mounted && _timelineRequestEpoch.isCurrent(generation)) {
        setState(() {
          _timelineLoading = false;
          _timelineLoadingMore = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    await _loadProfile(force: true);
    await _loadCollections(refresh: true);
    if (_timeline.isNotEmpty) await _loadTimeline(refresh: true);
  }

  // ------------------------------------------------------------ 操作

  void _selectType(String type) {
    if (_subjectType == type) return;
    setState(() {
      _subjectType = type;
      _status = BangumiWebStatus.doing;
      _items = [];
      _page = 1;
      _pageTotal = 1;
      _error = null;
    });
    _loadCollections(refresh: true);
  }

  void _selectStatus(String status) {
    if (_status == status) return;
    setState(() {
      _status = status;
      _items = [];
      _page = 1;
      _pageTotal = 1;
      _error = null;
    });
    _loadCollections(refresh: true);
  }

  void _jumpToCollection(String type, String status) {
    setState(() {
      _tab = _BangumiTab.collections;
      _subjectType = type;
      _status = status;
      _items = [];
      _page = 1;
      _pageTotal = 1;
    });
    _loadCollections(refresh: true);
  }

  Future<void> _openSubject(int? id, {String title = ''}) async {
    if (id == null) return;
    await BaseNavigator.push<void>(
      context,
      SubjectDetailPage(subjectId: id, initialTitle: title),
    );
  }

  Future<void> _openSettings() async {
    final before = _user;
    await BaseNavigator.push<void>(context, const SettingsPage());
    if (!mounted) return;
    final now = _currentUser();
    if (now == before) {
      setState(() {});
      return;
    }
    _profileRequestEpoch.invalidate();
    _collectionRequestEpoch.invalidate();
    _timelineRequestEpoch.invalidate();
    setState(() {
      _user = now;
      _profileLoading = false;
      _loading = false;
      _loadingMore = false;
      _timelineLoading = false;
      _timelineLoadingMore = false;
      _profile = null;
      _items = [];
      _timeline = [];
      _page = 1;
      _pageTotal = 1;
      _timelinePage = 1;
      _timelineHasMore = true;
      _error = null;
      _timelineError = null;
    });
    if (now.isNotEmpty) _bootstrap();
  }

  Future<void> _importToBoard() async {
    final refs = await BaseNavigator.push<List<AnimeRef>>(
      context,
      const LibraryPage(title: '导入到谱'),
    );
    if (refs == null || refs.isEmpty || !mounted) return;
    final board = await _app.createBoard(
      mode: BoardMode.tier,
      title: 'Bangumi 番谱',
    );
    if (!mounted) return;
    await BaseNavigator.push<void>(
      context,
      EditorPage(board: board, initialRefs: refs),
    );
  }

  String _statusLabel(String type, String status) {
    final isBook = type == 'book';
    final isMusic = type == 'music';
    final isGame = type == 'game';
    return switch (status) {
      BangumiWebStatus.wish =>
        isBook
            ? '想读'
            : isMusic
            ? '想听'
            : isGame
            ? '想玩'
            : '想看',
      BangumiWebStatus.doing =>
        isBook
            ? '在读'
            : isMusic
            ? '在听'
            : isGame
            ? '在玩'
            : '在看',
      BangumiWebStatus.collect =>
        isBook
            ? '读过'
            : isMusic
            ? '听过'
            : isGame
            ? '玩过'
            : '看过',
      BangumiWebStatus.onHold => '搁置',
      BangumiWebStatus.dropped => '抛弃',
      _ => status,
    };
  }

  // ------------------------------------------------------------ 页面

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = context.colorScheme;
    final user = app.webSession.username ?? app.username ?? '';
    final gate = user.isEmpty;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('Bangumi'),
          actions: [
            IconButton(
              tooltip: '刷新',
              icon: const GlyphIcon(AppGlyphs.refresh, size: 21),
              onPressed: gate
                  ? null
                  : () {
                      _refresh();
                    },
            ),
            IconButton(
              tooltip: '导入到谱',
              icon: const GlyphIcon(AppGlyphs.importArrow, size: 21),
              onPressed: gate ? null : _importToBoard,
            ),
            IconButton(
              tooltip: '账号设置',
              icon: const GlyphIcon(AppGlyphs.person, size: 21),
              onPressed: _openSettings,
            ),
          ],
        ),
      ),
      body: gate
          ? _LoginGate(onSettings: _openSettings)
          : Column(
              children: [
                SizedBox(height: context.contentTopPadding),
                _ProfileHeader(
                  profile: _profile,
                  loading: _profileLoading,
                  error: _profileError,
                  fallbackUser: _user,
                  onRetry: () => _loadProfile(force: true),
                  onTap: () => setState(() => _tab = _BangumiTab.profile),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: SegmentedControl<_BangumiTab>(
                    segments: const [
                      (_BangumiTab.collections, '收藏'),
                      (_BangumiTab.timeline, '时间线'),
                      (_BangumiTab.profile, '我的'),
                    ],
                    value: _tab,
                    onChanged: (value) {
                      setState(() => _tab = value);
                      if (value == _BangumiTab.timeline &&
                          _timeline.isEmpty &&
                          !_timelineLoading) {
                        _loadTimeline(refresh: true);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: switch (_tab) {
                    _BangumiTab.collections => _collectionsTab(scheme),
                    _BangumiTab.timeline => _timelineTab(scheme),
                    _BangumiTab.profile => _profileTab(app, scheme),
                  },
                ),
              ],
            ),
    );
  }

  Widget _collectionsTab(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final type in BangumiWebSession.subjectTypes) ...[
                      Chip(
                        label:
                            BangumiWebSession.subjectTypeLabels[type] ?? type,
                        selected: _subjectType == type,
                        onPressed: () => _selectType(type),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final status in _statusOrder)
                    Chip(
                      label: _statusChipLabel(status),
                      selected: _status == status,
                      onPressed: () => _selectStatus(status),
                    ),
                ],
              ),
              if (_profileError != null && _profile == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _profileError!,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
        if (_error != null && _items.isEmpty)
          _ErrorBox(
            message: _error!,
            onRetry: () => _loadCollections(refresh: true),
          )
        else if (_loading && _items.isEmpty)
          const Expanded(child: _Loading(text: '正在读取收藏…'))
        else if (_items.isEmpty)
          Expanded(
            child: NullStatus(
              label:
                  '${BangumiWebSession.subjectTypeLabels[_subjectType] ?? ''}'
                  '${_statusLabel(_subjectType, _status)}为空',
              description: '换个类型或状态看看。',
              illustration: Illustration.search,
              action: OutlinedButton(
                onPressed: () => _loadCollections(refresh: true),
                child: const Text('重新加载'),
              ),
            ),
          )
        else
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.metrics.axis == Axis.vertical &&
                    notification.metrics.extentAfter < 600) {
                  if (_page < _pageTotal) _loadCollections();
                }
                return false;
              },
              child: GridView.builder(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  context.bottomInset + 24,
                ),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 168,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.54,
                ),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final ref = _items[index];
                  return LayoutBuilder(
                    builder: (context, constraints) => PosterCard(
                      ref: ref,
                      width: constraints.maxWidth,
                      rate: ref.collectionRate,
                      onTap: () =>
                          _openSubject(ref.bangumiId, title: ref.displayTitle),
                    ),
                  );
                },
              ),
            ),
          ),
        if (_loadingMore)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        if (_items.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8 + context.bottomInset),
            child: Row(
              children: [
                Text(
                  '已加载 ${_items.length} 部 第 $_page / $_pageTotal 页',
                  style: AppTextStyle.caption2
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _loading || _loadingMore
                      ? null
                      : () => _loadCollections(refresh: true),
                  child: const Text('刷新'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _statusChipLabel(String status) {
    final label = _statusLabel(_subjectType, status);
    final count = _profile?.countsByType[_subjectType]?[status];
    return count == null ? label : '$label $count';
  }

  Widget _timelineTab(ColorScheme scheme) {
    if (_timelineError != null && _timeline.isEmpty) {
      return _ErrorBox(
        message: _timelineError!,
        onRetry: () => _loadTimeline(refresh: true),
      );
    }
    if (_timelineLoading && _timeline.isEmpty) {
      return const _Loading(text: '正在读取时间线…');
    }
    if (_timeline.isEmpty) {
      return NullStatus(
        label: '时间线是空的',
        description: '去 Bangumi 收藏、评分或标记进度后，这里会出现动态。',
        illustration: Illustration.search,
        action: OutlinedButton(
          onPressed: () => _loadTimeline(refresh: true),
          child: const Text('重新加载'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.metrics.axis == Axis.vertical &&
                  notification.metrics.extentAfter < 600 &&
                  _timelineHasMore) {
                _loadTimeline();
              }
              return false;
            },
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(16, 4, 16, context.bottomInset + 24),
              itemCount: _timeline.length,
              itemBuilder: (context, index) {
                final item = _timeline[index];
                final previous = index == 0 ? null : _timeline[index - 1];
                final showDate =
                    previous == null ||
                    (item.date.isNotEmpty && item.date != previous.date);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showDate && item.date.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                        child: Text(
                          item.date,
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    _TimelineTile(
                      item: item,
                      onTap: () => _openSubject(
                        item.subjectId,
                        title: item.subjectTitle,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        if (_timelineLoadingMore)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8 + context.bottomInset),
          child: Row(
            children: [
              Text(
                '已加载 ${_timeline.length} 条',
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              TextButton(
                onPressed: _timelineLoading || _timelineLoadingMore
                    ? null
                    : () => _loadTimeline(refresh: true),
                child: const Text('刷新'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileTab(AppState app, ColorScheme scheme) {
    final profile = _profile;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, context.bottomInset + 24),
      children: [
        if (!app.webSession.isLoggedIn)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Surface(
              color: scheme.primary.withValues(alpha: 0.08),
              shape: AppShape.md,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const GlyphIcon(AppGlyphs.person, size: 17),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '当前是公开浏览；登录后可读取私密收藏和完整统计。',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    TextButton(
                      onPressed: _openSettings,
                      child: const Text('登录'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.xl,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (profile != null && profile.bio.isNotEmpty) ...[
                  Text(
                    profile.bio,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote.of(context),
                  ),
                  const SizedBox(height: 12),
                ],
                if (profile != null && profile.joinedAt.isNotEmpty) ...[
                  Text(
                    profile.joinedAt,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatPill(text: '收藏 ${profile?.all.collected ?? 0}'),
                    _StatPill(text: '完成 ${profile?.all.completed ?? 0}'),
                    if (profile?.all.completionRate.isNotEmpty == true)
                      _StatPill(text: '完成率 ${profile!.all.completionRate}'),
                    if (profile?.all.averageScore != null)
                      _StatPill(
                        text:
                            '平均分 ${profile!.all.averageScore!.toStringAsFixed(2)}',
                      ),
                    _StatPill(text: '评分数 ${profile?.all.rated ?? 0}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final type in BangumiWebSession.subjectTypes)
          if ((profile?.countsByType[type] ?? const {}).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Surface(
                color: SurfaceLevel.card.colorOf(scheme),
                shape: AppShape.lg,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        BangumiWebSession.subjectTypeLabels[type] ?? type,
                        style: AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final status in _statusOrder)
                            if (profile!.countsByType[type]![status] != null)
                              Chip(
                                label:
                                    '${_statusLabel(type, status)} '
                                    '${profile.countsByType[type]![status]}',
                                selected: false,
                                onPressed: () =>
                                    _jumpToCollection(type, status),
                              ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        const SizedBox(height: 6),
        generateSection(
          title: '更多账户内容',
          items: [
            for (final entry in const [
              ('日志', 'blog'),
              ('目录', 'index'),
              ('小组', 'groups'),
              ('好友', 'friends'),
              ('收藏的人物', 'mono'),
            ])
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.link),
                title: Text(entry.$1),
                subtitle: const Text('在 Bangumi 网页打开'),
                onPressed: () => launchUrl(
                  Uri.parse('https://bgm.tv/user/$_user/${entry.$2}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _openSettings,
              icon: const GlyphIcon(AppGlyphs.person, size: 17),
              label: const Text('账号设置'),
            ),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse('https://bgm.tv/user/$_user'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const GlyphIcon(AppGlyphs.link, size: 17),
              label: const Text('在网页打开'),
            ),
            OutlinedButton.icon(
              onPressed: _importToBoard,
              icon: const GlyphIcon(AppGlyphs.importArrow, size: 17),
              label: const Text('导入到谱'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.loading,
    required this.error,
    required this.fallbackUser,
    required this.onRetry,
    required this.onTap,
  });

  final BangumiProfile? profile;
  final bool loading;
  final String? error;
  final String fallbackUser;
  final VoidCallback onRetry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final data = profile;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.lg,
        child: Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.lg,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                BangumiAvatar(
                  url: data?.avatar ?? '',
                  size: 46,
                  label: fallbackUser,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data?.nickname ?? fallbackUser,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loading
                            ? '加载中…'
                            : error != null
                            ? error!
                            : '@${data?.username ?? fallbackUser}'
                                  '${data != null && data.all.collected > 0 ? ' 收藏 ${data.all.collected}' : ''}'
                                  '${data?.all.averageScore != null ? ' 均分 ${data!.all.averageScore!.toStringAsFixed(2)}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(
                              color: error != null
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                if (error != null)
                  TextButton(onPressed: onRetry, child: const Text('重试'))
                else
                  const GlyphIcon(Glyphs.chevronForward, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({required this.item, required this.onTap});

  final BangumiTimelineItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PressRegion(
        onTap: onTap,
        shape: AppShape.md,
        child: Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.md,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.userAvatar.isNotEmpty) ...[
                  BangumiAvatar(
                    url: item.userAvatar,
                    size: 32,
                    label: item.userName,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.userName.isNotEmpty)
                        Text(
                          item.userName,
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      Text(
                        item.action,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote.of(context),
                      ),
                      if (item.subjectTitle.isNotEmpty ||
                          item.imageUrl != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox(
                                width: 42,
                                height: 58,
                                child: BangumiImage(
                                  url: item.imageUrl,
                                  logicalWidth: 42,
                                  placeholderText: item.subjectTitle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.subjectTitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyle.caption1.of(context),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if (item.time.isNotEmpty) item.time,
                                      if (item.source.isNotEmpty) item.source,
                                    ].join(' '),
                                    style: AppTextStyle.caption2
                                        .of(context)
                                        .copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (item.time.isNotEmpty) item.time,
                            if (item.source.isNotEmpty) item.source,
                          ].join(' '),
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: AppTextStyle.caption1
            .of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _LoginGate extends StatelessWidget {
  const _LoginGate({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          context.contentTopPadding,
          24,
          context.bottomInset + 24,
        ),
        child: Surface(
          color: SurfaceLevel.card.colorOf(scheme),
          shape: AppShape.xl,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF09199).withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const GlyphIcon(
                    AppGlyphs.star,
                    size: 30,
                    color: Color(0xFFF09199),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '登录 Bangumi',
                  style: AppTextStyle.title2.of(context, emphasized: true),
                ),
                const SizedBox(height: 8),
                Text(
                  '登录后可以查看自己的全部收藏、在看进度和时间线；'
                  '也可以在设置里只填一个公开用户名浏览。',
                  textAlign: TextAlign.center,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onSettings,
                  icon: const GlyphIcon(AppGlyphs.person, size: 17),
                  label: const Text('去登录 / 填用户名'),
                ),
              ],
            ),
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
            const SizedBox(width: 220, child: LinearProgressIndicator()),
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

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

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
              if (onRetry != null)
                TextButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}
