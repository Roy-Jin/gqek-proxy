import 'package:flutter/widgets.dart';

/// Keeps one scroll controller per tab/page so the shell can scroll-to-top.
class ScrollRegistry {
  ScrollRegistry._();

  static final Map<String, ScrollController> _controllers =
      <String, ScrollController>{};

  static void attach(String key, ScrollController controller) {
    _controllers[key] = controller;
  }

  static void detach(String key, ScrollController controller) {
    if (identical(_controllers[key], controller)) _controllers.remove(key);
  }

  static void scrollToTop(String key) {
    final ScrollController? controller = _controllers[key];
    if (controller == null || !controller.hasClients) return;
    if (controller.offset <= 0) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }
}
