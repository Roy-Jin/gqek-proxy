import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// What the bar needs while one of its pages can search.
class AppBarSearch {
  const AppBarSearch({
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
}

final SpringDescription _openSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 390,
  ratio: 0.75,
);
final SpringDescription _closeSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 600,
  ratio: 0.75,
);

const double _fieldGap = 12;
const double _fieldBlur = 6;

Rect _lifted(Rect rect, double lift) {
  final double scale = 1 + lift * ElasticPress.growthOf(rect.longestSide);
  return Rect.fromCenter(
    center: rect.center,
    width: rect.width * scale,
    height: rect.height * scale,
  );
}

Widget _blurredIn(double opacity, Widget? child) {
  final double sigma = _fieldBlur * (1 - opacity);
  return Opacity(
    opacity: opacity,
    child: ImageFiltered(
      enabled: sigma > 0,
      imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    ),
  );
}

/// The channels the bar draws while its search opens or closes: the button
/// group gives the field its slot, the field grows out of the search button on
/// a spring, and the cancel button swells in at the far end.
class _SearchFrame {
  const _SearchFrame({
    required this.growth,
    required this.slotCollapse,
    required this.fieldOpacity,
    required this.contentOpacity,
    required this.glyphOpacity,
    required this.titleOpacity,
    required this.actionsOpacity,
    required this.cancelOpacity,
    required this.cancelScale,
    required this.glassLift,
  });

  static const _SearchFrame closed = _SearchFrame(
    growth: 0,
    slotCollapse: 0,
    fieldOpacity: 0,
    contentOpacity: 0,
    glyphOpacity: 1,
    titleOpacity: 1,
    actionsOpacity: 1,
    cancelOpacity: 0,
    cancelScale: 0,
    glassLift: 0,
  );

  static const _SearchFrame open = _SearchFrame(
    growth: 1,
    slotCollapse: 1,
    fieldOpacity: 1,
    contentOpacity: 1,
    glyphOpacity: 0,
    titleOpacity: 0,
    actionsOpacity: 0,
    cancelOpacity: 1,
    cancelScale: 1,
    glassLift: 0,
  );

  final double growth;
  final double slotCollapse;
  final double fieldOpacity;
  final double contentOpacity;
  final double glyphOpacity;
  final double titleOpacity;
  final double actionsOpacity;
  final double cancelOpacity;
  final double cancelScale;
  final double glassLift;
}

class _SearchMove {
  _SearchMove({
    required this.opens,
    required this.from,
    required this.growth,
    required this.delay,
  });

  _SearchMove.settled({required this.opens})
    : from = opens ? _SearchFrame.open : _SearchFrame.closed,
      growth = null,
      delay = 0;

  final bool opens;
  final _SearchFrame from;
  final Simulation? growth;
  final double delay;

  double growthAt(double time) =>
      growth?.x(math.max(0, time - delay)) ?? (opens ? 1 : 0);

  double growthVelocityAt(double time) =>
      time < delay ? 0 : growth?.dx(time - delay) ?? 0;

  bool growthSettledAt(double time) =>
      growth?.isDone(math.max(0, time - delay)) ?? true;

  bool isDoneAt(double time) =>
      time >= (opens ? 0.29 : 0.55) && growthSettledAt(time);

  _SearchFrame at(double time) {
    if (isDoneAt(time)) {
      return opens ? _SearchFrame.open : _SearchFrame.closed;
    }
    double to(
      double start,
      double target,
      double begin,
      double end, [
      Curve curve = Curves.linear,
    ]) {
      final double t = ((time - begin) / (end - begin)).clamp(0.0, 1.0);
      return lerpDouble(start, target, curve.transform(t))!;
    }

    final _SearchFrame from = this.from;
    if (opens) {
      return _SearchFrame(
        growth: growthAt(time),
        slotCollapse: to(from.slotCollapse, 1, 0, 0.08, Curves.easeOut),
        fieldOpacity: to(from.fieldOpacity, 1, 0, 0.05),
        contentOpacity: to(from.contentOpacity, 1, 0.07, 0.22),
        glyphOpacity: to(from.glyphOpacity, 0, 0, 0.03),
        titleOpacity: to(from.titleOpacity, 0, 0, 0.08),
        actionsOpacity: to(from.actionsOpacity, 0, 0.02, 0.08),
        cancelOpacity: to(from.cancelOpacity, 1, 0.08, 0.2),
        cancelScale: to(from.cancelScale, 1, 0.05, 0.2, Curves.easeOut),
        glassLift: to(
          to(from.glassLift, 1, 0.02, 0.12, Curves.easeOut),
          0,
          0.16,
          0.29,
          Curves.easeInOut,
        ),
      );
    }
    return _SearchFrame(
      growth: growthAt(time),
      slotCollapse: to(from.slotCollapse, 0, 0.17, 0.33, Curves.easeInOut),
      fieldOpacity: to(from.fieldOpacity, 0, 0.19, 0.29),
      contentOpacity: to(from.contentOpacity, 0, 0, 0.04),
      glyphOpacity: to(from.glyphOpacity, 1, 0.3, 0.46),
      titleOpacity: to(from.titleOpacity, 1, 0.08, 0.19),
      actionsOpacity: to(from.actionsOpacity, 1, 0.18, 0.26),
      cancelOpacity: to(from.cancelOpacity, 0, 0.11, 0.2),
      cancelScale: to(from.cancelScale, 0, 0.05, 0.18, Curves.easeIn),
      glassLift: to(
        to(from.glassLift, 1, 0.06, 0.16, Curves.easeOut),
        0,
        0.21,
        0.32,
        Curves.easeInOut,
      ),
    );
  }
}

