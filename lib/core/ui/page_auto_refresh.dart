import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// Refreshes a page whenever it becomes visible again:
///
/// * the app returns from the background,
/// * its tab is selected again in the shell,
/// * a page pushed above it is closed.
///
/// The page itself decides whether the refresh is worth a request, so this
/// widget only reports when visibility returned. [force] is true for a pushed
/// page closing, where the child may have changed the shared data.
class PageAutoRefresh extends StatefulWidget {
  const PageAutoRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
  });

  /// Receives [force]; throttled refreshes pass false.
  final void Function(bool force) onRefresh;
  final Widget child;

  /// When false the page keeps its plain behaviour: load once, then manual.
  final bool enabled;

  @override
  State<PageAutoRefresh> createState() => _PageAutoRefreshState();
}

class _PageAutoRefreshState extends State<PageAutoRefresh> {
  late final AppLifecycleListener _lifecycle;
  ModalRoute<Object?>? _route;
  Animation<double>? _secondary;
  bool _active = true;
  bool _covered = false;
  bool _scheduled = false;
  bool _pendingForce = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _handleResume);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool active = PageActivityScope.isActiveOf(context);
    // The first frame only records the state: an initial mount is already
    // loading its own data.
    if (active && !_active) {
      _requestRefresh(false);
    }
    _active = active;

    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _secondary?.removeListener(_handleSecondary);
      _route = route;
      _secondary = route?.secondaryAnimation;
      _secondary?.addListener(_handleSecondary);
      _covered = (_secondary?.value ?? 0) > 0;
    }
  }

  void _handleSecondary() {
    final bool covered = (_secondary?.value ?? 0) > 0;
    // Only the tab on screen refreshes; the other tabs stay parked.
    if (_active && _covered && !covered) {
      _requestRefresh(true);
    }
    _covered = covered;
  }

  void _handleResume() {
    if (!mounted || !_active || _covered) return;
    _requestRefresh(false);
  }

  /// Refreshing changes provider state, so it waits for the current frame to
  /// finish instead of running inside [didChangeDependencies].
  void _requestRefresh(bool force) {
    if (!widget.enabled) return;
    _pendingForce = _pendingForce || force;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      final bool nextForce = _pendingForce;
      _pendingForce = false;
      if (!mounted || !widget.enabled) return;
      widget.onRefresh(nextForce);
    });
  }

  @override
  void dispose() {
    _secondary?.removeListener(_handleSecondary);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
