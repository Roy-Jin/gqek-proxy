import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../tokens.dart';

/// A tab rail whose selection pill follows the page as it is swiped, so a drag
/// moves the pill with the finger instead of waiting for the page to settle.
class AppTabStrip extends StatelessWidget {
  const AppTabStrip({
    super.key,
    required this.controller,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final PageController controller;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  static const double _height = 42;
  static const double _inset = 4;

  double _page() {
    if (!controller.hasClients || !controller.position.hasContentDimensions) {
      return selected.toDouble();
    }
    return controller.page ?? selected.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final int count = labels.length;
    return Container(
      height: _height,
      padding: const EdgeInsets.all(_inset),
      decoration: ShapeDecoration(
        color: colors.surfaceContainerHigh.withValues(alpha: 0.55),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(AppRadii.group),
        ),
      ),
      child: AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, Widget? _) {
          final double position = _page();
          final double t = count < 2
              ? 0
              : (position / (count - 1)).clamp(0.0, 1.0);
          return Stack(
            children: <Widget>[
              Align(
                alignment: AlignmentDirectional(-1 + 2 * t, 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: colors.primary,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  for (int index = 0; index < count; index++)
                    Expanded(
                      child: _TabLabel(
                        label: labels[index],
                        on: (position - index).abs() < 0.5,
                        onPressed: index == selected
                            ? () {}
                            : () => onSelected(index),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({
    required this.label,
    required this.on,
    required this.onPressed,
  });

  final String label;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.all(AppRadii.pill),
      look: on ? PressLook.none : PressLook.ink,
      ringStandsOff: on,
      selected: on,
      childFills: true,
      // A null onPressed would unfocus the selected segment.
      onPressed: onPressed,
      child: Center(
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          style: AppTextStyle.subheadline
              .of(context, emphasized: on)
              .copyWith(
                color: on ? colors.onPrimary : colors.onSurfaceVariant,
              ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
