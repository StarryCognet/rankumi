import 'dart:math' as math;
import 'dart:ui';

import '../../data/models/board.dart';

/// 导出卡片的位置：封面、标题、来源评分分别有独立矩形。
class ExportCardLayout {
  ExportCardLayout({
    required this.key,
    required this.coverRect,
    required this.titleRect,
    this.noteRect,
    this.scoreRect,
    this.rank,
    this.rate,
  });

  final String key;
  final Rect coverRect;
  final Rect titleRect;
  final Rect? noteRect;
  final Rect? scoreRect;
  final int? rank;
  final int? rate;
}

class ExportSectionLayout {
  ExportSectionLayout({
    this.label,
    this.colorValue,
    this.tierStyle = false,
    required this.bounds,
    this.labelRect,
    required this.cards,
  });

  final String? label;
  final int? colorValue;

  /// 分级模式：左侧一条颜色档位栏；其余模式：顶部小标题。
  final bool tierStyle;
  final Rect bounds;
  final Rect? labelRect;
  final List<ExportCardLayout> cards;
}

class ExportPageLayout {
  ExportPageLayout({
    required this.width,
    required this.height,
    required this.margin,
    this.titleRect,
    this.subtitleRect,
    required this.sections,
    this.watermarkRect,
  });

  final double width;
  final double height;
  final double margin;
  final Rect? titleRect;
  final Rect? subtitleRect;
  final List<ExportSectionLayout> sections;
  final Rect? watermarkRect;
}

class ExportPlan {
  ExportPlan({required this.width, required this.scale, required this.pages});

  final double width;
  final double scale;
  final List<ExportPageLayout> pages;

  int get pageCount => pages.length;
}

