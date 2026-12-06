import 'package:flutter/widgets.dart';

/// App-wide switch for item subtitles.
///
/// The appearance page toggles it; rows read it so every page drops its hint
/// line when the switch is off. Without a scope, subtitles stay visible.
class AppSubtitleScope extends InheritedWidget {
  const AppSubtitleScope({
    super.key,
    required this.visible,
    required super.child,
  });

  final bool visible;

  static bool visibleOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<AppSubtitleScope>()
            ?.visible ??
        true;
  }

  @override
  bool updateShouldNotify(AppSubtitleScope oldWidget) =>
      oldWidget.visible != visible;
}
