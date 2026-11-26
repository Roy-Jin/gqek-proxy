import 'package:prism_ui/icons/icons.dart';

/// Line glyphs drawn on a 24pt grid.
abstract final class AppGlyphs {
  static const activity = Glyph([
    GlyphBox(3.5, 3.5, 10.5, 11.5, 2),
    GlyphBox(13.5, 3.5, 20.5, 9.5, 2),
    GlyphBox(3.5, 14.5, 10.5, 20.5, 2),
    GlyphBox(13.5, 12.5, 20.5, 20.5, 2),
  ]);

  static const todo = Glyph([
    GlyphBox(3.5, 3.5, 20.5, 20.5, 3.5),
    GlyphPolyline([
      GlyphVertex(8.1, 12.2),
      GlyphVertex(11.1, 15.2, 0.4),
      GlyphVertex(16.4, 8.9),
    ], role: GlyphRole.detail),
  ]);

  static const about = Glyph([
    GlyphCircle(12, 12, 8.8),
    GlyphCircle(12, 7.6, 1.4, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12, 11.8),
      GlyphVertex(12, 16.7),
    ], role: GlyphRole.detail),
  ]);

  static const back = Glyphs.chevronBack;
}
