import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../tokens.dart';
import 'subtitles.dart';

/// A settings-style row that belongs to a grouped section.
///
/// Settings are laid out as sections: a quiet headline over a run of rows that
/// share one rounded surface and hairline separators, each row opening a page
/// of its own. [ItemPositionProvider] tells the row whether it is first,
/// middle or last, so only the outer rows round their corners.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.required = false,
    this.isSelected = false,
    this.alwaysShowSubtitle = false,
    this.padding = const EdgeInsets.only(left: 16, right: 16),
    this.minHeight = 52,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  /// Draws the required marker in the error colour, the same as form tiles.
  final bool required;
  final bool isSelected;

  /// Keeps the subtitle when the app-wide subtitle switch is off. Data lines
  /// such as time, location or ids must stay readable; only hints may hide.
  final bool alwaysShowSubtitle;
  final EdgeInsetsGeometry padding;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool showSubtitle =
        subtitle != null &&
        (alwaysShowSubtitle || AppSubtitleScope.visibleOf(context));
    return DecorationListItem(
      leading: leading,
      title: Text.rich(
        TextSpan(
          text: title,
          children: <InlineSpan>[
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(color: colors.error),
              ),
          ],
        ),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: danger ? colors.error : colors.onSurface,
        ),
      ),
      subtitle: showSubtitle
          ? Text(
              subtitle!,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: colors.onSurfaceVariant,
              ),
            )
          : null,
      trailing: trailing,
      contentPadding: padding,
      minVerticalPadding: (minHeight - 20) / 2,
      isSelected: isSelected,
      onPressed: onTap,
    );
  }
}

/// A row that opens a page: its own chevron, and the row's surface carries the
/// page open so the push reads as the row expanding.
class AppOpenRow extends StatelessWidget {
  const AppOpenRow({
    super.key,
    required this.title,
    this.onTap,
    this.page,
    this.subtitle,
    this.leading,
    this.trailing,
    this.danger = false,
    this.alwaysShowSubtitle = false,
    this.padding = const EdgeInsets.only(left: 16, right: 16),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Opened with the same zoom a card uses, growing out of the row.
  final Widget? page;
  final bool danger;
  final bool alwaysShowSubtitle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final Widget? page = this.page;
    if (page == null) return _row(context, onTap);
    return Builder(
      builder: (BuildContext context) {
        final BorderRadius radius = listItemRadiusOf(
          ItemPositionProvider.of(context)?.position,
        );
        return OpenContainer<void>(
          transition: OpenContainerTransition.zoom,
          clipBehavior: Clip.antiAlias,
          closedShape: RoundedSuperellipseBorder(borderRadius: radius),
          closedBuilder: (BuildContext context, VoidCallback open) =>
              _row(context, open),
          openBuilder:
              (
                BuildContext context,
                CloseContainerActionCallback<void> close,
              ) => page,
        );
      },
    );
  }

  Widget _row(BuildContext context, VoidCallback? onTap) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppListRow(
      title: title,
      subtitle: subtitle,
      alwaysShowSubtitle: alwaysShowSubtitle,
      leading: leading,
      trailing:
          trailing ??
          GlyphIcon(
            Glyphs.chevronForward,
            size: 16,
            color: colors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
      onTap: onTap,
      danger: danger,
      padding: padding,
    );
  }
}

/// A row with a switch at its foot; the whole row toggles it.
class AppToggleRow extends StatelessWidget {
  const AppToggleRow({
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
    return AppListRow(
      title: title,
      subtitle: subtitle,
      alwaysShowSubtitle: alwaysShowSubtitle,
      leading: leading,
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

/// A row whose value opens a liquid-glass popup menu out of the value itself,
/// so one of several options is picked right at the value.
class AppOptionsRow<T> extends StatelessWidget {
  const AppOptionsRow({
    super.key,
    required this.title,
    required this.options,
    required this.value,
    required this.textBuilder,
    required this.onChanged,
    this.leading,
    this.subtitle,
    this.alwaysShowSubtitle = false,
    this.required = false,
    this.padding = const EdgeInsets.only(left: 16, right: 8),
  });

  final String title;
  final List<T> options;
  final T value;
  final String Function(T value) textBuilder;
  final ValueChanged<T> onChanged;
  final Widget? leading;
  final String? subtitle;
  final bool alwaysShowSubtitle;
  final bool required;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    PopupOpen? openMenu;
    return AppListRow(
      title: title,
      required: required,
      subtitle: subtitle,
      alwaysShowSubtitle: alwaysShowSubtitle,
      leading: leading,
      padding: padding,
      // As an iOS pop-up row does, a tap anywhere on the row opens the menu
      // out of its value.
      onTap: () {
        // Drop the keyboard first, or the field focused before the popup
        // takes focus back when the menu closes.
        FocusManager.instance.primaryFocus?.unfocus();
        openMenu?.call();
      },
      trailing: PopupAnchor(
        // The value is bare text, so let the platter grow around it instead of
        // starting from a solid fill.
        bare: true,
        targetBuilder: (PopupOpen open) {
          openMenu = open;
          return _OptionsValueButton(
            label: textBuilder(value),
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              open();
            },
          );
        },
        popupBuilder: (_) => PopupMenu(
          items: <PopupMenuItem>[
            for (final T option in options)
              PopupMenuItem(
                label: textBuilder(option),
                checked: option == value,
                onPressed: () => onChanged(option),
              ),
          ],
        ),
      ),
    );
  }
}

const _optionsValueMaxWidth = 160.0;

class _OptionsValueButton extends StatelessWidget {
  const _OptionsValueButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    // prism's own press surface rather than a Material button: no ripple to
    // flash while the popup lifts the value out of the row.
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.all(AppRadii.pill),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: <Widget>[
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: _optionsValueMaxWidth,
              ),
              child: DefaultTextStyle(
                style: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
                child: PopupValueText(
                  label,
                  alignment: AlignmentDirectional.centerEnd,
                ),
              ),
            ),
          ),
          GlyphIcon(Glyphs.picker, size: 16, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// One section of a settings list: a headline, its rows, an optional footnote.
///
/// Rows are handed to prism's [generateGroup], which tags each with its
/// position so the run draws as a single rounded surface. The headline's top
/// padding is the app-wide section gap, so pages never add a separator of their
/// own and the rhythm stays the same everywhere.
///
/// The surface is always flat: item rows never carry liquid glass, which is
/// reserved for title bars, cards, sheets and the dock.
class AppSection extends StatelessWidget {
  const AppSection({
    super.key,
    required this.items,
    this.title,
    this.icon,
    this.caption,
    this.footer,
    this.trailing,
  });

  final List<Widget> items;
  final String? title;

  /// Small neutral glyph shown before [title].
  final Widget? icon;
  final String? caption;
  final String? footer;

  /// Action shown at the end of the headline, such as an add button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final String? title = this.title;
    final Widget? icon = this.icon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (title != null)
          icon == null
              ? ListHeader(
                  title: title,
                  caption: caption,
                  trailing: trailing,
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    AppSpacing.section,
                    16,
                    8,
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    AppSpacing.section,
                    16,
                    8,
                  ),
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: <Widget>[
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.headline
                                  .of(context)
                                  .copyWith(
                                    color: ColorScheme.of(
                                      context,
                                    ).onSurfaceVariant,
                                  ),
                            ),
                            if (caption != null)
                              Text(caption!, style: context.listCaptionStyle),
                          ],
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                )
        else
          const SizedBox(height: AppSpacing.section),
        generateGroup(<Widget>[
          for (final Widget item in items)
            Padding(
              padding: EdgeInsets.zero,
              child: _SectionItem(child: item),
            ),
        ]),
        if (footer != null) ListFooter(text: footer!),
      ],
    );
  }
}

