import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../core/constants.dart';
import '../../data/models/board.dart';
import 'board_layout.dart';

/// 用 Canvas + TextPainter 把版式画成位图。不依赖任何 Widget 树，
/// 因此导出结果和窗口尺寸、系统缩放无关。
class ExportRenderer {
  static const _darkBg = Color(0xFF0E0F12);
  static const _darkLine = Color(0xFF2A2E37);
  static const _lightBg = Color(0xFFF6F4EF);
  static const _lightLine = Color(0xFFE6E1D8);
  static const _textLight = Color(0xFFF2F3F5);
  static const _textMuted = Color(0xFF9AA0AA);
  static const _textDark = Color(0xFF1B1C1F);
  static const _coral = Color(0xFFFF7A59);
  static const int _coralValue = 0xFFFF7A59;
  static const _amber = Color(0xFFFFC857);
  static const _white = Color(0xFFFFFFFF);

  static Future<List<ui.Image>> renderPages({
    required Board board,
    required ExportPlan plan,
    required Map<String, ui.Image> covers,
  }) async {
    final images = <ui.Image>[];
    try {
      for (final page in plan.pages) {
        images.add(
          await renderPage(
            board: board,
            page: page,
            scale: plan.scale,
            covers: covers,
          ),
        );
      }
      return images;
    } catch (_) {
      for (final image in images) {
        image.dispose();
      }
      rethrow;
    }
  }

  /// 只渲染一页。导出服务逐页编码并立刻释放，避免多页长图同时占内存。
  static Future<ui.Image> renderPage({
    required Board board,
    required ExportPageLayout page,
    required double scale,
    required Map<String, ui.Image> covers,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _paintPage(canvas, page, board, scale, covers);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      page.width.round().clamp(1, 20000),
      page.height.round().clamp(1, 40000),
    );
    picture.dispose();
    return image;
  }

  static void _paintPage(
    Canvas canvas,
    ExportPageLayout page,
    Board board,
    double scale,
    Map<String, ui.Image> covers,
  ) {
    final dark = board.style.dark;
    final size = Size(page.width, page.height);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? _darkBg : _lightBg,
    );

