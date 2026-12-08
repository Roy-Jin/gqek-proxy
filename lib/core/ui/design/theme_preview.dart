import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../tokens.dart';

/// The live phone-shaped preview at the head of the theme page.
class ThemeLivePreview extends StatelessWidget {
  const ThemeLivePreview({
    super.key,
    required this.colors,
    this.glass = 0,
    this.selected = 0,
    this.floatingBar = true,
  });

  static const double _phoneWidth = 168;

  final ColorScheme colors;

  /// 0 for a solid dock, 1 for standard glass, 2 for the strongest glass.
  final int glass;
  final int selected;

  /// Whether the mini screen draws the floating dock or the docked bar.
  final bool floatingBar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: ShapeDecoration(
          // A flat wash of the seed colour, so the phone has a backdrop
          // instead of floating on the page.
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              colors.primaryContainer.withValues(alpha: 0.75),
              colors.surfaceContainerHigh,
            ],
          ),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
        ),
        child: Center(
          child: SizedBox(
            width: _phoneWidth,
            child: AspectRatio(
              aspectRatio: 9 / 17,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: MiniScreenSketch(
                  colors: colors,
                  glass: glass,
                  selected: selected,
                  floatingBar: floatingBar,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A preview shrunk to the height of a row's icon, cropped to the foot of the
/// screen where the options differ most.
class MiniScreenThumb extends StatelessWidget {
  const MiniScreenThumb({super.key, required this.screen});

  static const Size _screenSize = Size(96, 128);
  static const double _shownHeight = 68;
  static const double _height = 30;

  final Widget screen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      width: _height * _screenSize.width / _shownHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: FittedBox(
          child: SizedBox(
            width: _screenSize.width,
            height: _shownHeight,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.bottomCenter,
                minHeight: _screenSize.height,
                maxHeight: _screenSize.height,
                child: screen,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Light on one side of a diagonal, dark on the other, for the "follow the
/// system" choice.
class MiniSplitScreen extends StatelessWidget {
  const MiniSplitScreen({super.key, required this.light, required this.dark});

  final Widget light;
  final Widget dark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        light,
        ClipPath(clipper: const _DiagonalClipper(), child: dark),
      ],
    );
  }
}

class _DiagonalClipper extends CustomClipper<Path> {
  const _DiagonalClipper();

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(size.width * 0.7, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width * 0.3, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_DiagonalClipper oldClipper) => false;
}

/// A sketch of the home page in [colors]: a title line, a stack of cards and
/// the dock, which turns glassy or docked with the options.
class MiniScreenSketch extends StatelessWidget {
  const MiniScreenSketch({
    super.key,
    required this.colors,
    this.floatingBar = true,
    this.glass = 0,
    this.selected = 0,
  });

  final ColorScheme colors;
  final bool floatingBar;

  /// 0 for a solid dock, 1 for standard glass, 2 for the strongest glass.
  final int glass;
  final int selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double unit = constraints.maxWidth / 20;
        final Color page = SurfaceLevel.page.colorOf(colors);
        final Color card = SurfaceLevel.card.colorOf(colors);
        final Color inset = SurfaceLevel.inset.colorOf(colors);
        final Color ink = colors.onSurface.withValues(alpha: 0.72);
        final Color line = colors.onSurfaceVariant.withValues(alpha: 0.4);
        final Color faint = colors.onSurfaceVariant.withValues(alpha: 0.16);
        final double margin = unit * 1.5;
        final double dockHeight = floatingBar ? unit * 3.2 : unit * 3.6;
        return ColoredBox(
          color: page,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    margin,
                    margin,
                    margin,
                    floatingBar ? dockHeight + margin * 1.6 : margin,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          _Bar(
                            width: unit * 6,
                            height: unit * 0.9,
                            color: ink,
                          ),
                          const Spacer(),
                          _Dot(size: unit * 1.5, color: inset),
                          SizedBox(width: unit * 0.8),
                          _Dot(size: unit * 1.5, color: inset),
                        ],
                      ),
                      SizedBox(height: unit * 1.6),
                      _Panel(
                        color: card,
                        radius: unit * 2.4,
                        padding: EdgeInsets.all(unit),
                        child: Row(
                          children: <Widget>[
                            _Dot(size: unit * 2.4, color: colors.primary),
                            SizedBox(width: unit * 1.2),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  _Bar(
                                    width: unit * 5,
                                    height: unit * 0.8,
                                    color: ink,
                                  ),
                                  SizedBox(height: unit * 0.6),
                                  _Bar(
                                    width: unit * 8,
                                    height: unit * 0.6,
                                    color: faint,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: unit),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _Panel(
                              color: card,
                              radius: unit * 2,
                              padding: EdgeInsets.all(unit),
                              child: _Bar(
                                width: unit * 4,
                                height: unit * 0.7,
                                color: line,
                              ),
                            ),
                          ),
                          SizedBox(width: unit),
                          Expanded(
                            child: _Panel(
                              color: card,
                              radius: unit * 2,
                              padding: EdgeInsets.all(unit),
                              child: _Bar(
                                width: unit * 4,
                                height: unit * 0.7,
                                color: line,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: unit),
                      _Panel(
                        color: card,
                        radius: unit * 2,
                        padding: EdgeInsets.all(unit),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _Bar(
                              width: unit * 4,
                              height: unit * 0.7,
                              color: line,
                            ),
                            SizedBox(height: unit * 0.7),
                            _Bar(
                              width: unit * 9,
                              height: unit * 0.6,
                              color: faint,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: floatingBar ? margin : 0,
                right: floatingBar ? margin : 0,
                bottom: floatingBar ? margin : 0,
                child: _Dock(
                  height: dockHeight,
                  colors: colors,
                  floating: floatingBar,
                  glass: glass,
                  selected: selected,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.height,
    required this.colors,
    required this.floating,
    required this.glass,
    required this.selected,
  });

  final double height;
  final ColorScheme colors;
  final bool floating;
  final int glass;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final bool glassy = glass > 0;
    final Color fill = floating && glassy
        ? colors.surfaceContainerHigh.withValues(
            alpha: glass >= 2 ? 0.52 : 0.72,
          )
        : SurfaceLevel.floatingOf(colors).colorOf(colors);
    final Color indicator = glassy
        ? colors.onSurface.withValues(alpha: glass >= 2 ? 0.14 : 0.1)
        : colors.primaryContainer;
    return Container(
      height: height,
      decoration: ShapeDecoration(
        color: fill,
        shape: floating
            ? const StadiumBorder()
            : const RoundedRectangleBorder(),
      ),
      foregroundDecoration: floating && glass >= 2
          ? ShapeDecoration(
              shape: StadiumBorder(
                side: BorderSide(
                  color: colors.onSurface.withValues(alpha: 0.18),
                  width: 0.5,
                ),
              ),
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (int i = 0; i < 3; i++)
            Container(
              width: height * 0.46,
              height: height * 0.46,
              decoration: BoxDecoration(
                color: i == selected ? indicator : const Color(0x00000000),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: _Dot(
                size: height * 0.22,
                color: i == selected ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.color,
    required this.radius,
    required this.padding,
    required this.child,
  });

  final Color color;
  final double radius;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.height, required this.color});

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
