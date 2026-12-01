import 'package:prism_ui/icons/icons.dart';

/// prism_ui 只带少量基础图标；这里补齐应用需要的线性图标。
abstract final class AppGlyphs {
  static const add = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 5),
      GlyphVertex(12, 19),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5, 12),
      GlyphVertex(19, 12),
    ], role: GlyphRole.line),
  ]);

  static const settings = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 7),
      GlyphVertex(20, 7),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4, 12),
      GlyphVertex(20, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4, 17),
      GlyphVertex(20, 17),
    ], role: GlyphRole.line),
    GlyphCircle(9, 7, 2.2, role: GlyphRole.line),
    GlyphCircle(15, 12, 2.2, role: GlyphRole.line),
    GlyphCircle(10, 17, 2.2, role: GlyphRole.line),
  ]);

  static const explore = Glyph([
    GlyphCircle(12, 12, 8.4, role: GlyphRole.line),
    GlyphPolyline(
      [
        GlyphVertex(15.8, 8.2),
        GlyphVertex(13.2, 13.2),
        GlyphVertex(8.2, 15.8),
        GlyphVertex(10.8, 10.8),
      ],
      closed: true,
      role: GlyphRole.line,
    ),
  ]);

  static const star = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 3.2),
        GlyphVertex(14.9, 9.1),
        GlyphVertex(21.4, 10),
        GlyphVertex(16.7, 14.6),
        GlyphVertex(17.8, 21),
        GlyphVertex(12, 18),
        GlyphVertex(6.2, 21),
        GlyphVertex(7.3, 14.6),
        GlyphVertex(2.6, 10),
        GlyphVertex(9.1, 9.1),
      ],
      closed: true,
      role: GlyphRole.line,
    ),
  ]);

  static const trash = Glyph([
    GlyphPolyline([
      GlyphVertex(4.5, 7),
      GlyphVertex(19.5, 7),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 7),
      GlyphVertex(9.2, 4.6),
      GlyphVertex(14.8, 4.6),
      GlyphVertex(14.8, 7),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(6.6, 7),
      GlyphVertex(7.6, 20),
      GlyphVertex(16.4, 20),
      GlyphVertex(17.4, 7),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10.4, 10.2),
      GlyphVertex(10.6, 16.8),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(13.6, 10.2),
      GlyphVertex(13.4, 16.8),
    ], role: GlyphRole.detail),
  ]);

  static const refresh = Glyph([
    GlyphPath('M20 12a8 8 0 1 1-2.34-5.66 M20 4v5h-5', role: GlyphRole.line),
  ]);

  static const qr = Glyph([
    GlyphPath('M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z', role: GlyphRole.line),
    GlyphPath(
      'M14 14h2v2h-2z M18 14h2v2h-2z M14 18h2v2h-2z M18 18h2v2h-2z',
      role: GlyphRole.detail,
      solid: true,
    ),
  ]);

  static const home = Glyph([
    GlyphPolyline([
      GlyphVertex(3.5, 11),
      GlyphVertex(12, 4),
      GlyphVertex(20.5, 11),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.8, 9.6),
      GlyphVertex(5.8, 20),
      GlyphVertex(18.2, 20),
      GlyphVertex(18.2, 9.6),
    ], role: GlyphRole.line),
  ]);

  static const exportArrow = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 15.5),
      GlyphVertex(12, 3.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.2, 8.2),
      GlyphVertex(12, 3.5),
      GlyphVertex(16.8, 8.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5, 15),
      GlyphVertex(5, 20),
      GlyphVertex(19, 20),
      GlyphVertex(19, 15),
    ], role: GlyphRole.line),
  ]);

  static const importArrow = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 3.5),
      GlyphVertex(12, 15.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.2, 10.8),
      GlyphVertex(12, 15.5),
      GlyphVertex(16.8, 10.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5, 15),
      GlyphVertex(5, 20),
      GlyphVertex(19, 20),
      GlyphVertex(19, 15),
    ], role: GlyphRole.line),
  ]);

  static const edit = Glyph([
    GlyphPolyline([
      GlyphVertex(15.5, 4.5),
      GlyphVertex(19.5, 8.5),
      GlyphVertex(8.5, 19.5),
      GlyphVertex(4.5, 19.5),
      GlyphVertex(4.5, 15.5),
      GlyphVertex(15.5, 4.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.5, 6.5),
      GlyphVertex(17.5, 10.5),
    ], role: GlyphRole.detail),
  ]);

  static const compare = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 7.5),
      GlyphVertex(18, 7.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14, 3.5),
      GlyphVertex(18, 7.5),
      GlyphVertex(14, 11.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20, 16.5),
      GlyphVertex(6, 16.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(10, 12.5),
      GlyphVertex(6, 16.5),
      GlyphVertex(10, 20.5),
    ], role: GlyphRole.line),
  ]);

  static const undo = Glyph([
    GlyphPath('M9 6 4 11l5 5 M4 11h9a6.5 6.5 0 0 1 0 13', role: GlyphRole.line),
  ]);

  static const redo = Glyph([
    GlyphPath(
      'M15 6l5 5-5 5 M20 11h-9a6.5 6.5 0 0 0 0 13',
      role: GlyphRole.line,
    ),
  ]);

  static const play = Glyph([
    GlyphPolyline(
      [GlyphVertex(7.5, 4.5), GlyphVertex(19.5, 12), GlyphVertex(7.5, 19.5)],
      closed: true,
      role: GlyphRole.line,
    ),
  ]);

  static const skip = Glyph([
    GlyphPolyline(
      [GlyphVertex(6, 5.5), GlyphVertex(16, 12), GlyphVertex(6, 18.5)],
      closed: true,
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(18.5, 5.5),
      GlyphVertex(18.5, 18.5),
    ], role: GlyphRole.line),
  ]);

  static const list = Glyph([
    GlyphCircle(5.5, 6.5, 1.1),
    GlyphCircle(5.5, 12, 1.1),
    GlyphCircle(5.5, 17.5, 1.1),
    GlyphPolyline([
      GlyphVertex(9, 6.5),
      GlyphVertex(20, 6.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9, 12),
      GlyphVertex(20, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9, 17.5),
      GlyphVertex(20, 17.5),
    ], role: GlyphRole.line),
  ]);

  static const grid = Glyph([
    GlyphBox(4, 4, 11, 11, 2),
    GlyphBox(13, 4, 20, 11, 2),
    GlyphBox(4, 13, 11, 20, 2),
    GlyphBox(13, 13, 20, 20, 2),
  ]);

  static const tier = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 6.5),
      GlyphVertex(20, 6.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4, 12),
      GlyphVertex(14, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4, 17.5),
      GlyphVertex(10, 17.5),
    ], role: GlyphRole.line),
  ]);

  static const person = Glyph([
    GlyphCircle(12, 8.2, 3.6, role: GlyphRole.line),
    GlyphPath('M4.5 20.5a7.5 7.5 0 0 1 15 0', role: GlyphRole.line),
  ]);

  static const link = Glyph([
    GlyphPath(
      'M10.2 13.8a4.2 4.2 0 0 0 6 0l2.1-2.1a4.2 4.2 0 0 0-6-6l-1 1 '
      'M13.8 10.2a4.2 4.2 0 0 0-6 0l-2.1 2.1a4.2 4.2 0 0 0 6 6l1-1',
      role: GlyphRole.line,
    ),
  ]);

  static const lock = Glyph([
    GlyphBox(5.5, 10.5, 18.5, 20.5, 2.4),
    GlyphPath('M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5', role: GlyphRole.line),
  ]);

  static const info = Glyph([
    GlyphCircle(12, 12, 8.5, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 11),
      GlyphVertex(12, 16.5),
    ], role: GlyphRole.line),
    GlyphCircle(12, 8.1, 0.95),
  ]);

  static const up = Glyph([
    GlyphPolyline([
      GlyphVertex(6, 14.5),
      GlyphVertex(12, 8.5),
      GlyphVertex(18, 14.5),
    ], role: GlyphRole.line),
  ]);

  static const down = Glyph([
    GlyphPolyline([
      GlyphVertex(6, 9.5),
      GlyphVertex(12, 15.5),
      GlyphVertex(18, 9.5),
    ], role: GlyphRole.line),
  ]);
}
