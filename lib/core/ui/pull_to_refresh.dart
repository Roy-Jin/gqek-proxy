import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show RefreshIndicator;
import 'package:prism_ui/prism_ui.dart';

/// Pull gesture on top of a list. The scroll behaviour forces the list to
/// accept the drag even when its rows do not fill the viewport, which is the
/// one case a plain [RefreshIndicator] silently ignores.
class PullToRefresh extends StatelessWidget {
  const PullToRefresh({
    super.key,
    required this.enabled,
    required this.onRefresh,
    required this.child,
  });

  final bool enabled;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final ColorScheme colors = ColorScheme.of(context);
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
      ),
      child: RefreshIndicator(
        color: colors.primary,
        backgroundColor: colors.surface,
        onRefresh: onRefresh,
        child: child,
      ),
    );
  }
}
