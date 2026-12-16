import 'dart:ui' show Brightness;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' show ColorStyle;

import '../../core/storage/app_storage.dart';
import '../providers/app_providers.dart';

/// The whole look of the app, in one persisted record.
///
/// A theme mode, one seed colour, the colour style the seed is grown with, how
/// much liquid glass the panes draw, the text size everything is laid out at,
/// and whether item subtitles are shown.
enum AppThemeMode {
  system,
  light,
  dark;

  String get label => switch (this) {
    AppThemeMode.system => '跟随系统',
    AppThemeMode.light => '浅色',
    AppThemeMode.dark => '深色',
  };
}

/// The seed palettes the appearance page offers.
enum AppSeed {
  green(Color(0xFF2E9E5B), '苔绿'),
  teal(Color(0xFF00A6B0), '青碧'),
  blue(Color(0xFF2F6BFF), '海蓝'),
  indigo(Color(0xFF5B5BD6), '靛青'),
  violet(Color(0xFF8B5CF6), '紫罗兰'),
  rose(Color(0xFFE8467C), '蔷薇'),
  amber(Color(0xFFE0910A), '琥珀'),
  graphite(Color(0xFF6B7280), '石墨');

  const AppSeed(this.color, this.label);

  final Color color;
  final String label;
}

/// How much glass the panes draw; [off] leaves flat surfaces.
enum AppGlass {
  off('关闭'),
  standard('标准'),
  ultra('极致');

  const AppGlass(this.label);

  final String label;

  bool get enabled => this != AppGlass.off;
}

/// Bounds the text scale slider and the app share.
const double minAppTextScale = 0.8;
const double maxAppTextScale = 1.4;

/// The font families the appearance page offers. Only names the platform can
/// resolve are listed; anything else would silently fall back.
enum AppFontFamily {
  system('默认', null),
  sansSerif('无衬线', 'sans-serif'),
  serif('衬线', 'serif'),
  monospace('等宽', 'monospace');

  const AppFontFamily(this.label, this.family);

  final String label;
  final String? family;
}

/// How the shell swaps one tab for another.
enum AppTabAnimation {
  none('关闭'),
  slide('滑动'),
  fade('淡入');

  const AppTabAnimation(this.label);

  final String label;
}

/// How the tab bar at the foot of the shell is drawn.
enum AppNavBarStyle {
  floating('悬浮'),
  docked('固定');

  const AppNavBarStyle(this.label);

  final String label;
}

class AppAppearance {
  const AppAppearance({
    this.themeMode = AppThemeMode.system,
    this.seed = AppSeed.green,
    this.colorStyle = ColorStyle.tinted,
    this.glass = AppGlass.standard,
    this.fontFamily = AppFontFamily.system,
    this.customTextScale = false,
    this.textScale = 1.0,
    this.tabAnimation = AppTabAnimation.slide,
    this.navBarStyle = AppNavBarStyle.floating,
    this.useSystemColor = false,
    this.showSubtitles = false,
    this.showIconBackground = true,
  });

  final AppThemeMode themeMode;
  final AppSeed seed;
  final ColorStyle colorStyle;
  final AppGlass glass;
  final AppFontFamily fontFamily;

  /// Takes [textScale] over the system's own scaling when enabled.
  final bool customTextScale;
  final double textScale;
  final AppTabAnimation tabAnimation;
  final AppNavBarStyle navBarStyle;

  /// Seeds the palette from the wallpaper's own accent when enabled and the
  /// platform has one; otherwise [seed] keeps its colour (苔绿 by default).
  final bool useSystemColor;

  /// Shows the hint line under list rows across the whole app.
  final bool showSubtitles;

  /// Paints the theme colour behind list row icons when enabled.
  final bool showIconBackground;

  AppAppearance copyWith({
    AppThemeMode? themeMode,
    AppSeed? seed,
    ColorStyle? colorStyle,
    AppGlass? glass,
    AppFontFamily? fontFamily,
    bool? customTextScale,
    double? textScale,
    AppTabAnimation? tabAnimation,
    AppNavBarStyle? navBarStyle,
    bool? useSystemColor,
    bool? showSubtitles,
    bool? showIconBackground,
  }) {
    return AppAppearance(
      themeMode: themeMode ?? this.themeMode,
      seed: seed ?? this.seed,
      colorStyle: colorStyle ?? this.colorStyle,
      glass: glass ?? this.glass,
      fontFamily: fontFamily ?? this.fontFamily,
      customTextScale: customTextScale ?? this.customTextScale,
      textScale: textScale ?? this.textScale,
      tabAnimation: tabAnimation ?? this.tabAnimation,
      navBarStyle: navBarStyle ?? this.navBarStyle,
      useSystemColor: useSystemColor ?? this.useSystemColor,
      showSubtitles: showSubtitles ?? this.showSubtitles,
      showIconBackground: showIconBackground ?? this.showIconBackground,
    );
  }