class _SearchClock extends Simulation {
  _SearchClock(this.move);

  final _SearchMove move;

  @override
  double x(double time) => time;

  @override
  double dx(double time) => 1;

  @override
  bool isDone(double time) => move.isDoneAt(time);
}

/// Runs the bar's search open and closed; the bar reads its frame every tick.
class BarSearchMotion {
  BarSearchMotion(TickerProvider vsync)
    : _clock = AnimationController.unbounded(vsync: vsync);

  final AnimationController _clock;
  _SearchMove _move = _SearchMove.settled(opens: false);
  ({_SearchMove move, double time, _SearchFrame frame})? _last;

  Listenable get listenable => _clock;

  bool get isAnimating => _clock.isAnimating;

  double get titleOpacity => _frame.titleOpacity;

  double get actionsOpacity => _frame.actionsOpacity;

  double get glyphOpacity => _frame.glyphOpacity;

  double get slotCollapse => _frame.slotCollapse;

  void addStatusListener(AnimationStatusListener listener) =>
      _clock.addStatusListener(listener);

  _SearchFrame get _frame {
    final double time = _clock.value;
    final last = _last;
    if (last != null && identical(last.move, _move) && last.time == time) {
      return last.frame;
    }
    final _SearchFrame frame = _move.at(time);
    _last = (move: _move, time: time, frame: frame);
    return frame;
  }

  void moveTo({required bool open}) {
    final double time = _clock.value;
    final _SearchMove last = _move;
    _move = _SearchMove(
      opens: open,
      from: last.at(time),
      growth: SpringSimulation(
        open ? _openSpring : _closeSpring,
        last.growthAt(time),
        open ? 1 : 0,
        last.growthVelocityAt(time),
        snapToEnd: true,
      ),
      // A field already moving turns back at once.
      delay: !last.growthSettledAt(time)
          ? 0
          : open
          ? 0.05
          : 0.04,
    );
    _clock.animateWith(_SearchClock(_move));
  }

  void jumpTo({required bool open}) {
    _move = _SearchMove.settled(opens: open);
    _clock.value = 0;
  }

  void dispose() => _clock.dispose();
}

/// The search field a bar's search button grows into: it takes the bar across
/// to a cancel button at its end, on the surface the button group had.
class BarSearchOverlay extends StatelessWidget {
  const BarSearchOverlay({
    super.key,
    required this.motion,
    required this.searching,
    required this.config,
    required this.origin,
    required this.focusNode,
    required this.onCancel,
  });

  final BarSearchMotion motion;
  final bool searching;
  final AppBarSearch config;
  final Rect? origin;
  final FocusNode focusNode;
  final VoidCallback onCancel;

  static const double _button = 40;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool glass = LiquidGlassScope.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double top = safe.top + (pageToolbarHeight - _button) / 2;
        final double start = safe.left + 16;
        final double end = width - safe.right - 16;
        final Rect cancelHome = Rect.fromLTWH(
          end - _button,
          top,
          _button,
          _button,
        );
        final Rect slot = Rect.fromLTRB(
          start,
          top,
          math.max(start, end - _button - _fieldGap),
          top + _button,
        );
        final Rect from = origin ?? cancelHome;
        return AnimatedBuilder(
          animation: motion.listenable,
          builder: (BuildContext context, Widget? field) {
            final _SearchFrame frame = motion._frame;
            if (!searching && !motion.isAnimating) {
              return const SizedBox.shrink();
            }
            final Rect rect = _lifted(
              Rect.lerp(from, slot, frame.growth)!,
              frame.glassLift,
            );
            final Rect cancelRect = Rect.fromCenter(
              center: cancelHome.center,
              width: _button * frame.cancelScale,
              height: _button * frame.cancelScale,
            );
            return IgnorePointer(
              ignoring: !searching && motion.isAnimating,
              child: GooSurface(
                glass: glass ? LiquidGlassStyle.regular(colors) : null,
                color: colors.surfaceContainerHigh.withValues(
                  alpha: glass ? 1 : 0.94,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fromRect(
                      rect: rect,
                      child: Opacity(
                        opacity: frame.fieldOpacity,
                        child: ElasticPress(
                          child: GooPane(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(_button / 2),
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  _blurredIn(frame.contentOpacity, field),
                                  if (frame.glyphOpacity > 0)
                                    _blurredIn(
                                      frame.glyphOpacity,
                                      Center(
                                        child: GlyphIcon(
                                          Glyphs.search,
                                          size: 20,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (frame.cancelScale > 0)
                      Positioned.fromRect(
                        rect: cancelRect,
                        child: Opacity(
                          opacity: frame.cancelOpacity,
                          child: ElasticPress(
                            child: GooPane(
                              child: PressSurface(
                                fill: const Color(0x00000000),
                                shape: AppShape.all(_button / 2),
                                padding: EdgeInsets.zero,
                                onPressed: onCancel,
                                childFills: true,
                                child: Center(
                                  child: GlyphIcon(
                                    Glyphs.close,
                                    size: 18,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
          child: SearchField(
            controller: config.controller,
            focusNode: focusNode,
            hintText: config.hintText,
            onChanged: config.onChanged,
            onSubmitted: config.onSubmitted,
            height: _button,
          ),
        );
      },
    );
  }
}
