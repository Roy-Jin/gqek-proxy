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

/// The full-width fill tab bar used when the floating dock is turned off.
class AppNavBar extends StatelessWidget {
  const AppNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Matches prism_ui's docked bar height above the bottom safe area.
  static const double _height = 80;

  /// Space the bar takes at the bottom of the screen, safe area included.
  static double insetOf(BuildContext context) =>
      _height + MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      destinations: <NavigationDestination>[
        for (int index = 0; index < destinations.length; index++)
          NavigationDestination(
            icon: AnimatedGlyph(
              glyph: destinations[index].glyph,
              filled: index == selectedIndex,
            ),
            label: destinations[index].label,
          ),
      ],
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
    );
  }
}