  factory AppAppearance.fromJson(Map<String, dynamic> json) {
    T pick<T extends Enum>(List<T> values, String? raw, T fallback) {
      for (final T value in values) {
        if (value.name == raw) return value;
      }
      return fallback;
    }

    return AppAppearance(
      themeMode: pick(
        AppThemeMode.values,
        json['themeMode'] as String?,
        AppThemeMode.system,
      ),
      seed: pick(AppSeed.values, json['seed'] as String?, AppSeed.green),
      colorStyle: pick(
        ColorStyle.values,
        json['colorStyle'] as String?,
        ColorStyle.tinted,
      ),
      glass: pick(
        AppGlass.values,
        json['glass'] as String?,
        AppGlass.standard,
      ),
      fontFamily: pick(
        AppFontFamily.values,
        json['fontFamily'] as String?,
        AppFontFamily.system,
      ),
      // Configs without these fields follow the system, the stock behaviour.
      customTextScale: json['customTextScale'] == true,
      textScale: switch (json['textScale']) {
        final num value => value
            .toDouble()
            .clamp(minAppTextScale, maxAppTextScale),
        _ => 1.0,
      },
      tabAnimation: pick(
        AppTabAnimation.values,
        json['tabAnimation'] as String?,
        AppTabAnimation.slide,
      ),
      navBarStyle: pick(
        AppNavBarStyle.values,
        json['navBarStyle'] as String?,
        AppNavBarStyle.floating,
      ),
      useSystemColor: json['useSystemColor'] == true,
      showSubtitles: json['showSubtitles'] == true,
      showIconBackground: json['showIconBackground'] != false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'themeMode': themeMode.name,
    'seed': seed.name,
    'colorStyle': colorStyle.name,
    'glass': glass.name,
    'fontFamily': fontFamily.name,
    'customTextScale': customTextScale,
    'textScale': textScale,
    'tabAnimation': tabAnimation.name,
    'navBarStyle': navBarStyle.name,
    'useSystemColor': useSystemColor,
    'showSubtitles': showSubtitles,
    'showIconBackground': showIconBackground,
  };
}

final NotifierProvider<AppAppearanceController, AppAppearance>
appAppearanceProvider =
    NotifierProvider<AppAppearanceController, AppAppearance>(
      AppAppearanceController.new,
    );

/// The wallpaper's palette: a seed per brightness where Android 12+ exposes
/// the Material You core palette, an accent colour on desktop, or nothing at
/// all where the platform offers neither.
typedef SystemSeeds = ({Color? light, Color? dark, Color? accent});

const SystemSeeds noSystemSeeds = (light: null, dark: null, accent: null);

extension SystemSeedsX on SystemSeeds {
  bool get available => light != null || dark != null || accent != null;

  /// The seed matching [brightness], falling back to the accent.
  Color? seedOf(Brightness brightness) =>
      switch (brightness) {
        Brightness.light => light,
        Brightness.dark => dark,
      } ??
      accent;
}

/// Reads the system palette once. Android answers with the core palette, from
/// which tone 40 seeds the light theme and tone 80 the dark one; desktop
/// answers with a single accent colour.
final FutureProvider<SystemSeeds> systemSeedsProvider =
    FutureProvider<SystemSeeds>((Ref ref) async {
      Color? light;
      Color? dark;
      try {
        final palette = await DynamicColorPlugin.getCorePalette();
        final int? lightArgb = palette?.primary.get(40);
        final int? darkArgb = palette?.primary.get(80);
        if (lightArgb != null) light = Color(lightArgb);
        if (darkArgb != null) dark = Color(darkArgb);
      } catch (_) {
        // Pre-Android 12 and non-Android platforms expose no core palette.
      }
      Color? accent;
      try {
        accent = await DynamicColorPlugin.getAccentColor();
      } catch (_) {
        // Android and iOS report no accent colour.
      }
      return (light: light, dark: dark, accent: accent);
    });

class AppAppearanceController extends Notifier<AppAppearance> {
  AppStorage get _storage => ref.read(appStorageProvider);

  @override
  AppAppearance build() {
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.appearanceKey);
    return AppAppearance.fromJson(json ?? <String, dynamic>{});
  }

  void setThemeMode(AppThemeMode mode) =>
      _write(state.copyWith(themeMode: mode));

  void setSeed(AppSeed seed) => _write(state.copyWith(seed: seed));

  /// Picks a fixed palette and stops following the wallpaper, in one write, as
  /// the swatch grid selects a colour rather than toggling a switch.
  void selectSeed(AppSeed seed) =>
      _write(state.copyWith(seed: seed, useSystemColor: false));

  void setColorStyle(ColorStyle style) =>
      _write(state.copyWith(colorStyle: style));

  void setGlass(AppGlass glass) => _write(state.copyWith(glass: glass));

  void setTabAnimation(AppTabAnimation animation) =>
      _write(state.copyWith(tabAnimation: animation));

  void setUseSystemColor(bool value) =>
      _write(state.copyWith(useSystemColor: value));

  /// Takes a whole appearance at once, as the appearance page commits the
  /// preview it held while it was open.
  void apply(AppAppearance value) => _write(value);

  /// Restores the stock look.
  void reset() => _write(const AppAppearance());

  void _write(AppAppearance next) {
    state = next;
    _storage.writeJson(AppStorage.appearanceKey, next.toJson());
  }
}

/// Colour style labels shown in the appearance page.
extension AppColorStyleLabel on ColorStyle {
  String get label => switch (this) {
    ColorStyle.vivid => '鲜明',
    ColorStyle.tinted => '氛围',
    ColorStyle.soft => '柔和',
    ColorStyle.monochrome => '单色',
  };
}
