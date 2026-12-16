import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:prism_ui/prism_ui.dart';

import '../core/ui/design/components.dart';
import '../core/ui/design/subtitles.dart';
import 'l10n/app_localizations.dart';
import 'pages/root_gate.dart';
import 'theme/app_appearance.dart';
import 'theme/app_theme.dart';

/// prism_ui entry point, replacing MaterialApp.router.
///
/// Everything visual — seed colour, colour style, brightness, text scale and
/// whether the panes draw liquid glass — comes from [appAppearanceProvider], so
/// the settings page can repaint the whole app without a restart.
class GqekApp extends ConsumerWidget {
  const GqekApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppAppearance appearance = ref.watch(appAppearanceProvider);
    // The wallpaper's palette, read once before the first frame in main():
    // Android 12+ answers with a light and a dark seed, desktop with one accent.
    final SystemSeeds seeds =
        ref.watch(systemSeedsProvider).value ?? noSystemSeeds;
    final Widget app = PrismApp(
      navigatorKey: rootNavigatorKey,
      title: '赣青二课代理平台',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(
        appearance,
        systemSeed: seeds.seedOf(Brightness.light),
      ),
      darkTheme: AppTheme.dark(
        appearance,
        systemSeed: seeds.seedOf(Brightness.dark),
      ),
      themeMode: switch (appearance.themeMode) {
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.system => ThemeMode.system,
      },
      textScale: appearance.customTextScale ? appearance.textScale : null,
      minTextScale: minAppTextScale,
      maxTextScale: maxAppTextScale,
      liquidGlass: switch (appearance.glass) {
        AppGlass.off => null,
        AppGlass.standard => LiquidGlassQuality.standard,
        AppGlass.ultra => LiquidGlassQuality.ultra,
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
      ],
      builder: (BuildContext context, Widget? child) {
        final Size size = MediaQuery.sizeOf(context);
        // WidgetsApp defaults to its yellow double-underline error style,
        // so every page and overlay needs a real text style above it.
        return IconBackgroundScope(
          visible: appearance.showIconBackground,
          child: AppSubtitleScope(
            visible: appearance.showSubtitles,
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 14,
                color: ColorScheme.of(context).onSurface,
                decoration: TextDecoration.none,
                fontFamily: appearance.fontFamily.family,
              ),
              // Every button of the app stands on liquid glass.
              child: TonalButtonTheme(
                glass: appearance.glass.enabled,
                child: ViewScope(
                  size: size,
                  isMobile: size.width < 600,
                  child: child!,
                ),
              ),
            ),
          ),
        );
      },
      home: const RootGate(),
    );
    return app;
  }
}
