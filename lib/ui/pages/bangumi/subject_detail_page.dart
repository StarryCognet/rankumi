import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors.dart';
import '../../../data/models/bangumi_client.dart';
import '../../../state/app_state.dart';
import '../../glyphs.dart';
import '../../widgets/bangumi_image.dart';

class SubjectDetailPage extends StatefulWidget {
  const SubjectDetailPage({
    super.key,
    required this.subjectId,
    this.initialTitle = '',
  });

  final int subjectId;
  final String initialTitle;

  @override
  State<SubjectDetailPage> createState() => _SubjectDetailPageState();
}

class _SubjectDetailPageState extends State<SubjectDetailPage> {
  BangumiSubjectDetail? _detail;
  List<BangumiEpisode> _episodes = [];
  List<BangumiCharacter> _characters = [];
  List<BangumiStaff> _staff = [];
  bool _loading = true;
  bool _showAllEpisodes = false;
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
    final app = context.read<AppState>();
    try {
      final detail = await app.bangumi.getSubjectDetail(widget.subjectId);
      if (detail == null) throw ApiException('条目不存在或接口返回为空。');
      final results = await Future.wait<Object>([
        app.bangumi.getEpisodes(widget.subjectId),
        app.bangumi.getCharacters(widget.subjectId),
        app.bangumi.getStaff(widget.subjectId),
      ]);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _episodes = results[0] as List<BangumiEpisode>;
        _characters = results[1] as List<BangumiCharacter>;
        _staff = results[2] as List<BangumiStaff>;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '加载条目失败：$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(pageToolbarHeight),
        child: AppBar(
          leading: IconButton(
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
      body: _loading
          ? const _DetailLoading()
          : _error != null
          ? _DetailError(message: _error!, onRetry: _load)
          : _body(detail!),
    );
  }

  Widget _body(BangumiSubjectDetail detail) {
    final scheme = context.colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        context.contentTopPadding + 8,
        16,
        context.bottomInset + 28,
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 112,
                height: 160,
                child: BangumiImage(
                  url: detail.coverUrl,
                  logicalWidth: 112,
                  placeholderText: detail.displayTitle,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail.displayTitle,
                    style: AppTextStyle.title2.of(context, emphasized: true),
                  ),
                  if (detail.nameCn.isNotEmpty &&
                      detail.nameCn != detail.name) ...[
                    const SizedBox(height: 4),
                    Text(
                      detail.name,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (detail.score != null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          detail.score!.toStringAsFixed(1),
                          style: AppTextStyle.title1
                              .of(context, emphasized: true)
                              .copyWith(color: scheme.primary),
                        ),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${detail.rank != null ? '#${detail.rank} · ' : ''}'
                            '${detail.ratingTotal} 人评分',
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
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
        ),
        if (detail.tags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final tag in detail.tags.take(10))
                Chip(label: '${tag.name} ${tag.count}'),
            ],
          ),
        ],
        const SizedBox(height: 14),
        _Section(
          title: '简介',
          child: Text(
            detail.summary.trim().isEmpty ? '暂无简介。' : detail.summary.trim(),
            style: AppTextStyle.footnote.of(context).copyWith(height: 1.65),
          ),
        ),
        if (detail.infobox.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(
            title: '信息',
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
          ),
        ],
        if (_episodes.isNotEmpty) ...[
          const SizedBox(height: 12),
          _episodesSection(detail),
        ],
        if (_characters.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(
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
          ),
        ],
        if (_staff.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(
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
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '数据来自 Bangumi。标记进度、改评分需要个人令牌，或点右上角在网页操作。',
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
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
      title: '章节 · ${_episodes.length}',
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
                              ].join(' · '),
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
            const SizedBox(height: 8),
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
