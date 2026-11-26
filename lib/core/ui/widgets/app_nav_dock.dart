import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// One tab of [AppNavDock].
class AppNavDestination {
  const AppNavDestination({required this.glyph, required this.label});

  final Glyph glyph;
  final String label;
}

/// The floating liquid-glass tab bar.
///
/// This wraps prism_ui's [NavigationDock]: the selection sits in a pane of
/// liquid glass that swells under a press, slides with the finger and keeps its
/// spring, and the bar stretches past either end.
class AppNavDock extends StatelessWidget {
  const AppNavDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Space the dock takes at the bottom of the screen.
  static double insetOf(BuildContext context) =>
      NavigationDock.insetOf(context);

  @override
  Widget build(BuildContext context) {
    return NavigationDock(
      destinations: <NavigationDockDestination>[
        for (final AppNavDestination destination in destinations)
          NavigationDockDestination(
            glyph: destination.glyph,
            label: destination.label,
          ),
      ],
      selectedIndex: selectedIndex,
      onSelected: onSelected,
    );
  }
}
