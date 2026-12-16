import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/theme/app_appearance.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';

/// Appearance: a live phone preview first, then one grouped section per
/// decision — mode, seed colour with its style, liquid glass, text size and
/// motion.
///
/// Every change applies on the spot, so the page and the app repaint together.
class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppAppearance appearance = ref.watch(appAppearanceProvider);
    void update(AppAppearance next) =>
        ref.read(appAppearanceProvider.notifier).apply(next);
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
            floatingBar: appearance.navBarStyle == AppNavBarStyle.floating,
          ),
          AppSection(
            title: '主题模式',
            icon: const GlyphIcon(AppGlyphs.sun),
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
                    update(appearance.copyWith(themeMode: AppThemeMode.system)),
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
                    update(appearance.copyWith(themeMode: AppThemeMode.light)),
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
                    update(appearance.copyWith(themeMode: AppThemeMode.dark)),
              ),
            ],
          ),
          AppSection(
            title: '主题色',
            icon: const GlyphIcon(AppGlyphs.palette),
            trailing: Text(
              systemColorActive ? '系统取色' : appearance.seed.label,
              style: context.listCaptionStyle,
            ),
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
                          onTap: () => update(
                            appearance.copyWith(useSystemColor: true),
                          ),
                        ),
                      for (final AppSeed seed in AppSeed.values)
                        _Swatch(
                          color: seed.color,
                          selected:
                              !systemColorActive && seed == appearance.seed,
                          onTap: () => update(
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
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.palette),
                ),
                title: '配色风格',
                value: appearance.colorStyle,
                options: ColorStyle.values,
                textBuilder: (ColorStyle style) => style.label,
                onChanged: (ColorStyle style) =>
                    update(appearance.copyWith(colorStyle: style)),
              ),
            ],
          ),
          AppSection(
            title: '底栏',
            icon: const GlyphIcon(AppGlyphs.layers),
            items: <Widget>[
              for (final AppNavBarStyle style in AppNavBarStyle.values)
                AppListRow(
                  leading: MiniScreenThumb(
                    screen: MiniScreenSketch(
                      colors: schemeFor(previewBrightness),
                      floatingBar: style == AppNavBarStyle.floating,
                      glass: glassLevel(appearance.glass),
                    ),
                  ),
                  title: style.label,
                  isSelected: appearance.navBarStyle == style,
                  trailing: appearance.navBarStyle == style
                      ? const SelectionCheck()
                      : null,
                  onTap: () => update(appearance.copyWith(navBarStyle: style)),
                ),
            ],
          ),
          AppSection(
            title: '选项卡动画',
            icon: const GlyphIcon(AppGlyphs.motion),
            items: <Widget>[
              AppSegmentedTile<AppTabAnimation>(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.motion),
                ),
                title: '切换方式',
                subtitle: '活动、待办、关于之间的切换方式',
                segments: const <(AppTabAnimation, String)>[
                  (AppTabAnimation.none, '关闭'),
                  (AppTabAnimation.slide, '滑动'),
                  (AppTabAnimation.fade, '淡入'),
                ],
                value: appearance.tabAnimation,
                onChanged: (AppTabAnimation animation) =>
                    update(appearance.copyWith(tabAnimation: animation)),
              ),
            ],
          ),
          AppSection(
            title: '液态玻璃',
            icon: const GlyphIcon(AppGlyphs.liquidGlass),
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
                  onTap: () => update(appearance.copyWith(glass: glass)),
                ),
            ],
          ),
          AppSection(
            title: '列表&图标',
            icon: const Icon(LucideIcons.list),
            items: <Widget>[
              AppToggleRow(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.paintbrush),
                ),
                title: '图标填充背景',
                subtitle: '图标组件的主题填充背景',
                value: appearance.showIconFill,
                onChanged: (bool value) => update(
                  appearance.copyWith(showIconFill: value),
                ),
              ),
              AppToggleRow(
                leading: const AppIconBadge(
                  icon: Icon(LucideIcons.subtitles),
                ),
                title: '显示条目副标题',
                subtitle: '显示各条目下的描述说明文字',
                value: appearance.showSubtitles,
                alwaysShowSubtitle: true,
                onChanged: (bool value) =>
                    update(appearance.copyWith(showSubtitles: value)),
              ),
            ],
          ),
          AppSection(
            title: '字体',
            icon: const GlyphIcon(AppGlyphs.font),
            items: <Widget>[
              AppOptionsRow<AppFontFamily>(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.font),
                ),
                title: '字体样式',
                value: appearance.fontFamily,
                options: AppFontFamily.values,
                textBuilder: (AppFontFamily font) => font.label,
                onChanged: (AppFontFamily font) =>
                    update(appearance.copyWith(fontFamily: font)),
              ),
            ],
          ),
          AppSection(
            title: '文本缩放',
            icon: const GlyphIcon(AppGlyphs.textSize),
            items: <Widget>[
              AppSegmentedTile<bool>(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.textSize),
                ),
                title: '缩放方式',
                subtitle: '跟随系统字号，或单独调整',
                segments: const <(bool, String)>[
                  (false, '跟随系统'),
                  (true, '自定义'),
                ],
                value: appearance.customTextScale,
                onChanged: (bool value) =>
                    update(appearance.copyWith(customTextScale: value)),
              ),
              _TextScaleSlider(
                scale: appearance.textScale,
                enabled: appearance.customTextScale,
                onChanged: (double value) =>
                    update(appearance.copyWith(textScale: value)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Commits the scale when the thumb is released, so dragging does not repaint
/// the whole app on every tick.
class _TextScaleSlider extends StatefulWidget {
  const _TextScaleSlider({
    required this.scale,
    required this.onChanged,
    this.enabled = true,
  });

  final double scale;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  State<_TextScaleSlider> createState() => _TextScaleSliderState();
}

class _TextScaleSliderState extends State<_TextScaleSlider> {
  static const double _step = 0.05;

  late double _draft = widget.scale;

  @override
  void didUpdateWidget(_TextScaleSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scale != widget.scale) _draft = widget.scale;
  }

  @override
  Widget build(BuildContext context) {
    return AppSliderTile(
      title: '缩放比例',
      subtitle: '拖动调整全局文字大小',
      value: _draft,
      enabled: widget.enabled,
      min: minAppTextScale,
      max: maxAppTextScale,
      divisions: ((maxAppTextScale - minAppTextScale) / _step).round(),
      valueLabel: '${(_draft * 100).round()}%',
      onChanged: (double value) =>
          setState(() => _draft = (value * 20).round() / 20),
      onChangeEnd: widget.onChanged,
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
                  child: GlyphIcon(
                    AppGlyphs.eyedropper,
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
