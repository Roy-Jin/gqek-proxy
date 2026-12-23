import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../pull_to_refresh.dart';
import '../tokens.dart';
import 'list.dart';
import 'subtitles.dart';

/// Section heading for content that is not an [AppSection] item run, such as a
/// card. Renders exactly like the headline [AppSection] draws, so every page
/// keeps one section rhythm.
class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle({
    super.key,
    required this.title,
    this.icon,
    this.caption,
    this.action,
  });

  final String title;
  final Widget? icon;
  final String? caption;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final Widget? icon = this.icon;
    if (icon == null) {
      return ListHeader(
        title: title,
        caption: caption,
        trailing: action,
        padding: const EdgeInsets.fromLTRB(16, AppSpacing.section, 16, 8),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, AppSpacing.section, 16, 8),
      child: Row(
        spacing: 6,
        children: <Widget>[
          IconTheme(
            data: IconThemeData(
              size: 16,
              color: ColorScheme.of(context).onSurfaceVariant,
            ),
            child: icon,
          ),
          Expanded(
            child: ListHeader(
              title: title,
              caption: caption,
              trailing: action,
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded content block: a pane of liquid glass by default, a flat tonal
/// surface when [glass] is turned off or the caller names a fill.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.card),
    this.onTap,
    this.radius = AppRadii.card,
    this.color,
    this.glass = true,
    this.selected = false,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final bool glass;
  final bool selected;

  /// Clips children to the rounded shape (required for edge-to-edge covers).
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color fill =
        color ??
        (selected ? colors.primaryContainer : colors.surfaceContainerLow);
    final BorderRadius shape = BorderRadius.circular(radius);
    final Widget content = Padding(
      padding: padding,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: selected ? colors.onPrimaryContainer : colors.onSurface,
        ),
        child: child,
      ),
    );

    // A caller that names a fill wants that colour, not glass over it.
    final bool canGlass =
        glass && color == null && LiquidGlassScope.of(context);
    final Widget body = canGlass
        ? LiquidGlass(
            style: LiquidGlassStyle.regular(colors),
            borderRadius: shape,
            shadows: selected ? const <BoxShadow>[] : menuShadows(colors, 0.6),
            child: content,
          )
        : Surface(
            color: fill,
            shape: RoundedSuperellipseBorder(borderRadius: shape),
            child: content,
          );

    if (onTap == null) {
      return clip ? ClipRRect(borderRadius: shape, child: body) : body;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: clip ? ClipRRect(borderRadius: shape, child: body) : body,
    );
  }
}

/// Whether list and state icons draw a tinted plate behind them.
class IconBackgroundScope extends InheritedWidget {
  const IconBackgroundScope({
    super.key,
    required this.visible,
    required super.child,
  });

  final bool visible;

  static bool visibleOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<IconBackgroundScope>()
            ?.visible ??
        true;
  }

  @override
  bool updateShouldNotify(IconBackgroundScope oldWidget) =>
      oldWidget.visible != visible;
}

/// Rounded icon chip that leads a list row.
///
/// Every icon uses the theme's single primary colour unless the caller passes
/// [color] and [background] for a state that must read (selection, error).
class AppIconBadge extends StatelessWidget implements ListLeadingSpace {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.color,
    this.background,
    this.size = listBadgeSize,
  });

  final Widget icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  ListLeadingFit leadingFitIn(BuildContext context) =>
      const ListLeadingFit.badge();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget icon = this.icon;
    final bool listBadge = size == listBadgeSize;
    final double glyphSize = listBadge ? listBadgeGlyphSize : size * 0.52;
    if (!IconBackgroundScope.visibleOf(context)) {
      return SizedBox.square(
        dimension: size,
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              size: glyphSize,
              color: color ?? colors.onSurfaceVariant,
            ),
            child: icon,
          ),
        ),
      );
    }
    final Color plate = background ?? colors.primary;
    final Color ink = color ?? colors.onPrimary;
    final OutlinedBorder shape = listBadge
        ? AppShape.sm
        : RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(size * 0.34),
          );
    return DecoratedBox(
      decoration: ShapeDecoration(color: plate, shape: shape),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              size: glyphSize,
              color: ink,
              fill: listBadge ? 1 : null,
            ),
            child: icon,
          ),
        ),
      ),
    );
  }
}

/// One row inside an [AppSection].
///
/// Kept as an alias of [AppListRow] so older call sites render exactly like the
/// settings rows instead of drifting into a second row style.
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.alwaysShowSubtitle = false,
    this.padding = const EdgeInsets.only(left: 16, right: 16),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool alwaysShowSubtitle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      title: title,
      subtitle: subtitle,
      leading: leading,
      trailing: trailing,
      onTap: onTap,
      danger: danger,
      alwaysShowSubtitle: alwaysShowSubtitle,
      padding: padding,
    );
  }
}