/// 把一张 Board 排成可绘制/可分页的平面图。
///
/// 编辑器预览、PNG 导出共用同一套计算；只依赖 dart:ui 的 Rect，
/// 不依赖 BuildContext，方便在测试里直接验证版式。
class BoardLayoutEngine {
  static ExportPlan build(
    Board board,
    BoardStyle style, {
    double maxPageHeight = 12000,
  }) {
    final metrics = _Metrics(style, maxPageHeight);
    final sections = _sectionsFor(board);

    final drafts = <_PageDraft>[];
    var page = _PageDraft(metrics);
    drafts.add(page);
    _addTitle(page, board, metrics);

    for (final section in sections) {
      var remaining = List<BoardItem>.of(section.items);
      var offset = 0;
      var withHeader = true;
      while (remaining.isNotEmpty) {
        final cardWidth = metrics.cardWidthFor(section.tierStyle);
        final cardHeight = metrics.cardHeight(cardWidth);
        final headerHeight = section.tierStyle
            ? metrics.tierPadding
            : (withHeader && section.label != null ? metrics.labelHeight : 0);
        final available = metrics.pageLimit - page.y - headerHeight;
        var rowsFit =
            ((available + metrics.rowGap) / (cardHeight + metrics.rowGap))
                .floor();
        if (rowsFit < 1) {
          final freshPage = page.sections.isEmpty && page.titleRect == null;
          if (freshPage) {
            // 极端设置的兜底：至少放一行，避免原地打转。
            rowsFit = 1;
          } else {
            page = _PageDraft(metrics);
            drafts.add(page);
            withHeader = true;
            continue;
          }
        }

        final capacity = rowsFit * metrics.columns;
        final take = math.min(capacity, remaining.length);
        final rowsUsed = (take / metrics.columns).ceil();
        final contentHeight =
            rowsUsed * cardHeight + (rowsUsed - 1) * metrics.rowGap;
        final sectionTop = page.y;
        final hasLabel = section.label != null;
        final sectionHeight = section.tierStyle
            ? contentHeight + metrics.tierPadding * 2
            : contentHeight +
                  (withHeader && hasLabel ? metrics.labelHeight : 0);
        final cardsTop =
            sectionTop +
            (section.tierStyle
                ? metrics.tierPadding
                : (withHeader && hasLabel ? metrics.labelHeight : 0));
        final cardsLeft =
            metrics.margin +
            (section.tierStyle ? metrics.tierLabelWidth + metrics.gap : 0);

        final cards = <ExportCardLayout>[];
        for (var i = 0; i < take; i++) {
          final row = i ~/ metrics.columns;
          final column = i % metrics.columns;
          final left = cardsLeft + column * (cardWidth + metrics.gap);
          final top = cardsTop + row * (cardHeight + metrics.rowGap);
          final coverHeight = cardWidth * metrics.coverRatio;
          final titleTop = top + coverHeight + metrics.coverGap;
          final noteTop = titleTop + metrics.titleHeight;
          final scoreTop = noteTop + metrics.noteHeight;
          cards.add(
            ExportCardLayout(
              key: remaining[i].ref.key,
              coverRect: Rect.fromLTWH(left, top, cardWidth, coverHeight),
              titleRect: Rect.fromLTWH(
                left,
                titleTop,
                cardWidth,
                metrics.titleHeight,
              ),
              noteRect: metrics.showNote
                  ? Rect.fromLTWH(
                      left,
                      noteTop,
                      cardWidth,
                      metrics.noteHeight,
                    )
                  : null,
              scoreRect: metrics.showSource
                  ? Rect.fromLTWH(
                      left,
                      scoreTop,
                      cardWidth,
                      metrics.scoreHeight,
                    )
                  : null,
              rank: section.indexed ? offset + i + 1 : null,
              rate: remaining[i].effectiveRate == 0
                  ? null
                  : remaining[i].effectiveRate,
            ),
          );
        }

        page.sections.add(
          ExportSectionLayout(
            label: section.label,
            colorValue: section.colorValue,
            tierStyle: section.tierStyle,
            bounds: Rect.fromLTWH(
              metrics.margin,
              sectionTop,
              metrics.width - metrics.margin * 2,
              sectionHeight,
            ),
            labelRect: section.tierStyle
                ? Rect.fromLTWH(
                    metrics.margin,
                    sectionTop,
                    metrics.tierLabelWidth,
                    sectionHeight,
                  )
                : (withHeader && hasLabel
                      ? Rect.fromLTWH(
                          metrics.margin,
                          sectionTop,
                          metrics.width - metrics.margin * 2,
                          metrics.labelHeight,
                        )
                      : null),
            cards: cards,
          ),
        );

        page.y = sectionTop + sectionHeight + metrics.sectionGap;
        page.contentBottom = math.max(
          page.contentBottom,
          sectionTop + sectionHeight,
        );
        offset += take;
        remaining = remaining.sublist(take);
        withHeader = false;
      }
    }

    final pages = <ExportPageLayout>[];
    for (final draft in drafts) {
      final contentBottom = draft.contentBottom > 0
          ? draft.contentBottom
          : metrics.margin;
      final height =
          contentBottom +
          metrics.margin +
          (metrics.watermark ? metrics.watermarkReserve : 0);
      pages.add(
        ExportPageLayout(
          width: metrics.width,
          height: height,
          margin: metrics.margin,
          titleRect: draft.titleRect,
          subtitleRect: draft.subtitleRect,
          sections: draft.sections,
          watermarkRect: metrics.watermark
              ? Rect.fromLTWH(
                  metrics.width - metrics.margin - 320 * metrics.scale,
                  height - metrics.margin - 4 * metrics.scale,
                  320 * metrics.scale,
                  22 * metrics.scale,
                )
              : null,
        ),
      );
    }

    return ExportPlan(width: metrics.width, scale: metrics.scale, pages: pages);
  }

  static void _addTitle(_PageDraft page, Board board, _Metrics metrics) {
    if (board.title.trim().isEmpty) return;
    final titleSize = 48 * metrics.scale;
    final titleHeight = titleSize * 1.3;
    page.titleRect = Rect.fromLTWH(
      metrics.margin,
      page.y,
      metrics.width - metrics.margin * 2,
      titleHeight,
    );
    page.y += titleHeight + 10 * metrics.scale;
    if (board.subtitle.trim().isNotEmpty) {
      final subtitleSize = 20 * metrics.scale;
      final subtitleHeight = subtitleSize * 1.4;
      page.subtitleRect = Rect.fromLTWH(
        metrics.margin,
        page.y,
        metrics.width - metrics.margin * 2,
        subtitleHeight,
      );
      page.y += subtitleHeight + 10 * metrics.scale;
    }
    page.y += 26 * metrics.scale;
    page.contentBottom = page.y;
  }

