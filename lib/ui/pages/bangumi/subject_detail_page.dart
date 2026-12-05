import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants.dart';
import '../../../core/errors.dart';
import '../../../data/models/bangumi_client.dart';
import '../../../state/app_state.dart';
import '../../../state/board_controller.dart';
import '../../glyphs.dart';
import '../../theme.dart';
import '../../widgets/bangumi_image.dart';

class SubjectDetailPage extends StatefulWidget {
  const SubjectDetailPage({
    super.key,
    required this.subjectId,
    this.initialTitle = '',
    this.boardController,
    this.boardItemKey,
  });

  final int subjectId;
  final String initialTitle;

  /// 从谱内条目打开时传入，允许直接改本地评分。
  final BoardController? boardController;
  final String? boardItemKey;

  @override
  State<SubjectDetailPage> createState() => _SubjectDetailPageState();
}

class _SubjectDetailPageState extends State<SubjectDetailPage> {
  BangumiSubjectDetail? _detail;
  List<BangumiEpisode> _episodes = [];
  List<BangumiCharacter> _characters = [];
  List<BangumiStaff> _staff = [];
  List<BangumiRelation> _relations = [];
  List<BangumiComment> _comments = [];
  BangumiMyCollection? _myCollection;
  bool _loading = true;
  bool _showAllEpisodes = false;
  bool _updatingCollection = false;
  bool _episodesLoading = false;
  bool _charactersLoading = false;
  bool _staffLoading = false;
  bool _relationsLoading = false;
  bool _commentsLoading = false;
  bool _collectionLoading = false;
  String? _episodesError;
  String? _charactersError;
  String? _staffError;
  String? _relationsError;
  String? _commentsError;
  String? _collectionError;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      if (_detail == null) _loading = true;
      _error = null;
    });
    final app = context.read<AppState>();
    try {
      final detail = await app.bangumi.getSubjectDetail(widget.subjectId);
      if (detail == null) throw ApiException('条目不存在或接口返回为空。');
      if (!mounted) return;
      setState(() => _detail = detail);

      // 主体先显示，附属接口分别处理状态，不让一个失败吞掉其余内容。
      unawaited(_loadEpisodes(app));
      unawaited(_loadCharacters(app));
      unawaited(_loadStaff(app));
      unawaited(_loadRelations(app));
      unawaited(_loadComments(app));
      unawaited(_loadMyCollection(app));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '加载条目失败：$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAuxiliary<T>({
    required String label,
    required Future<T> Function() load,
    required void Function(T value) save,
    required void Function(bool value) setLoading,
    required void Function(String? value) setError,
  }) async {
    setState(() {
      setLoading(true);
      setError(null);
    });
    try {
      final value = await load();
      if (!mounted) return;
      setState(() {
        save(value);
        setLoading(false);
        setError(null);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        setLoading(false);
        setError('$label加载失败：$error');
      });
    }
  }

  Future<void> _loadEpisodes(AppState app) => _loadAuxiliary(
    label: '章节',
    load: () => app.bangumi.getEpisodes(widget.subjectId),
    save: (value) => _episodes = value,
    setLoading: (value) => _episodesLoading = value,
    setError: (value) => _episodesError = value,
  );

  Future<void> _loadCharacters(AppState app) => _loadAuxiliary(
    label: '角色',
    load: () => app.bangumi.getCharacters(widget.subjectId),
    save: (value) => _characters = value,
    setLoading: (value) => _charactersLoading = value,
    setError: (value) => _charactersError = value,
  );

  Future<void> _loadStaff(AppState app) => _loadAuxiliary(
    label: '制作人员',
    load: () => app.bangumi.getStaff(widget.subjectId),
    save: (value) => _staff = value,
    setLoading: (value) => _staffLoading = value,
    setError: (value) => _staffError = value,
  );

  Future<void> _loadRelations(AppState app) => _loadAuxiliary(
    label: '关联条目',
    load: () => app.bangumi.getRelations(widget.subjectId),
    save: (value) => _relations = value,
    setLoading: (value) => _relationsLoading = value,
    setError: (value) => _relationsError = value,
  );

  Future<void> _loadComments(AppState app) => _loadAuxiliary(
    label: '短评',
    load: () => app.bangumi.getComments(widget.subjectId),
    save: (value) => _comments = value,
    setLoading: (value) => _commentsLoading = value,
    setError: (value) => _commentsError = value,
  );

  Future<void> _loadMyCollection(AppState app) => _loadAuxiliary(
    label: '收藏',
    load: () => app.bangumi.getMyCollection(widget.subjectId),
    save: (value) => _myCollection = value,
    setLoading: (value) => _collectionLoading = value,
    setError: (value) => _collectionError = value,
  );

  Future<void> _updateCollection(
    AppState app, {
    required int type,
    required int rate,
  }) async {
    if (_updatingCollection) return;
    if (_collectionError != null) return;
    setState(() {
      _updatingCollection = true;
      _collectionError = null;
    });
    try {
      if (app.webSession.isLoggedIn && app.webSession.username != null) {
        final tokenAccount = await app.bangumi.getMe();
        if (tokenAccount?.username.toLowerCase() !=
            app.webSession.username!.toLowerCase()) {
          throw AuthException('Bangumi 令牌账号与网页登录账号不同，请重新登录');
        }
      }
      await app.bangumi.updateMyCollection(
        widget.subjectId,
        type: type,
        rate: rate,
      );
      final fresh = await app.bangumi.getMyCollection(widget.subjectId);
      if (!mounted) return;
      setState(
        () => _myCollection =
            fresh ?? BangumiMyCollection(type: type, rate: rate),
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _collectionError = error is AuthException
            ? error.message
            : '更新 Bangumi 收藏失败：$error',
      );
    } finally {
      if (mounted) setState(() => _updatingCollection = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final detail = _detail;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
            tooltip: '返回',
            icon: const GlyphIcon(Glyphs.chevronBack),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(
            detail?.displayTitle.isNotEmpty == true
                ? detail!.displayTitle
                : (widget.initialTitle.isEmpty ? '条目详情' : widget.initialTitle),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: '在 Bangumi 打开',
              icon: const GlyphIcon(AppGlyphs.link, size: 20),
              onPressed: () => launchUrl(
                Uri.parse('https://bgm.tv/subject/${widget.subjectId}'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            IconButton(
              tooltip: '刷新',
              icon: const GlyphIcon(AppGlyphs.refresh, size: 20),
              onPressed: _loading ? null : _load,
            ),
          ],
        ),
      ),
      body: detail == null
          ? (_loading
                ? const _DetailLoading()
                : _DetailError(message: _error ?? '条目详情暂时不可用。', onRetry: _load))
          : _body(detail, app),
    );
  }

  Widget _body(BangumiSubjectDetail detail, AppState app) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        final primary = <Widget>[
          _Section(
            title: '简介',
            child: Text(
              detail.summary.trim().isEmpty ? '暂无简介。' : detail.summary.trim(),
              style: AppTextStyle.footnote.of(context).copyWith(height: 1.65),
            ),
          ),
          if (detail.infobox.isNotEmpty) _informationSection(detail),
          if (detail.ratingCounts.isNotEmpty)
            _ratingDistributionSection(detail),
          if (_relationsLoading || _relationsError != null)
            _auxiliaryStatusSection(
              '关联条目',
              _relationsLoading,
              _relationsError,
              () => _loadRelations(app),
            ),
          if (_relations.isNotEmpty) _relationsSection(),
          if (_charactersLoading || _charactersError != null)
            _auxiliaryStatusSection(
              '角色',
              _charactersLoading,
              _charactersError,
              () => _loadCharacters(app),
            ),
          if (_characters.isNotEmpty) _charactersSection(),
          if (_staffLoading || _staffError != null)
            _auxiliaryStatusSection(
              '制作人员',
              _staffLoading,
              _staffError,
              () => _loadStaff(app),
            ),
          if (_staff.isNotEmpty) _staffSection(),
          if (_commentsLoading || _commentsError != null)
            _auxiliaryStatusSection(
              '短评',
              _commentsLoading,
              _commentsError,
              () => _loadComments(app),
            ),
          if (_comments.isNotEmpty) _commentsSection(),
        ];
        final actions = <Widget>[
          _bangumiCollectionSection(app),
          if (widget.boardController != null && widget.boardItemKey != null)
            _localRatingSection(),
          if (_episodesLoading || _episodesError != null)
            _auxiliaryStatusSection(
              '章节',
              _episodesLoading,
              _episodesError,
              () => _loadEpisodes(app),
            ),
          if (_episodes.isNotEmpty) _episodesSection(detail),
        ];
        final footer = Text(
          '谱内评分只保存在本机；Bangumi 收藏与评分需要个人令牌，否则可点右上角在网页操作。',
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(color: context.colorScheme.onSurfaceVariant),
        );
        final left = _sectionColumn(primary);
        final right = _sectionColumn(actions);
        final layout = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: left),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: right),
                ],
              )
            : _sectionColumn([
                ...actions.take(2),
                ...primary,
                ...actions.skip(2),
              ]);

        return Center(
          child: SizedBox(
            width: constraints.maxWidth < 1120 ? constraints.maxWidth : 1120,
            height: constraints.maxHeight,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                RankumiSpace.lg,
                context.contentTopPadding + RankumiSpace.md,
                RankumiSpace.lg,
                context.bottomInset + 28,
              ),
              children: [
                _detailHero(detail, wide: wide),
                if (_error != null) ...[
                  const SizedBox(height: RankumiSpace.md),
                  _auxiliaryStatusSection('条目详情', false, _error, _load),
                ],
                if (detail.tags.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in detail.tags.take(10))
                        Chip(label: '${tag.name} ${tag.count}'),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                layout,
                const SizedBox(height: 18),
                footer,
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _auxiliaryStatusSection(
    String title,
    bool loading,
    String? error,
    VoidCallback onRetry,
  ) {
    final scheme = context.colorScheme;
    return _Section(
      title: title,
      child: loading
          ? Row(
              children: [
                const SizedBox(
                  width: 120,
                  child: LinearProgressIndicator(minHeight: 3),
                ),
                const SizedBox(width: RankumiSpace.sm),
                Text(
                  '正在加载…',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error ?? '$title暂时不可用。',
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.error),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onRetry,
                    child: const Text('重试'),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionColumn(List<Widget> sections) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final section in sections) ...[
        section,
        const SizedBox(height: RankumiSpace.md),
      ],
    ],
  );

  Widget _detailHero(BangumiSubjectDetail detail, {required bool wide}) {
    final scheme = context.colorScheme;
    final coverWidth = wide ? 164.0 : 104.0;
    final coverHeight = wide ? 232.0 : 146.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: coverWidth,
            height: coverHeight,
            child: BangumiImage(
              url: detail.coverUrl,
              logicalWidth: coverWidth,
              placeholderText: detail.displayTitle,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                detail.displayTitle,
                style: (wide ? AppTextStyle.title1 : AppTextStyle.title2).of(
                  context,
                  emphasized: true,
                ),
              ),
              if (detail.nameCn.isNotEmpty && detail.nameCn != detail.name) ...[
                const SizedBox(height: 4),
                Text(
                  detail.name,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              if (detail.score != null) ...[
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      detail.score!.toStringAsFixed(1),
                      style: AppTextStyle.largeTitle
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.primary),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          [
                            if (detail.rank != null) '#${detail.rank}',
                            if (detail.ratingTotal > 0)
                              '${detail.ratingTotal} 人评分',
                          ].join('  ·  '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 5,
                children: [
                  if (detail.platform.isNotEmpty)
                    _MetaText(text: detail.platform),
                  if (detail.date.isNotEmpty) _MetaText(text: detail.date),
                  if (detail.eps != null && detail.eps! > 0)
                    _MetaText(text: '${detail.eps} 话'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _informationSection(BangumiSubjectDetail detail) {
    final scheme = context.colorScheme;
    return _Section(
      title: '制作信息',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in detail.infobox.entries.take(14))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      entry.key,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entry.value,
                      style: AppTextStyle.caption1.of(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _charactersSection() {
    final scheme = context.colorScheme;
    return _Section(
      title: '角色',
      child: SizedBox(
        height: 152,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _characters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final character = _characters[index];
            return SizedBox(
              width: 82,
              child: PressRegion(
                onTap: () => launchUrl(
                  Uri.parse('https://bgm.tv/character/${character.id}'),
                  mode: LaunchMode.externalApplication,
                ),
                shape: AppShape.md,
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 82,
                        height: 108,
                        child: BangumiImage(
                          url: character.image,
                          logicalWidth: 82,
                          placeholderText: character.name,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      character.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2.of(context),
                    ),
                    Text(
                      character.relation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _staffSection() {
    final scheme = context.colorScheme;
    return _Section(
      title: '制作人员',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final staff in _staff.take(30))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      staff.name,
                      style: AppTextStyle.caption1.of(context),
                    ),
                  ),
                  Text(
                    staff.relation,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 从谱内条目打开时，直接改本机评分。
  Widget _localRatingSection() {
    final controller = widget.boardController!;
    final key = widget.boardItemKey!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final item = controller.board.itemByKey(key);
        if (item == null) return const SizedBox.shrink();
        return _Section(
          title: '谱内评分',
          child: Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var rate = 10; rate >= 1; rate--)
                Chip(
                  label: '$rate',
                  selected: item.effectiveRate == rate,
                  onPressed: () => controller.setRate(
                    key,
                    item.effectiveRate == rate ? null : rate,
                  ),
                ),
              Chip(
                label: '未评',
                selected: item.effectiveRate == 0,
                onPressed: () => controller.setRate(key, null),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Bangumi 收藏状态与评分；需要个人令牌（v0 API 写操作）。
  Widget _bangumiCollectionSection(AppState app) {
    final scheme = context.colorScheme;
    if (!app.bangumi.hasToken) {
      return _Section(
        title: 'Bangumi 收藏',
        child: Text(
          '用个人令牌登录后，可以直接在这里改 Bangumi 收藏状态和评分。',
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant, height: 1.5),
        ),
      );
    }
    final current = _myCollection;
    final currentType = current?.type ?? 0;
    final currentRate = current?.rate ?? 0;
    return _Section(
      title: 'Bangumi 收藏',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final entry in kBangumiCollectionTypes.entries)
                Chip(
                  label: entry.value,
                  selected: currentType == entry.key,
                  onPressed: _updatingCollection
                      ? null
                      : () => _updateCollection(
                          app,
                          type: entry.key,
                          rate: currentRate,
                        ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var rate = 10; rate >= 1; rate--)
                Chip(
                  label: '$rate',
                  selected: currentRate == rate,
                  onPressed: _updatingCollection
                      ? null
                      : () => _updateCollection(
                          app,
                          type: currentType == 0 ? 3 : currentType,
                          rate: rate,
                        ),
                ),
              Chip(
                label: '未评',
                selected: currentRate == 0,
                onPressed: _updatingCollection
                    ? null
                    : () => _updateCollection(
                        app,
                        type: currentType == 0 ? 3 : currentType,
                        rate: 0,
                      ),
              ),
            ],
          ),
          if (_collectionLoading || _updatingCollection) ...[
            const SizedBox(height: RankumiSpace.sm),
            const LinearProgressIndicator(),
          ],
          if (_collectionError != null) ...[
            const SizedBox(height: RankumiSpace.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _collectionError!,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.error),
                  ),
                ),
                TextButton(
                  onPressed: _collectionLoading
                      ? null
                      : () => _loadMyCollection(app),
                  child: const Text('重试'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '评分和收藏会同步到 Bangumi 账号。',
            style: AppTextStyle.caption2
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _ratingDistributionSection(BangumiSubjectDetail detail) {
    final scheme = context.colorScheme;
    var maxCount = 1;
    for (final count in detail.ratingCounts.values) {
      if (count > maxCount) maxCount = count;
    }
    return _Section(
      title: '评分分布 ${detail.ratingTotal} 人',
      child: Column(
        children: [
          for (var score = 10; score >= 1; score--)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$score',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final count = detail.ratingCounts[score] ?? 0;
                        final width = constraints.maxWidth * (count / maxCount);
                        return Stack(
                          children: [
                            Container(
                              height: 7,
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            Container(
                              width: width,
                              height: 7,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: 46,
                    child: Text(
                      '${detail.ratingCounts[score] ?? 0}',
                      textAlign: TextAlign.right,
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _relationsSection() {
    final scheme = context.colorScheme;
    return _Section(
      title: '关联条目',
      child: SizedBox(
        height: 184,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _relations.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final relation = _relations[index];
            return SizedBox(
              width: 92,
              child: PressRegion(
                onTap: () => BaseNavigator.push<void>(
                  context,
                  SubjectDetailPage(
                    subjectId: relation.id,
                    initialTitle: relation.displayTitle,
                  ),
                ),
                shape: AppShape.md,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 92,
                        height: 128,
                        child: BangumiImage(
                          url: relation.coverUrl,
                          logicalWidth: 92,
                          placeholderText: relation.displayTitle,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      relation.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2.of(context),
                    ),
                    Text(
                      relation.relation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _commentsSection() {
    final scheme = context.colorScheme;
    return _Section(
      title: '短评',
      child: Column(
        children: [
          for (final comment in _comments.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 30,
                      height: 30,
                      child: BangumiImage(
                        url: comment.avatar,
                        logicalWidth: 30,
                        placeholderText: comment.displayName,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                comment.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.caption1
                                    .of(context)
                                    .copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (comment.rate > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '${comment.rate} 分',
                                style: AppTextStyle.caption2
                                    .of(context)
                                    .copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ],
                        ),
                        if (comment.comment.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            comment.comment.trim(),
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(height: 1.55),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _episodesSection(BangumiSubjectDetail detail) {
    final scheme = context.colorScheme;
    final groups = <int, List<BangumiEpisode>>{0: [], 1: [], 2: [], 3: []};
    for (final episode in _episodes) {
      (groups[episode.type] ??= []).add(episode);
    }
    final labels = {0: '章节', 1: 'SP', 2: 'OP', 3: 'ED'};
    return _Section(
      title: '章节 ${_episodes.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final type in [0, 1, 2, 3])
            if (groups[type]!.isNotEmpty) ...[
              if (type != 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Text(
                    labels[type]!,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              for (final episode
                  in (type == 0 && !_showAllEpisodes
                      ? groups[type]!.take(24)
                      : groups[type]!))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          _episodeNumber(episode),
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              episode.displayName,
                              style: AppTextStyle.caption1.of(context),
                            ),
                            Text(
                              [
                                if (episode.name.isNotEmpty &&
                                    episode.nameCn.isNotEmpty)
                                  episode.name,
                                if (episode.airDate.isNotEmpty) episode.airDate,
                                if (episode.duration.isNotEmpty)
                                  episode.duration,
                              ].join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          if (!_showAllEpisodes && groups[0]!.length > 24)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _showAllEpisodes = true),
                child: Text('显示全部 ${groups[0]!.length} 话'),
              ),
            ),
        ],
      ),
    );
  }

  static String _episodeNumber(BangumiEpisode episode) {
    final sort = episode.sort;
    if (sort == sort.roundToDouble()) return '${sort.toInt()}';
    return sort.toStringAsFixed(1);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.card.colorOf(scheme),
      shape: AppShape.lg,
      child: Padding(
        padding: const EdgeInsets.all(RankumiSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
            const SizedBox(height: RankumiSpace.sm),
            child,
          ],
        ),
      ),
    );
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyle.caption1
          .of(context)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}

class _DetailLoading extends StatelessWidget {
  const _DetailLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(width: 220, child: LinearProgressIndicator()),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.error),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