/// A row a page builds by hand. Paints the same raised surface as an
/// [AppListRow], so custom rows do not sit on the section's darker base.
class AppSectionRow extends StatelessWidget {
  const AppSectionRow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final ItemPosition? position = ItemPositionProvider.of(context)?.position;
    // AppListRow paints the section's hairline itself; hand-built rows have to
    // draw it too, or the run loses its divider wherever a field tile sits.
    final bool separated =
        position != ItemPosition.end && position != ItemPosition.startAndEnd;
    // One physical pixel, painted inside the row so nothing clips it away.
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final int pixels = (dpr * 0.75).round();
    final double hairline = (pixels < 1 ? 1 : pixels) / dpr;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colors),
        shape: RoundedSuperellipseBorder(
          borderRadius: listItemRadiusOf(position),
        ),
      ),
      child: Stack(
        children: <Widget>[
          child,
          if (separated)
            Positioned(
              left: 16,
              right: 14,
              bottom: 0,
              height: hairline,
              child: _SectionHairline(color: Divider.colorOf(context)),
            ),
        ],
      ),
    );
  }
}

/// A hairline snapped to the device pixel grid.
///
/// Row heights are not whole device pixels, so a plain rect alternates between
/// one and two faint pixel rows and neighbouring dividers look unequal.
class _SectionHairline extends LeafRenderObjectWidget {
  const _SectionHairline({required this.color});

  final Color color;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSectionHairline(
        color: color,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSectionHairline renderObject,
  ) {
    renderObject
      ..color = color
      ..devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
  }
}

class _RenderSectionHairline extends RenderBox {
  _RenderSectionHairline({
    required Color color,
    required double devicePixelRatio,
  }) : _color = color,
       _devicePixelRatio = devicePixelRatio;

  Color _color;
  double _devicePixelRatio;

  set color(Color value) {
    if (_color == value) return;
    _color = value;
    markNeedsPaint();
  }

  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    size = constraints.constrain(Size(constraints.maxWidth, 0));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final double bottom =
        localToGlobal(Offset(0, size.height)).dy * _devicePixelRatio;
    if (!bottom.isFinite) return;
    // Shift the line onto the nearest pixel boundary so its coverage is stable.
    final double overhang = bottom - (bottom + 1e-3).floorToDouble();
    final int pixels = (_devicePixelRatio * 0.75).round();
    final double thickness = (pixels < 1 ? 1 : pixels) / _devicePixelRatio;
    final double edge = size.height - overhang / _devicePixelRatio;
    context.canvas.drawRect(
      Rect.fromLTRB(0, edge - thickness, size.width, edge).shift(offset),
      Paint()..color = _color,
    );
  }
}

/// Puts the section's fill behind its rows, so a run of rows reads as a card.
class _SectionItem extends StatelessWidget {
  const _SectionItem({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final ItemPosition? position = ItemPositionProvider.of(context)?.position;
    final BorderRadius shape = listItemRadiusOf(position);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.surfaceContainerLow,
        shape: RoundedSuperellipseBorder(borderRadius: shape),
      ),
      child: child,
    );
  }
}
