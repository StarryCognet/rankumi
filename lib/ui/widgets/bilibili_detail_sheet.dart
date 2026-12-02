import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/sources/bilibili_api.dart';
import '../../state/app_state.dart';
import '../glyphs.dart';
import 'poster_card.dart';

/// B 站番剧详情：评分、简介、集数、地区，并提供「选中这部」。
Future<void> showBilibiliDetailSheet(
  BuildContext context,
  AnimeRef ref, {
  VoidCallback? onSelect,
}) {
  return showSheet<void>(
    context: context,
    builder: (_) => _BilibiliDetailSheet(ref: ref, onSelect: onSelect),
  );
}

class _BilibiliDetailSheet extends StatefulWidget {
  const _BilibiliDetailSheet({required this.ref, this.onSelect});

  final AnimeRef ref;
  final VoidCallback? onSelect;

  @override
  State<_BilibiliDetailSheet> createState() => _BilibiliDetailSheetState();
}

class _BilibiliDetailSheetState extends State<_BilibiliDetailSheet> {
  BilibiliDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.ref.bilibiliSeasonId;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await context.read<AppState>().bilibili.getSeason(id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        if (detail == null) _error = '没有拿到详情，可能已下架或网络受限。';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载详情失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = widget.ref;
    final scheme = context.colorScheme;
    final detail = _detail;
    final score = detail?.score ?? ref.bilibiliScore;
    return PrismScaffold(
      bar: PreferredSize(
        preferredSize: const Size.fromHeight(sheetToolbarHeight),
        child: AppBar(
          toolbarHeight: sheetToolbarHeight,
          leading: IconButton(
            icon: const GlyphIcon(Glyphs.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('B 站番剧'),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          context.contentTopPadding,
          20,
          context.bottomInset + 24,
        ),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 96,
                  height: 136,
                  child: _Cover(ref: ref),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail?.title.isNotEmpty == true
                          ? detail!.title
                          : ref.displayTitle,
                      style: AppTextStyle.headline.of(context),
                    ),
                    if (ref.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ref.subtitle,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (score != null) _Meta('B站 ${score.toStringAsFixed(1)}'),
                        if (detail?.area != null) _Meta(detail!.area!),
                        if (detail?.episodeCount != null)
                          _Meta('${detail!.episodeCount} 话'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_loading) ...[
            const SizedBox(height: 18),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: AppTextStyle.footnote.of(context).copyWith(color: scheme.error),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _load,
                child: const Text('重试'),
              ),
            ),
          ],
          if (detail?.evaluate.isNotEmpty == true) ...[
            const SizedBox(height: 18),
            Text('简介', style: AppTextStyle.headline.of(context)),
            const SizedBox(height: 6),
            Text(
              detail!.evaluate,
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant, height: 1.55),
            ),
          ],
          const SizedBox(height: 20),
          if (widget.onSelect != null)
            FilledButton.icon(
              onPressed: () {
                widget.onSelect!();
                Navigator.of(context).pop();
              },
              icon: const GlyphIcon(AppGlyphs.add, size: 17),
              label: const Text('选中这部'),
            ),
          if (ref.url != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(ref.url!),
                mode: LaunchMode.externalApplication,
              ),
              icon: const GlyphIcon(AppGlyphs.link, size: 17),
              label: const Text('打开 B 站'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    if (url == null || url.isEmpty) {
      return CoverPlaceholder(title: ref.displayTitle);
    }
    final cacheWidth = coverMemCacheWidth(context, 96);
    return CachedNetworkImage(
      cacheManager: rankumiCacheManager,
      imageUrl: coverUrlForWidth(url, cacheWidth),
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      httpHeaders: const {
        'User-Agent': kUserAgent,
        'Referer': kBilibiliReferer,
      },
      placeholder: (_, _) => CoverPlaceholder(title: ref.displayTitle),
      errorWidget: (_, _, _) => CoverPlaceholder(title: ref.displayTitle),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.text);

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
