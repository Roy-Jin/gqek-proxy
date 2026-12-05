import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/theme/app_appearance.dart';
import '../../../core/ui/design/design.dart';

/// Appearance: a live phone preview first, then one grouped section per
/// decision — mode, seed colour with its style, liquid glass, text size and
/// motion.
///
/// Changes are held in a draft and committed when the page closes: prism
/// freezes a covered page into a snapshot for the zoom transition, so
/// recolouring the app while this page is open would replay the old theme on
/// the way back.
class AppearancePage extends ConsumerStatefulWidget {
  const AppearancePage({super.key});

  @override
  ConsumerState<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends ConsumerState<AppearancePage> {
  late final AppAppearanceController _controller;
  late AppAppearance _draft;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(appAppearanceProvider.notifier);
    _draft = ref.read(appAppearanceProvider);
  }

  @override
  void dispose() {
    if (_dirty) {
      final AppAppearance next = _draft;
      // After the pop, so the return transition runs in the old theme.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _controller.apply(next),
      );
    }
    super.dispose();
  }

  void _update(AppAppearance next) {
    setState(() {
      _draft = next;
      _dirty = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppAppearance appearance = _draft;
    final ColorScheme colors = ColorScheme.of(context);
    final SystemSeeds seeds =
        ref.watch(systemSeedsProvider).value ?? noSystemSeeds;
    final bool systemColorAvailable = seeds.available;
    final Color? systemSeed = seeds.seedOf(colors.brightness);
    // A wallpaper that answers nothing leaves the fixed seed in charge.
    final bool systemColorActive = appearance.useSystemColor && systemSeed != null;
    final Brightness previewBrightness = switch (appearance.themeMode) {
      AppThemeMode.system => MediaQuery.platformBrightnessOf(context),
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
    };

    ColorScheme schemeFor(Brightness brightness) {
      final Color? wallSeed = seeds.seedOf(brightness);
      return ColorScheme.fromSeed(
        seedColor: appearance.useSystemColor && wallSeed != null
            ? wallSeed
            : appearance.seed.color,
        brightness: brightness,
        style: appearance.colorStyle,
      );
    }

    int glassLevel(AppGlass glass) => switch (glass) {
      AppGlass.off => 0,
      AppGlass.standard => 1,
      AppGlass.ultra => 2,
    };

    return AppSubpageScaffold(
      title: '外观主题',
      body: AppPageBody(
        children: <Widget>[
          ThemeLivePreview(
            colors: schemeFor(previewBrightness),
            glass: glassLevel(appearance.glass),
          ),
          AppSection(
            title: '主题模式',
            items: <Widget>[
              AppListRow(
                leading: MiniScreenThumb(
                  screen: MiniSplitScreen(
                    light: MiniScreenSketch(colors: schemeFor(Brightness.light)),
                    dark: MiniScreenSketch(colors: schemeFor(Brightness.dark)),
                  ),
                ),
                title: AppThemeMode.system.label,
                isSelected: appearance.themeMode == AppThemeMode.system,
                trailing: appearance.themeMode == AppThemeMode.system
                    ? const SelectionCheck()
                    : null,
                onTap: () =>
                    _update(appearance.copyWith(themeMode: AppThemeMode.system)),
              ),
              AppListRow(
                leading: MiniScreenThumb(
                  screen: MiniScreenSketch(colors: schemeFor(Brightness.light)),
                ),
                title: AppThemeMode.light.label,
                isSelected: appearance.themeMode == AppThemeMode.light,
                trailing: appearance.themeMode == AppThemeMode.light
                    ? const SelectionCheck()
                    : null,
                onTap: () =>
                    _update(appearance.copyWith(themeMode: AppThemeMode.light)),
              ),
              AppListRow(
                leading: MiniScreenThumb(
                  screen: MiniScreenSketch(colors: schemeFor(Brightness.dark)),
                ),
                title: AppThemeMode.dark.label,
                isSelected: appearance.themeMode == AppThemeMode.dark,
                trailing: appearance.themeMode == AppThemeMode.dark
                    ? const SelectionCheck()
                    : null,
                onTap: () =>
                    _update(appearance.copyWith(themeMode: AppThemeMode.dark)),
              ),
            ],
          ),
          AppSection(
            title: '主题色',
            items: <Widget>[
              AppSectionRow(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: <Widget>[
                      if (systemColorAvailable && systemSeed != null)
                        _Swatch(
                          color: systemSeed,
                          selected: systemColorActive,
                          eyedropper: true,
                          onTap: () => _update(
                            appearance.copyWith(useSystemColor: true),
                          ),
                        ),
                      for (final AppSeed seed in AppSeed.values)
                        _Swatch(
                          color: seed.color,
                          selected:
                              !systemColorActive && seed == appearance.seed,
                          onTap: () => _update(
                            appearance.copyWith(
                              seed: seed,
                              useSystemColor: false,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              AppOptionsRow<ColorStyle>(
                title: '配色风格',
                value: appearance.colorStyle,
                options: ColorStyle.values,
                textBuilder: (ColorStyle style) => style.label,
                onChanged: (ColorStyle style) =>
                    _update(appearance.copyWith(colorStyle: style)),
              ),
            ],
            footer: systemColorAvailable
                ? '跟随壁纸的色块会随系统取色变化，其余为固定色。'
                : '当前设备不支持系统取色，只能选固定色。',
          ),
          AppSection(
            title: '液态玻璃',
            items: <Widget>[
              for (final AppGlass glass in AppGlass.values)
                AppListRow(
                  leading: MiniScreenThumb(
                    screen: MiniScreenSketch(
                      colors: schemeFor(previewBrightness),
                      glass: glassLevel(glass),
                    ),
                  ),
                  title: glass.label,
                  isSelected: appearance.glass == glass,
                  trailing: appearance.glass == glass
                      ? const SelectionCheck()
                      : null,
                  onTap: () => _update(appearance.copyWith(glass: glass)),
                ),
            ],
            footer: '标题栏、卡片、弹层与底部导航的折射；极致最吃性能。',
          ),
          AppSection(
            title: '文字与动效',
            items: <Widget>[
              AppSegmentedTile<AppTextSize>(
                title: '字体大小',
                subtitle: '整体缩放，列表与表单一起变',
                segments: const <(AppTextSize, String)>[
                  (AppTextSize.small, '小'),
                  (AppTextSize.standard, '标准'),
                  (AppTextSize.large, '大'),
                  (AppTextSize.huge, '特大'),
                ],
                value: appearance.textSize,
                onChanged: (AppTextSize size) =>
                    _update(appearance.copyWith(textSize: size)),
              ),
              AppSegmentedTile<AppTabAnimation>(
                title: '选项卡动画',
                subtitle: '活动、待办、关于之间的切换方式',
                segments: const <(AppTabAnimation, String)>[
                  (AppTabAnimation.none, '关闭'),
                  (AppTabAnimation.slide, '滑动'),
                  (AppTabAnimation.fade, '淡入'),
                ],
                value: appearance.tabAnimation,
                onChanged: (AppTabAnimation animation) =>
                    _update(appearance.copyWith(tabAnimation: animation)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One seed colour: a dot ringed when picked, with an eyedropper badge on the
/// swatch that follows the wallpaper.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
    this.eyedropper = false,
  });

  static const double _size = 44;
  static const double _dot = 32;
  static const double _ring = 2.5;
  static const double _badge = 18;
  static const Duration _duration = Duration(milliseconds: 200);

  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final bool eyedropper;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color check = color.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    return SizedBox.square(
      dimension: _size,
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: AppShape.circle,
        ringStandsOff: selected,
        selected: selected,
        childFills: true,
        onPressed: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            AnimatedOpacity(
              opacity: selected ? 1 : 0,
              duration: _duration,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: AppShape.circle.copyWith(
                    side: BorderSide(color: color, width: _ring),
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
            SizedBox.square(
              dimension: _dot,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: color, shape: AppShape.circle),
              ),
            ),
            if (eyedropper)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: _badge,
                  height: _badge,
                  decoration: ShapeDecoration(
                    color: colors.surface,
                    shape: AppShape.circle,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.colorize_rounded,
                    size: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            AnimatedScale(
              scale: selected ? 1 : 0,
              duration: _duration,
              curve: Curves.easeOutBack,
              child: GlyphIcon(Glyphs.check, size: 18, fill: 1, color: check),
            ),
          ],
        ),
      ),
    );
  }
}
