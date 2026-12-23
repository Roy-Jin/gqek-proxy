import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// The app's one pull-to-refresh. Every page refreshes through this, so the
/// behaviour and the look stay the same everywhere.
///
/// Built on the upstream [RefreshScrollView]: the refresh indicator is the
/// first sliver of the scroll view and stays open until the task completes,
/// so an atomic refresh keeps the old rows until the new ones land.
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({
    super.key,
    this.controller,
    required this.padding,
    required this.sliver,
    this.semanticChildCount = 0,
    this.enabled = true,
    this.onRefresh,
    this.scrollCacheExtent,
  });

  /// The page's own controller, for scroll-to-top and load-more. When null the
  /// refresh owns one.
  final ScrollController? controller;

  /// Page padding around the content. While refresh is enabled the top inset
  /// sits above the refresh sliver, where the gap opens.
  final EdgeInsets padding;
  final Widget sliver;
  final int semanticChildCount;

  /// Pull-to-refresh is off in manual refresh mode; the page keeps its own
  /// refresh affordance.
  final bool enabled;
  final Future<void> Function()? onRefresh;
  final ScrollCacheExtent? scrollCacheExtent;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh> {
  ScrollController? _fallback;

  @override
  void dispose() {
    _fallback?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshScrollView(
      controller: widget.controller ?? (_fallback ??= ScrollController()),
      padding: widget.padding,
      semanticChildCount: widget.semanticChildCount,
      scrollCacheExtent: widget.scrollCacheExtent,
      onRefresh: widget.enabled ? widget.onRefresh : null,
      sliver: widget.sliver,
    );
  }
}
