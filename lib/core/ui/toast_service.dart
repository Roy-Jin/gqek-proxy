import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'app_glyphs.dart';
import 'widgets/app_nav_dock.dart';

enum ToastTone { info, success, error }

/// Overlay-based toast; prism_ui has no ScaffoldMessenger, so this inserts a
/// floating card into the root overlay and auto-dismisses it.
class ToastService {
  ToastService._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  /// Kept in sync by the root shell so toasts clear whichever bar it shows.
  static bool floatingBar = true;

  static void info(String message) => show(message);

  static void success(String message) => show(message, tone: ToastTone.success);

  static void error(String message) => show(message, tone: ToastTone.error);

  static void show(String message, {ToastTone tone = ToastTone.info}) {
    final OverlayState? overlay = rootNavigatorKey.currentState?.overlay;
    if (overlay == null) return;

    _entry?.remove();
    _timer?.cancel();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (BuildContext context) {
        final ColorScheme colors = ColorScheme.of(context);
        final Glyph icon = switch (tone) {
          ToastTone.success => AppGlyphs.checkCircle,
          ToastTone.error => AppGlyphs.error,
          ToastTone.info => AppGlyphs.info,
        };
        final Color tint = switch (tone) {
          ToastTone.success => const Color(0xFF6BDBA2),
          ToastTone.error => const Color(0xFFFFB4AB),
          ToastTone.info => const Color(0xFF9CD4FF),
        };
        return Positioned(
          left: 16,
          right: 16,
          bottom:
              (floatingBar
                  ? NavigationDock.insetOf(context)
                  : AppNavBar.insetOf(context)) +
              12,
          child: IgnorePointer(
            child: Surface(
              color: colors.inverseSurface,
              shape: AppShape.all(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: <Widget>[
                    GlyphIcon(icon, size: 20, color: tint),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: colors.onInverseSurface,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(const Duration(milliseconds: 3000), () {
      _entry?.remove();
      _entry = null;
    });
  }
}
