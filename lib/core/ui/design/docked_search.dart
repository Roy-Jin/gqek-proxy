import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

// The settle spring of a docked search and the curve it draws with, as
// FlClash's docked search does.
final SpringDescription _settleSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 390,
  ratio: 0.75,
);
const Duration _settleDuration = Duration(milliseconds: 450);
final Curve _settleCurve = SpringCurve(_settleSpring, seconds: 0.45);

const double _fieldGap = 12;

double _shownAt(double t) => ((t - 0.5) / 0.4).clamp(0.0, 1.0);

/// A glass search pill floating at the foot of a page, as iOS 27's docked
/// search: while the field is in use a cancel button is drawn out of its end
/// and the field gives way, the two flowing together on one goo surface.
class DockedSearchBar extends StatelessWidget {
  const DockedSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    required this.onCancel,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  /// Clears the search and folds the bar back to a lone field.
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool glass = LiquidGlassScope.of(context);
    const double height = BottomInsetScope.dockedSearchHeight;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final Widget field = ElasticPress(
      child: GooPane(
        child: SearchField(
          height: height,
          controller: controller,
          focusNode: focusNode,
          hintText: hintText,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ),
    );
    final Widget cancel = TextFieldTapRegion(
      child: TonalButtonTheme(
        size: TonalButtonSize.docked,
        child: ElasticPress(
          child: AppBarActionButton(
            data: IconButtonData(
              glyph: Glyphs.close,
              tooltip: '取消',
              onPressed: onCancel,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(
        left: BottomInsetScope.dockedSearchMargin,
        right: BottomInsetScope.dockedSearchMargin,
        bottom: BottomInsetScope.dockedSearchMargin,
      ),
      // A surface of its own, so the list runs under it, not a page-wide band.
      child: SafeArea(
        left: false,
        top: false,
        right: false,
        child: GooSurface(
          glass: glass ? LiquidGlassStyle.pill(colors) : null,
          color: SurfaceLevel.floatingOf(colors).colorOf(colors),
          shadows: glass ? const [] : dockShadows(colors),
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[focusNode, controller]),
            builder: (BuildContext context, Widget? _) {
              final bool active =
                  focusNode.hasFocus || controller.text.isNotEmpty;
              // iOS 27 offers the cancel button while its bottom field is in
              // use, drawn out of the field's end as the field gives way.
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(end: active ? 1 : 0),
                duration: context.motionDuration(_settleDuration),
                curve: _settleCurve,
                builder: (BuildContext context, double t, Widget? _) {
                  final double grown = math.max(t, 0.0);
                  return SizedBox(
                    height: height,
                    child: Stack(
                      children: <Widget>[
                        PositionedDirectional(
                          top: 0,
                          end: 0,
                          width: height,
                          height: height,
                          child: ExcludeFocus(
                            excluding: !active,
                            child: ExcludeSemantics(
                              excluding: !active,
                              child: IgnorePointer(
                                ignoring: !active,
                                child: Transform(
                                  alignment: AlignmentDirectional.centerStart,
                                  transform: Matrix4.translationValues(
                                    (rtl ? -1 : 1) * height / 2 * (1 - t),
                                    0,
                                    0,
                                  )..scaleByDouble(grown, grown, 1, 1),
                                  child: Opacity(
                                    opacity: _shownAt(t),
                                    child: cancel,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          top: 0,
                          bottom: 0,
                          start: 0,
                          end: (height + _fieldGap) * grown,
                          child: field,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
