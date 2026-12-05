import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/constants.dart';
import '../../core/cover_url.dart';
import '../../core/debouncer.dart';
import '../../data/cover_cache.dart';
import '../../data/models/anime_ref.dart';
import '../../data/models/board.dart';
import '../../data/models/tier.dart';
import '../../state/board_controller.dart';
import '../dialogs.dart';
import '../glyphs.dart';
import '../theme.dart';
import '../widgets/item_sheet.dart';
import '../widgets/poster_card.dart';

/// 大谱工作台：搜索、筛选、多选批量操作、自动预排和逐张快速分拣。
///
/// 四种视图各自只负责「看」，这个页面负责「改」，避免把几百个条目
/// 的批量操作塞进拖拽交互里。
class OrganizePage extends StatefulWidget {
  const OrganizePage({super.key, required this.controller});

  final BoardController controller;

  @override
  State<OrganizePage> createState() => _OrganizePageState();
}

enum _FilterKind { all, unassigned, unrated, tier }

class _OrganizePageState extends State<OrganizePage> {
  final _search = TextEditingController();
  final _searchDebounce = Debouncer(const Duration(milliseconds: 200));
  final _selected = <String>{};

  _FilterKind _filter = _FilterKind.all;
  String? _tierFilterId;
  String? _notice;
  Timer? _noticeTimer;

  bool _triage = false;
  final _triageQueue = <String>[];
  final _triageSkipped = <String>[];
  int _triageDone = 0;

