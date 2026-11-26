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
class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppAppearance appearance = ref.watch(appAppearanceProvider);
    final AppAppearanceController ctrl = ref.read(
      appAppearanceProvider.notifier,
    );
    final ColorScheme colors = ColorScheme.of(context);
    final SystemSeeds seeds =
        ref.watch(systemSeedsProvider).value ?? noSystemSeeds;
    final bool systemColorAvailable = seeds.available;
    final Color? systemSeed = seeds.seedOf(colors.brightness);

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

    return AppSubpageScaffold(
      title: '外观',
      body: AppPageBody(
        children: <Widget>[
          ThemeLivePreview(
            colors: colors,
            glass: appearance.glass.enabled,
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
                onTap: () => ctrl.setThemeMode(AppThemeMode.system),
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
                onTap: () => ctrl.setThemeMode(AppThemeMode.light),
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
                onTap: () => ctrl.setThemeMode(AppThemeMode.dark),
              ),
            ],
          ),
          AppSection(
            title: '主题色',
            items: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: <Widget>[
                    if (systemColorAvailable && systemSeed != null)
                      _Swatch(
                        color: systemSeed,
                        selected: appearance.useSystemColor,
                        eyedropper: true,
                        onTap: () => ctrl.setUseSystemColor(true),
                      ),
                    for (final AppSeed seed in AppSeed.values)
                      _Swatch(
                        color: seed.color,
                        selected:
                            !appearance.useSystemColor && seed == appearance.seed,
                        onTap: () => ctrl.selectSeed(seed),
                      ),
                  ],
                ),
              ),
              AppOptionsRow<ColorStyle>(
                title: '配色风格',
                value: appearance.colorStyle,
                options: ColorStyle.values,
                textBuilder: (ColorStyle style) => style.label,
                onChanged: ctrl.setColorStyle,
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
                      colors: colors,
                      glass: glass.enabled,
                    ),
                  ),
                  title: glass.label,
                  isSelected: appearance.glass == glass,
                  trailing: appearance.glass == glass
                      ? const SelectionCheck()
                      : null,
                  onTap: () => ctrl.setGlass(glass),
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
                onChanged: ctrl.setTextSize,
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
                onChanged: ctrl.setTabAnimation,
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