/// Row with a switch on the right.
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leading,
    this.alwaysShowSubtitle = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool alwaysShowSubtitle;

  @override
  Widget build(BuildContext context) {
    return AppTile(
      title: title,
      subtitle: subtitle,
      alwaysShowSubtitle: alwaysShowSubtitle,
      leading: leading,
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

/// Row that stacks a segmented control below its title.
class AppSegmentedTile<T> extends StatelessWidget {
  const AppSegmentedTile({
    super.key,
    required this.title,
    required this.value,
    required this.segments,
    required this.onChanged,
    this.subtitle,
    this.leading,
    this.alwaysShowSubtitle = false,
  });

  final String title;
  final String? subtitle;

  /// Optional icon or badge shown before the title.
  final Widget? leading;
  final T value;
  final List<(T, String)> segments;
  final ValueChanged<T> onChanged;
  final bool alwaysShowSubtitle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool showSubtitle =
        subtitle != null &&
        (alwaysShowSubtitle || AppSubtitleScope.visibleOf(context));
    return AppSectionRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (showSubtitle)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Recess the track one level so it reads against the raised row
            // surface the tile now shares with the other section items.
            SurfaceScope(
              level: SurfaceLevel.inset,
              child: SegmentedControl<T>(
                segments: segments,
                value: value,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Row with a slider and its value on the right.
class AppSliderTile extends StatelessWidget {
  const AppSliderTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.valueLabel,
    this.subtitle,
    this.alwaysShowSubtitle = false,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final double value;
  final ValueChanged<double> onChanged;

  /// Fires once the thumb is released, for settings that commit on release.
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;
  final String? valueLabel;
  final bool alwaysShowSubtitle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool showSubtitle =
        subtitle != null &&
        (alwaysShowSubtitle || AppSubtitleScope.visibleOf(context));
    return AppSectionRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (valueLabel != null)
                  Text(
                    valueLabel!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: enabled
                          ? colors.primary
                          : colors.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
            if (showSubtitle)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: enabled ? onChanged : null,
              onChangeEnd: enabled ? onChangeEnd : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Thin progress line shared by every page refresh entry point.
class AppRefreshProgress extends StatelessWidget {
  const AppRefreshProgress({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 2,
      child: LinearProgressIndicator(
        minHeight: 2,
        backgroundColor: Color(0x00000000),
      ),
    );
  }
}

/// Small rounded status label.
class AppPill extends StatelessWidget {
  const AppPill({
    super.key,
    required this.label,
    this.background,
    this.foreground,
    this.icon,
  });

  final String label;
  final Color? background;
  final Color? foreground;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color fg = foreground ?? colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            IconTheme(
              data: IconThemeData(size: 12, color: fg),
              child: icon!,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Centred placeholder for empty, loading and failed states.
class AppStateView extends StatelessWidget {
  const AppStateView({
    super.key,
    required this.title,
    this.description,
    this.icon,
    this.action,
    this.loading = false,
  });

  final String title;
  final String? description;
  final Widget? icon;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (loading)
            ActivityIndicator(size: 30, color: colors.primary)
          else if (icon != null)
            if (IconBackgroundScope.visibleOf(context))
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.center,
                child: IconTheme(
                  data: IconThemeData(
                    size: 30,
                    color: colors.onPrimary,
                  ),
                  child: icon!,
                ),
              )
            else
              IconTheme(
                data: IconThemeData(
                  size: 30,
                  color: colors.onSurfaceVariant,
                ),
                child: icon!,
              ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                description!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 18), child: action),
        ],
      ),
    );
  }
}

/// Page body: scrolls, centres its content on wide windows and keeps room for
/// the floating dock at the bottom.
class AppPageBody extends StatelessWidget {
  const AppPageBody({
    super.key,
    required this.children,
    this.controller,
    this.padding,
    this.onRefresh,
  });

  final List<Widget> children;
  final ScrollController? controller;

  /// Overrides the default page padding, which leaves room for the dock.
  final EdgeInsets? padding;

  /// Enables pull-to-refresh when the page offers it as its manual refresh.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    // The floating dock is what the foot of the page has to clear; the scope
    // carries its full height, safe area included.
    final double dockInset = BottomInsetScope.of(context);
    final double barInset = context.appBarInset;
    final EdgeInsets resolved =
        padding ??
        EdgeInsets.fromLTRB(
          AppSpacing.page,
          barInset + 4,
          AppSpacing.page,
          dockInset + 20,
        );
    final Widget content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: appContentMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    final Future<void> Function()? onRefresh = this.onRefresh;
    if (onRefresh == null) {
      return ListView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: resolved,
        children: <Widget>[content],
      );
    }
    return PullToRefresh(
      controller: controller,
      padding: resolved,
      semanticChildCount: 1,
      onRefresh: onRefresh,
      sliver: SliverToBoxAdapter(child: content),
    );
  }
}