    // 顶部珊瑚橙 → 暖金渐变条，和 App 内视觉一致。
    canvas.drawRect(
      Rect.fromLTWH(0, 0, page.width, 6 * scale),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(page.width, 0),
          const [_coral, _amber],
        ),
    );

    if (page.titleRect != null) {
      _text(
        canvas,
        board.title,
        page.titleRect!,
        fontSize: 48 * scale,
        weight: FontWeight.w800,
        color: dark ? _textLight : _textDark,
        align: TextAlign.left,
        alignTop: true,
        maxLines: 1,
        ellipsis: true,
      );
    }
    if (page.subtitleRect != null && board.subtitle.trim().isNotEmpty) {
      _text(
        canvas,
        board.subtitle,
        page.subtitleRect!,
        fontSize: 20 * scale,
        color: dark ? _textMuted : const Color(0x99000000),
        align: TextAlign.left,
        alignTop: true,
        maxLines: 1,
        ellipsis: true,
      );
    }

    for (final section in page.sections) {
      _paintSectionLabel(canvas, section, board, scale);
      for (final card in section.cards) {
        _paintCard(canvas, card, board, scale, covers);
      }
    }

    if (page.watermarkRect != null) {
      _text(
        canvas,
        '$kAppChineseName · $kAppName',
        page.watermarkRect!,
        fontSize: 17 * scale,
        color: (dark ? _textMuted : _textDark).withValues(alpha: 0.5),
        align: TextAlign.right,
      );
    }
  }

  static void _paintSectionLabel(
    Canvas canvas,
    ExportSectionLayout section,
    Board board,
    double scale,
  ) {
    final rect = section.labelRect;
    if (rect == null) return;
    final dark = board.style.dark;
    final color = Color(section.colorValue ?? _coralValue);
    if (section.tierStyle) {
      canvas.save();
      canvas.clipRect(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(12 * scale)),
        Paint()..color = color,
      );
      _text(
        canvas,
        section.label ?? '',
        rect,
        fontSize: 20 * scale,
        weight: FontWeight.w900,
        color: _white,
        maxLines: 2,
        ellipsis: true,
      );
      canvas.restore();
      return;
    }

    final dotSize = 13 * scale;
    final dot = Rect.fromLTWH(
      rect.left,
      rect.center.dy - dotSize / 2,
      dotSize,
      dotSize,
    );
    canvas.drawOval(dot, Paint()..color = color);
    _text(
      canvas,
      section.label ?? '',
      Rect.fromLTWH(
        rect.left + dotSize + 8 * scale,
        rect.top,
        rect.width - dotSize - 8 * scale,
        rect.height,
      ),
      fontSize: 18 * scale,
      weight: FontWeight.w700,
      color: dark ? _textLight : _textDark,
      align: TextAlign.left,
      maxLines: 1,
      ellipsis: true,
    );
  }

  static void _paintCard(
    Canvas canvas,
    ExportCardLayout card,
    Board board,
    double scale,
    Map<String, ui.Image> covers,
  ) {
    final dark = board.style.dark;
    final item = board.itemByKey(card.key);
    final radius = board.style.radius.clamp(0, 32) * scale;
    final rrect = RRect.fromRectAndRadius(
      card.coverRect,
      Radius.circular(radius),
    );

    canvas.save();
    canvas.clipRRect(rrect);
    final cover = covers[card.key];
    if (cover != null) {
      canvas.drawImageRect(
        cover,
        _coverSource(cover, card.coverRect.size),
        card.coverRect,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else {
      canvas.drawRect(
        card.coverRect,
        Paint()
          ..shader = ui.Gradient.linear(
            card.coverRect.topLeft,
            card.coverRect.bottomRight,
            const [Color(0xFF2A2030), Color(0xFF3B2620)],
          ),
      );
      final title = item?.ref.displayTitle ?? '';
      final initial = title.isEmpty
          ? '番'
          : String.fromCharCode(title.runes.first);
      _text(
        canvas,
        initial,
        card.coverRect,
        fontSize: card.coverRect.width * 0.34,
        weight: FontWeight.w800,
        color: _white.withValues(alpha: 0.28),
      );
    }
    canvas.restore();

    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, scale)
        ..color = dark ? _darkLine : _lightLine,
    );

    if (card.rank != null && board.style.showRank) {
      final label = '${card.rank}';
      final badgeWidth = label.length * 10 * scale + 16 * scale;
      final badge = Rect.fromLTWH(
        card.coverRect.left + 7 * scale,
        card.coverRect.top + 7 * scale,
        badgeWidth,
        24 * scale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badge, Radius.circular(7 * scale)),
        Paint()
          ..color = card.rank! <= 3
              ? _coral
              : (_darkBg.withValues(alpha: 0.72)),
      );
      _text(
        canvas,
        label,
        badge,
        fontSize: 15 * scale,
        weight: FontWeight.w800,
        color: _white,
      );
    }

    if (board.style.showScore && card.rate != null && card.rate! > 0) {
      final label = '${card.rate}';
      final badgeWidth = label.length * 10 * scale + 16 * scale;
      final badge = Rect.fromLTWH(
        card.coverRect.right - badgeWidth - 7 * scale,
        card.coverRect.bottom - 25 * scale - 7 * scale,
        badgeWidth,
        25 * scale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(badge, Radius.circular(7 * scale)),
        Paint()..color = _amber,
      );
      _text(
        canvas,
        label,
        badge,
        fontSize: 14.5 * scale,
        weight: FontWeight.w800,
        color: _textDark,
      );
    }

    if (item == null) return;

    if (board.style.showTitle) {
      _text(
        canvas,
        item.ref.displayTitle,
        card.titleRect,
        fontSize: 15.5 * scale,
        weight: FontWeight.w600,
        color: dark ? _textLight : _textDark,
        align: TextAlign.left,
        alignTop: true,
        maxLines: 2,
        ellipsis: true,
      );
    }

    final note = item.note?.trim();
    if (card.noteRect != null && note != null && note.isNotEmpty) {
      _text(
        canvas,
        note,
        card.noteRect!,
        fontSize: 12 * scale,
        color: dark ? _textMuted : const Color(0x99000000),
        align: TextAlign.left,
        alignTop: true,
        maxLines: 1,
        ellipsis: true,
      );
    }

    if (card.scoreRect != null) {
      final bangumi = item.ref.bangumiScore;
      final bilibili = item.ref.bilibiliScore;
      if (bangumi != null || bilibili != null) {
        final prefix = bangumi != null ? 'BGM' : 'B站';
        final score = (bangumi ?? bilibili)!.toStringAsFixed(1);
        _text(
          canvas,
          '$prefix $score',
          card.scoreRect!,
          fontSize: 12.5 * scale,
          color: dark ? _textMuted : const Color(0x99000000),
          align: TextAlign.left,
          alignTop: true,
          maxLines: 1,
          ellipsis: true,
        );
      }
    }
  }

  static Rect _coverSource(ui.Image image, Size target) {
    final imageAspect = image.width / image.height;
    final targetAspect = target.width / target.height;
    if (imageAspect > targetAspect) {
      final width = image.height * targetAspect;
      return Rect.fromLTWH(
        (image.width - width) / 2,
        0,
        width,
        image.height.toDouble(),
      );
    }
    final height = image.width / targetAspect;
    return Rect.fromLTWH(
      0,
      (image.height - height) / 2,
      image.width.toDouble(),
      height,
    );
  }

  static void _text(
    Canvas canvas,
    String text,
    Rect rect, {
    required double fontSize,
    FontWeight weight = FontWeight.w500,
    required Color color,
    TextAlign align = TextAlign.center,
    int? maxLines,
    bool ellipsis = false,
    bool alignTop = false,
  }) {
    if (text.isEmpty || rect.width <= 0) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1.3,
          fontFamilyFallback: kCjkFallback,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: ellipsis ? '…' : null,
    )..layout(maxWidth: rect.width);
    final dx = switch (align) {
      TextAlign.left => rect.left,
      TextAlign.right => rect.right - painter.width,
      _ => rect.left + (rect.width - painter.width) / 2,
    };
    final dy = alignTop
        ? rect.top
        : rect.top + (rect.height - painter.height) / 2;
    painter.paint(canvas, Offset(dx, dy));
    painter.dispose();
  }
}