  BoardController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _search
      ..removeListener(_onSearchChanged)
      ..dispose();
    _searchDebounce.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce.run(() {
      if (mounted) setState(() {});
    });
  }

  void _flash(String message) {
    if (!mounted) return;
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  // ------------------------------------------------------------ 过滤

  bool _matchesFilter(BoardItem item) {
    switch (_filter) {
      case _FilterKind.all:
        return true;
      case _FilterKind.unassigned:
        return item.tierId == null;
      case _FilterKind.unrated:
        return item.effectiveRate == 0;
      case _FilterKind.tier:
        return item.tierId == _tierFilterId;
    }
  }

  List<BoardItem> get _visible {
    final query = _search.text.trim().toLowerCase();
    return _controller.board.items.where((item) {
      if (!_matchesFilter(item)) return false;
      if (query.isEmpty) return true;
      final titles = <String>[
        item.ref.displayTitle,
        item.ref.title,
        if (item.ref.titleCn != null) item.ref.titleCn!,
        ...item.ref.aliases,
      ];
      return titles.any((title) => title.toLowerCase().contains(query));
    }).toList();
  }

  void _setFilter(_FilterKind kind, {String? tierId}) {
    setState(() {
      _filter = kind;
      _tierFilterId = tierId;
    });
  }

  void _clearFilters() {
    setState(() {
      _filter = _FilterKind.all;
      _tierFilterId = null;
      _search.clear();
    });
  }

  // ------------------------------------------------------------ 选择

  void _toggle(String key) {
    setState(() {
      if (!_selected.remove(key)) _selected.add(key);
    });
  }

  void _toggleAllVisible() {
    final keys = _visible.map((item) => item.ref.key).toSet();
    final allSelected = keys.isNotEmpty && keys.every(_selected.contains);
    setState(() {
      if (allSelected) {
        _selected.removeAll(keys);
      } else {
        _selected.addAll(keys);
      }
    });
  }

  void _clearSelection() => setState(_selected.clear);

  // ------------------------------------------------------------ 批量操作

  Future<void> _bulkMove() async {
    final value = await showFloatingDialog<String>(
      context: context,
      child: _TierPickerDialog(tiers: _controller.board.tiers, title: '移到哪个档位'),
    );
    if (value == null) return;
    final tierId = value == _TierPickerDialog.unassigned ? null : value;
    final count = _controller.moveItemsToTier(_selected, tierId);
    _flash(count == 0 ? '没有需要移动的条目' : '已移动 $count 部');
  }

  Future<void> _bulkRate() async {
    final rate = await showFloatingDialog<int>(
      context: context,
      child: const _RatePickerDialog(title: '设置个人评分'),
    );
    if (rate == null) return;
    final count = _controller.setRateMany(_selected, rate == 0 ? null : rate);
    _flash(count == 0 ? '评分没有变化' : '已更新 $count 部');
  }

  Future<void> _bulkRemove() async {
    final confirmed = await confirmDialog(
      context,
      title: '移除 ${_selected.length} 部？',
      message: '会从这张谱里移除，可以用撤销恢复。',
      confirm: '移除',
      destructive: true,
    );
    if (!confirmed) return;
    final count = _controller.removeItems(_selected);
    _clearSelection();
    _flash('已移除 $count 部');
  }

  Future<void> _autoTier() async {
    final confirmed = await confirmDialog(
      context,
      title: '按评分自动预分档？',
      message:
          '把有 Bangumi / B 站评分的条目按分数从高到低均分到现有档位，'
          '未评分的留在「未分级」。会覆盖当前分档，但可以撤销。',
      confirm: '开始预分档',
    );
    if (!confirmed) return;
    final count = _controller.autoAssignTiersByScore();
    _flash(count == 0 ? '没有可用的评分，先补评分或填充收藏评分' : '已预分档 $count 部');
  }

  void _autoRank() {
    final count = _controller.autoRankByScore();
    _flash(count == 0 ? '顺序已经是评分从高到低' : '已按评分重排 $count 部');
  }

  void _fillRates() {
    final count = _controller.fillRatesFromCollection();
    _flash(count == 0 ? '没有可填充的 Bangumi 收藏评分' : '已填充 $count 部');
  }

  // ------------------------------------------------------------ 快速分拣

  void _startTriage() {
    final queue = _controller.board.items
        .where((item) => item.tierId == null)
        .map((item) => item.ref.key)
        .toList();
    if (queue.isEmpty) {
      _flash('没有未分级的条目，先去「批量操作」里清空分档或添加新番');
      return;
    }
    setState(() {
      _triage = true;
      _triageDone = 0;
      _triageSkipped.clear();
      _triageQueue
        ..clear()
        ..addAll(queue);
    });
  }

  void _endTriage() {
    setState(() => _triage = false);
    _flash('本轮分拣完成 $_triageDone 部');
  }

  BoardItem? get _triageItem {
    while (_triageQueue.isNotEmpty) {
      final item = _controller.board.itemByKey(_triageQueue.first);
      if (item != null && item.tierId == null) return item;
      _triageQueue.removeAt(0);
    }
    return null;
  }

  void _assignTriage(BoardItem item, String? tierId) {
    _controller.moveItemsToTier([item.ref.key], tierId);
    setState(() {
      _triageQueue.remove(item.ref.key);
      _triageDone++;
    });
  }

  void _skipTriage(BoardItem item) {
    setState(() {
      _triageQueue.remove(item.ref.key);
      _triageSkipped.add(item.ref.key);
    });
  }

  void _resumeSkipped() {
    setState(() {
      _triageQueue
        ..clear()
        ..addAll(_triageSkipped);
      _triageSkipped.clear();
    });
  }

  // ------------------------------------------------------------ 页面

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final board = _controller.board;
        return PrismScaffold(
          bar: PreferredSize(
            preferredSize: const Size.fromHeight(pageToolbarHeight),
            child: AppBar(
              leading: IconButton(
                tooltip: '返回',
                icon: const GlyphIcon(Glyphs.chevronBack),
                onPressed: () => Navigator.of(context).pop(),
              ),
              title: Text(_triage ? '快速分拣' : '批量整理'),
              actions: [
                if (_triage)
                  TextButton(onPressed: _endTriage, child: const Text('结束'))
                else
                  TextButton(
                    onPressed: _selected.isEmpty ? null : _clearSelection,
                    child: Text(
                      _selected.isEmpty ? '多选' : '已选 ${_selected.length}',
                    ),
                  ),
              ],
            ),
          ),
          footInset: _triage || _selected.isEmpty ? 0 : 72,
          foot: _triage || _selected.isEmpty ? null : _bulkBar(context),
          body: _triage ? _triageBody(context) : _listBody(context, board),
        );
      },
    );
  }

  Widget _listBody(BuildContext context, Board board) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final visible = _visible;
        return Center(
          child: SizedBox(
            width: constraints.maxWidth < 980 ? constraints.maxWidth : 980,
            height: constraints.maxHeight,
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(
                14,
                context.contentTopPadding + 8,
                14,
                context.bottomInset + (_selected.isEmpty ? 24 : 92),
              ),
              itemCount: visible.length + (visible.isEmpty ? 2 : 1),
              itemBuilder: (context, index) {
                if (index == 0) return _header(context, board, visible);
                if (visible.isEmpty) return _emptyResults();
                final item = visible[index - 1];
                return _itemRow(context, item);
              },
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, Board board, List<BoardItem> visible) {
    final scheme = context.colorScheme;
    final unassigned = board.items.where((item) => item.tierId == null).length;
    final unrated = board.items.where((item) => item.effectiveRate == 0).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchField(controller: _search, hintText: '搜索标题、别名或原名'),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Chip(
                label: '全部 ${board.items.length}',
                selected: _filter == _FilterKind.all,
                onPressed: () => _setFilter(_FilterKind.all),
              ),
              const SizedBox(width: 6),
              Chip(
                label: '未分级 $unassigned',
                selected: _filter == _FilterKind.unassigned,
                onPressed: () => _setFilter(_FilterKind.unassigned),
              ),
              const SizedBox(width: 6),
              Chip(
                label: '未评分 $unrated',
                selected: _filter == _FilterKind.unrated,
                onPressed: () => _setFilter(_FilterKind.unrated),
              ),
              for (final tier in board.tiers) ...[
                const SizedBox(width: 6),
                Chip(
                  label: '${tier.name} ${board.itemsInTier(tier.id).length}',
                  selected:
                      _filter == _FilterKind.tier && _tierFilterId == tier.id,
                  onPressed: () =>
                      _setFilter(_FilterKind.tier, tierId: tier.id),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              onPressed: _startTriage,
              icon: const GlyphIcon(AppGlyphs.play, size: 16),
              label: const Text('快速分拣'),
            ),
            PopupAnchor(
              placement: PopupPlacement.overAnchorStart,
              targetBuilder: (open) => TonalButton(
                glyph: Glyphs.more,
                label: '更多工具',
                onPressed: open,
              ),
              popupBuilder: (_) => PopupMenu(
                items: [
                  PopupMenuItem(
                    label: '按评分自动预分档',
                    glyph: AppGlyphs.compare,
                    onPressed: _autoTier,
                  ),
                  PopupMenuItem(
                    label: '按评分重排',
                    glyph: AppGlyphs.list,
                    onPressed: _autoRank,
                  ),
                  PopupMenuItem(
                    label: '填充收藏评分',
                    glyph: AppGlyphs.star,
                    onPressed: _fillRates,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              '当前 ${visible.length} 部',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            const Spacer(),
            TextButton(
              onPressed: visible.isEmpty ? null : _toggleAllVisible,
              child: const Text('全选当前结果'),
            ),
          ],
        ),
        if (_notice != null) ...[
          const SizedBox(height: 4),
          Surface(
            color: scheme.primary.withValues(alpha: 0.10),
            shape: AppShape.sm,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                _notice!,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: scheme.primary),
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _emptyResults() {
    final hasFilters =
        _filter != _FilterKind.all || _search.text.trim().isNotEmpty;
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        RankumiSpace.md,
        RankumiSpace.xl,
        RankumiSpace.md,
        RankumiSpace.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hasFilters ? '没有符合当前条件的条目' : '这张谱还没有条目',
            textAlign: TextAlign.center,
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
          const SizedBox(height: RankumiSpace.xs),
          Text(
            hasFilters ? '试试其他关键词或清除筛选条件。' : '返回谱内添加番剧后，就可以在这里整理。',
            textAlign: TextAlign.center,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          if (hasFilters) ...[
            const SizedBox(height: RankumiSpace.md),
            OutlinedButton(
              onPressed: _clearFilters,
              child: const Text('清除搜索和筛选'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(BuildContext context, BoardItem item) {
    final scheme = context.colorScheme;
    final selected = _selected.contains(item.ref.key);
    final tier = _controller.board.tierById(item.tierId);
    final meta = <String>[
      tier?.name ?? '未分级',
      if (item.effectiveRate > 0) '${item.effectiveRate} 分',
      if (item.ref.bangumiScore != null)
        'BGM ${item.ref.bangumiScore!.toStringAsFixed(1)}',
      if (item.note != null) '有短评',
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Surface(
        color: selected
            ? scheme.primary.withValues(alpha: 0.10)
            : scheme.surface,
        shape: AppShape.sm,
        child: PressRegion(
          onTap: () => _toggle(item.ref.key),
          shape: AppShape.sm,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (_) => _toggle(item.ref.key),
                ),
                _MiniCover(ref: item.ref),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.ref.displayTitle,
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
                IconButton(
                  tooltip: '条目详情',
                  icon: const GlyphIcon(Glyphs.more, size: 19),
                  onPressed: () => showItemSheet(context, _controller, item),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bulkBar(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + context.bottomInset),
        child: Row(
          children: [
            Text(
              '已选 ${_selected.length} 部',
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
            const SizedBox(width: 6),
            TextButton(onPressed: _clearSelection, child: const Text('清空')),
            const Spacer(),
            PopupAnchor(
              targetBuilder: (open) => FilledButton.icon(
                onPressed: open,
                icon: const GlyphIcon(AppGlyphs.edit, size: 16),
                label: const Text('批量操作'),
              ),
              popupBuilder: (_) => PopupMenu(
                items: [
                  PopupMenuItem(
                    label: '移到档位',
                    glyph: AppGlyphs.tier,
                    onPressed: _bulkMove,
                  ),
                  PopupMenuItem(
                    label: '设置评分',
                    glyph: AppGlyphs.star,
                    onPressed: _bulkRate,
                  ),
                  PopupMenuItem(
                    label: '从谱里移除',
                    glyph: AppGlyphs.trash,
                    danger: true,
                    onPressed: _bulkRemove,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 快速分拣界面

  Widget _triageBody(BuildContext context) {
    final scheme = context.colorScheme;
    final item = _triageItem;
    if (item == null) {
      final skipped = _triageSkipped.length;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '本轮分拣完成',
                style: AppTextStyle.title2.of(context, emphasized: true),
              ),
              const SizedBox(height: 6),
              Text(
                '已处理 $_triageDone 部'
                '${skipped == 0 ? '' : '，跳过 $skipped 部'}',
                style: AppTextStyle.callout
                    .of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              if (skipped > 0)
                FilledButton(
                  onPressed: _resumeSkipped,
                  child: const Text('继续处理跳过的'),
                ),
              const SizedBox(height: 8),
              TextButton(onPressed: _endTriage, child: const Text('返回列表')),
            ],
          ),
        ),
      );
    }

    final remaining = _triageQueue.length;
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < _controller.board.tiers.length && i < 9; i++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
          ): () =>
              _assignTriage(item, _controller.board.tiers[i].id),
        const SingleActivator(LogicalKeyboardKey.space): () =>
            _skipTriage(item),
        const SingleActivator(LogicalKeyboardKey.escape): _endTriage,
      },
      child: Focus(
        autofocus: true,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            context.contentTopPadding + 8,
            20,
            context.bottomInset + 24,
          ),
          children: [
            Text(
              '剩余 $remaining 部',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Center(
              child: PosterCard(
                ref: item.ref,
                width: 180,
                rate: item.effectiveRate == 0 ? null : item.effectiveRate,
                onTap: () => showItemSheet(context, _controller, item),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                item.ref.displayTitle,
                textAlign: TextAlign.center,
                style: AppTextStyle.title3.of(context, emphasized: true),
              ),
            ),
            if (item.note != null) ...[
              const SizedBox(height: 6),
              Center(
                child: Text(
                  item.note!,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var i = 0; i < _controller.board.tiers.length; i++)
                  FilledButton(
                    onPressed: () =>
                        _assignTriage(item, _controller.board.tiers[i].id),
                    child: Text('${i + 1}. ${_controller.board.tiers[i].name}'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _skipTriage(item),
                    child: const Text('跳过'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _controller.removeItems([item.ref.key]);
                      setState(() => _triageQueue.remove(item.ref.key));
                    },
                    child: const Text('移除'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _endTriage, child: const Text('结束分拣')),
          ],
        ),
      ),
    );
  }
}

class _MiniCover extends StatelessWidget {
  const _MiniCover({required this.ref});

  final AnimeRef ref;

  @override
  Widget build(BuildContext context) {
    final url = ref.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: SizedBox(
        width: 38,
        height: 54,
        child: url == null || url.isEmpty
            ? CoverPlaceholder(title: ref.displayTitle)
            : CachedNetworkImage(
                cacheManager: rankumiCacheManager,
                imageUrl: coverUrlForWidth(url, 120),
                fit: BoxFit.cover,
                memCacheWidth: 120,
                httpHeaders: const {
                  'User-Agent': kUserAgent,
                  'Referer': kBilibiliReferer,
                },
                placeholder: (_, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
                errorWidget: (_, _, _) =>
                    CoverPlaceholder(title: ref.displayTitle),
              ),
      ),
    );
  }
}

class _TierPickerDialog extends StatelessWidget {
  const _TierPickerDialog({required this.tiers, required this.title});

  static const String unassigned = '__unassigned__';

  final List<Tier> tiers;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: title,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tier in tiers)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(tier.id),
              child: Text(tier.name),
            ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(unassigned),
            child: const Text('未分级'),
          ),
        ],
      ),
    );
  }
}

class _RatePickerDialog extends StatelessWidget {
  const _RatePickerDialog({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: title,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var rate = 10; rate >= 1; rate--)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(rate),
              child: Text('$rate'),
            ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(0),
            child: const Text('未评'),
          ),
        ],
      ),
    );
  }
}
