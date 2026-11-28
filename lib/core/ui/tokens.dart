import 'dart:ui' show Brightness;

import 'package:flutter/animation.dart' show Curve, Curves, Cubic;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show Color, HSLColor;
import 'package:prism_ui/prism_ui.dart' show ColorScheme;

Color appHsl(num h, num s, num l, [double alpha = 1]) {
  return HSLColor.fromAHSL(alpha, h.toDouble(), s / 100, l / 100).toColor();
}

/// Corner radii shared by cards, sheets and controls.
class AppRadii {
  AppRadii._();

  static const double xs = 8;
  static const double sm = 12;
  static const double group = 14;
  static const double md = 16;
  static const double card = 20;
  static const double lg = 24;
  static const double sheet = 28;
  static const double xl = 32;
  static const double pill = 999;
}

class AppSpacing {
  AppSpacing._();

  /// Side padding of every page body.
  static const double page = 16;

  /// Gap between sections; the section headers read this as their top padding.
  static const double section = 16;

  /// Inner padding of a card.
  static const double card = 16;

  /// Gap between two cards of one section.
  static const double gap = 12;

  /// Room kept below the last row so the floating dock never covers it.
  static const double dockGap = 28;
}

/// Motion tokens for shared-element feedback.
class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Cubic(0.05, 0.7, 0.1, 1);
}

/// Width the page body is capped at on tablets and desktop windows.
const double appContentMaxWidth = 720;

/// Centralised Hero tags so list and detail always agree.
class AppHeroTag {
  AppHeroTag._();

  static String activityCover(String activityId) =>
      'activity-cover-$activityId';
}

@immutable
class AppSemanticColors {
  const AppSemanticColors({
    required this.info,
    required this.onInfo,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.disabled,
    required this.textDisabled,
    required this.onImage,
    required this.imageScrim,
  });

  final Color info;
  final Color onInfo;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color disabled;
  final Color textDisabled;
  final Color onImage;
  final Color imageScrim;

  static const AppSemanticColors light = AppSemanticColors(
    info: Color(0xFF1F6FA8),
    onInfo: Color(0xFFFFFFFF),
    infoContainer: Color(0xFFD9ECFB),
    onInfoContainer: Color(0xFF001D31),
    success: Color(0xFF2E7D4F),
    onSuccess: Color(0xFFFFFFFF),
    successContainer: Color(0xFFDDF3E4),
    onSuccessContainer: Color(0xFF00210F),
    warning: Color(0xFF8A6100),
    onWarning: Color(0xFFFFFFFF),
    warningContainer: Color(0xFFFCEBC0),
    onWarningContainer: Color(0xFF2A1C00),
    disabled: Color(0xFFE3E7E7),
    textDisabled: Color(0xFF949B9B),
    onImage: Color(0xFFFFFFFF),
    imageScrim: Color(0xFF000000),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    info: Color(0xFF9CCBF5),
    onInfo: Color(0xFF00243C),
    infoContainer: Color(0xFF0B3A56),
    onInfoContainer: Color(0xFFD9ECFB),
    success: Color(0xFF8DD9AF),
    onSuccess: Color(0xFF00210F),
    successContainer: Color(0xFF17422C),
    onSuccessContainer: Color(0xFFDDF3E4),
    warning: Color(0xFFF3C766),
    onWarning: Color(0xFF2A1C00),
    warningContainer: Color(0xFF4A3506),
    onWarningContainer: Color(0xFFFCEBC0),
    disabled: Color(0xFF2B3231),
    textDisabled: Color(0xFF9AA2A1),
    onImage: Color(0xFFFFFFFF),
    imageScrim: Color(0xFF000000),
  );
}

extension AppSemanticColorsX on ColorScheme {
  AppSemanticColors get semantic => brightness == Brightness.dark
      ? AppSemanticColors.dark
      : AppSemanticColors.light;
}
