import 'dart:ui' show Brightness, Color;

import 'package:prism_ui/prism_ui.dart';

import 'app_appearance.dart';

/// Builds the prism_ui theme from one [AppAppearance] record.
///
/// The seed, colour style and brightness come from the appearance page, so
/// changing the primary colour recolours every surface, glass tint and ink at
/// once. When the platform hands us the wallpaper's accent, that colour seeds
/// the palette instead.
abstract final class AppTheme {
  static ThemeData of(
    AppAppearance appearance,
    Brightness brightness, {
    Color? systemSeed,
  }) {
    final Color seed = appearance.useSystemColor && systemSeed != null
        ? systemSeed
        : appearance.seed.color;
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
        style: appearance.colorStyle,
      ),
      fontFamily: appearance.fontFamily.family,
    );
  }

  static ThemeData light(AppAppearance appearance, {Color? systemSeed}) =>
      of(appearance, Brightness.light, systemSeed: systemSeed);

  static ThemeData dark(AppAppearance appearance, {Color? systemSeed}) =>
      of(appearance, Brightness.dark, systemSeed: systemSeed);
}