  static List<_SectionData> _sectionsFor(Board board) {
    switch (board.mode) {
      case BoardMode.tier:
        final knownTierIds = {for (final tier in board.tiers) tier.id};
        final sections = <_SectionData>[];
        for (final tier in board.tiers) {
          final items = board.items
              .where((item) => item.tierId == tier.id)
              .toList();
          if (items.isEmpty) continue;
          sections.add(
            _SectionData(
              label: tier.name,
              colorValue: tier.colorValue,
              items: items,
              indexed: false,
              tierStyle: true,
            ),
          );
        }
        final unassigned = board.items
            .where(
              (item) =>
                  item.tierId == null || !knownTierIds.contains(item.tierId),
            )
            .toList();
        if (unassigned.isNotEmpty) {
          sections.add(
            _SectionData(
              label: '未分级',
              colorValue: 0xFF495057,
              items: unassigned,
              indexed: false,
              tierStyle: true,
            ),
          );
        }
        return sections;
      case BoardMode.rank:
      case BoardMode.duel:
        return [
          _SectionData(
            label: null,
            items: List<BoardItem>.of(board.items),
            indexed: true,
            tierStyle: false,
          ),
        ];
      case BoardMode.score:
        final sections = <_SectionData>[];
        for (var rate = 10; rate >= 1; rate--) {
          final items = board.items
              .where((item) => item.effectiveRate == rate)
              .toList();
          if (items.isEmpty) continue;
          sections.add(
            _SectionData(
              label: '$rate 分',
              colorValue: _scoreColor(rate),
              items: items,
              indexed: false,
              tierStyle: false,
            ),
          );
        }
        final unrated = board.items
            .where((item) => item.effectiveRate == 0)
            .toList();
        if (unrated.isNotEmpty) {
          sections.add(
            _SectionData(
              label: '未评分',
              colorValue: 0xFF868E96,
              items: unrated,
              indexed: false,
              tierStyle: false,
            ),
          );
        }
        return sections;
    }
  }

  static int _scoreColor(int rate) => switch (rate) {
    10 => 0xFFFF6B6B,
    9 => 0xFFFF922B,
    8 => 0xFFFFC857,
    7 => 0xFF69DB7C,
    6 => 0xFF38D9A9,
    5 => 0xFF4DABF7,
    4 => 0xFF9775FA,
    3 => 0xFFF06595,
    _ => 0xFF868E96,
  };
}

class _SectionData {
  _SectionData({
    required this.label,
    required this.items,
    required this.indexed,
    required this.tierStyle,
    this.colorValue,
  });

  final String? label;
  final int? colorValue;
  final List<BoardItem> items;
  final bool indexed;
  final bool tierStyle;
}

class _PageDraft {
  _PageDraft(_Metrics metrics) : y = metrics.margin;

  double y;
  double contentBottom = 0;
  Rect? titleRect;
  Rect? subtitleRect;
  final List<ExportSectionLayout> sections = [];
}

class _Metrics {
  _Metrics(BoardStyle style, this.maxPageHeight)
    : width = style.width.clamp(720, 2400).toDouble(),
      columns = style.columns.clamp(2, 8),
      showScore = style.showScore,
      showSource = style.showSource,
      showTitle = style.showTitle,
      showNote = style.showNote,
      watermark = style.watermark,
      coverRatio = style.coverRatio.clamp(1.2, 1.6) {
    scale = width / 1080;
    final gapScale = style.gapScale.clamp(0.5, 2.0);
    margin = 56 * scale;
    gap = 14 * scale * gapScale;
    rowGap = 24 * scale * gapScale;
    coverGap = 8 * scale * gapScale;
    tierLabelWidth = 120 * scale;
    tierPadding = 14 * scale;
    labelHeight = 46 * scale;
    sectionGap = 16 * scale * gapScale;
    titleHeight = showTitle ? 15.5 * scale * 1.3 * 2 : 0;
    noteHeight = showNote ? 12 * scale * 1.35 : 0;
    scoreHeight = showSource ? 12.5 * scale * 1.45 + 4 * scale : 0;
    watermarkReserve = watermark ? 34 * scale : 0;
    pageLimit = maxPageHeight - margin - watermarkReserve;
  }

  final double maxPageHeight;
  final double width;
  final int columns;
  final bool showSource;
  final bool showTitle;
  final bool showNote;
  final double coverRatio;
  final bool showScore;
  final bool watermark;

  late final double scale;
  late final double margin;
  late final double gap;
  late final double rowGap;
  late final double coverGap;
  late final double tierLabelWidth;
  late final double tierPadding;
  late final double labelHeight;
  late final double sectionGap;
  late final double titleHeight;
  late final double noteHeight;
  late final double scoreHeight;
  late final double watermarkReserve;
  late final double pageLimit;

  double cardWidthFor(bool tierStyle) {
    final contentWidth =
        width - margin * 2 - (tierStyle ? tierLabelWidth + gap : 0);
    return (contentWidth - gap * (columns - 1)) / columns;
  }

  double cardHeight(double cardWidth) =>
      cardWidth * coverRatio +
      coverGap +
      titleHeight +
      noteHeight +
      scoreHeight;
}
