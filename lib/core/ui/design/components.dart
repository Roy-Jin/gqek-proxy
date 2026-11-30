import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../pull_to_refresh.dart';
import '../tokens.dart';

/// Section heading: an optional caption above a title, an action on the right.
class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle({
    super.key,
    required this.title,
    this.caption,
    this.action,
  });

  final String title;
  final String? caption;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, AppSpacing.section, 6, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      caption!.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: colors.primary,
                      ),
                    ),
                  ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) action!,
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

/// A group of rows sharing one card, separated by hairlines.
class AppListGroup extends StatelessWidget {
  const AppListGroup({
    super.key,
    required this.children,
    this.header,
    this.footer,
    this.glass = true,
  });

  final List<Widget> children;
  final String? header;
  final String? footer;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: SizedBox(
              height: 1,
              child: ColoredBox(
                color: colors.onSurface.withValues(alpha: 0.06),
              ),
            ),
          ),
        );
      }
      rows.add(
        ItemPositionProvider(
          position: ItemPosition.get(i, children.length),
          child: children[i],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(
              header!,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ),
        AppCard(
          padding: EdgeInsets.zero,
          glass: glass,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Text(
              footer!,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.55,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Rounded icon chip that leads a list row.
///
/// Takes the theme's primary palette by default, so every badge follows the
/// seed colour. Callers pass [color] and [background] only when the state
/// itself must read (selection, error).
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.color,
    this.background,
    this.size = 34,
  });

  final Widget icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? colors.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      alignment: Alignment.center,
      child: IconTheme(
        data: IconThemeData(
          size: size * 0.52,
          color: color ?? colors.onPrimaryContainer,
        ),
        child: icon,
      ),
    );
  }
}

/// One row inside an [AppListGroup].
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    this.alignment = ListRowAlignment.center,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final EdgeInsetsGeometry padding;
  final ListRowAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color ink = danger ? colors.error : colors.onSurface;
    final Widget row = ListRow(
      leading: leading,
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
      trailing: trailing,
      padding: padding,
      alignment: alignment,
    );
    if (onTap == null) return row;
    // Press through prism's own surface so the row inks and rings exactly the
    // way the settings rows do, instead of a bare tap.
    final BorderRadius shape = listItemRadiusOf(
      ItemPositionProvider.of(context)?.position,
    );
    return PressSurface(
      fill: const Color(0x00000000),
      shape: RoundedSuperellipseBorder(borderRadius: shape),
      clipsChild: true,
      onPressed: onTap,
      child: row,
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
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return AppTile(
      title: title,
      subtitle: subtitle,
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
  });

  final String title;
  final String? subtitle;
  final T value;
  final List<(T, String)> segments;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 12),
          SegmentedControl<T>(
            segments: segments,
            value: value,
            onChanged: onChanged,
          ),
        ],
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
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.valueLabel,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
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
                    fontSize: 14.5,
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
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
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
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: IconTheme(
                data: IconThemeData(
                  size: 30,
                  color: colors.onPrimaryContainer,
                ),
                child: icon!,
              ),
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
    final Widget list = ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: resolved,
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: appContentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
    final Future<void> Function()? onRefresh = this.onRefresh;
    if (onRefresh == null) return list;
    return PullToRefresh(enabled: true, onRefresh: onRefresh, child: list);
  }
}
