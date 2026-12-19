import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/ui/app_glyphs.dart';
import '../../core/ui/design/design.dart';
import '../../core/ui/scroll_registry.dart';
import '../../core/ui/toast_service.dart';
import '../../core/ui/widgets/app_nav_dock.dart';
import '../../modules/about/ui/about_page.dart';
import '../../modules/activity/ui/activity_list_page.dart';
import '../../modules/settings/state/settings_controller.dart';
import '../../modules/todo/ui/todo_page.dart';
import '../../modules/update/state/update_controller.dart';
import '../../modules/update/ui/update_dialog.dart';
import '../theme/app_appearance.dart';

/// Tab shell: a page surface, pages that switch with the chosen tab animation
/// (slide, fade or none), and prism_ui's floating liquid-glass [NavigationDock].
class RootShell extends ConsumerStatefulWidget {
  const RootShell({super.key});

  @override
  ConsumerState<RootShell> createState() => _RootShellState();
}

class _RootShellState extends ConsumerState<RootShell>
    with TickerProviderStateMixin {
  static const List<String> _scrollKeys = <String>['activity', 'todo', 'about'];

  static const List<Widget> _pages = <Widget>[
    ActivityListPage(),
    TodoPage(),
    AboutPage(),
  ];

  static const List<AppNavDestination> _destinations = <AppNavDestination>[
    AppNavDestination(glyph: AppGlyphs.activity, label: '活动'),
    AppNavDestination(glyph: AppGlyphs.todo, label: '待办'),
    AppNavDestination(glyph: AppGlyphs.about, label: '关于'),
  ];

  int _index = 0;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The startup entry is read once when the shell mounts, so changing it in
    // settings takes effect on the next launch instead of yanking the page.
    _index = switch (ref.read(settingsProvider).defaultEntry) {
      DefaultEntry.activity => 0,
      DefaultEntry.todo => 1,
      DefaultEntry.manage => 0,
      DefaultEntry.about => 2,
    };
    // Back at the root only backgrounds the app, so the shell is never
    // rebuilt; re-check for updates whenever the app comes back instead.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        unawaited(ref.read(updateProvider.notifier).onAppResume());
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      maybeCheckForUpdates(context, ref);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _onSelected(int index) {
    if (index == _index) {
      ScrollRegistry.scrollToTop(_scrollKeys[index]);
      return;
    }
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      updateProvider.select((value) => value.readyPrompt),
      (bool? previous, bool next) {
        if (!next) return;
        ref.read(updateProvider.notifier).markReadyPromptShown();
        unawaited(showUpdateDialog(context));
      },
    );
    final ColorScheme colors = ColorScheme.of(context);
    final bool dark = Theme.brightnessOf(context) == Brightness.dark;
    final Color pageColor = SurfaceLevel.page.colorOf(colors);
    final AppAppearance appearance = ref.watch(appAppearanceProvider);
    final AppTabAnimation animation = appearance.tabAnimation;
    final bool floatingBar = appearance.navBarStyle == AppNavBarStyle.floating;
    // Toasts are overlay-based and cannot see the bottom inset scope.
    ToastService.floatingBar = floatingBar;
    final SystemUiOverlayStyle overlay =
        (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: const Color(0x00000000));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Surface(
        color: pageColor,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            BottomInsetScope(
              inset: floatingBar
                  ? AppNavDock.insetOf(context)
                  : AppNavBar.insetOf(context),
              child: MediaQuery.removePadding(
                removeBottom: true,
                removeLeft: true,
                removeRight: true,
                context: context,
                // Each tab page draws its own bar and body; the shell only
                // keeps the page surface, the stack and the dock.
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    for (int index = 0; index < _pages.length; index++)
                      _TabPage(
                        isActive: index == _index,
                        // Off-screen pages wait on the side they came from, so
                        // a slide move carries the old page out and the new one
                        // in at the same time.
                        offset: index == _index
                            ? 0
                            : (index > _index ? 1.0 : -1.0),
                        animation: animation,
                        child: _pages[index],
                      ),
                  ],
                ),
              ),
            ),
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              // The dock carries the bottom safe area itself; drop the pads the
              // page body already spent so the bar sits on the real inset.
              child: MediaQuery.removePadding(
                removeTop: true,
                removeLeft: true,
                removeRight: true,
                context: context,
                child: floatingBar
                    ? AppNavDock(
                        destinations: _destinations,
                        selectedIndex: _index,
                        onSelected: _onSelected,
                      )
                    : AppNavBar(
                        destinations: _destinations,
                        selectedIndex: _index,
                        onSelected: _onSelected,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps a tab page alive off screen and moves it in when it becomes current:
/// a slide from its side, a fade in place, or no motion at all.
class _TabPage extends StatelessWidget {
  const _TabPage({
    required this.isActive,
    required this.offset,
    required this.animation,
    required this.child,
  });

  final bool isActive;
  final double offset;
  final AppTabAnimation animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool glass = LiquidGlassScope.of(context);
    final bool slide = animation == AppTabAnimation.slide;
    final Duration duration = animation == AppTabAnimation.none
        ? Duration.zero
        : AppMotion.fast;
    return IgnorePointer(
      ignoring: !isActive,
      child: AnimatedSlide(
        offset: slide ? Offset(offset, 0) : Offset.zero,
        duration: duration,
        curve: AppMotion.standard,
        child: AnimatedOpacity(
          // A slide keeps both pages opaque while they move, so the old page
          // does not ghost through the new one.
          opacity: isActive || slide ? 1 : 0,
          duration: duration,
          curve: AppMotion.standard,
          child: KeepScope(
            child: PageActivityScope(
              isActive: isActive,
              child: TickerMode(
                enabled: isActive,
                child: ExcludeFocus(
                  excluding: !isActive,
                  child: LiquidGlassHost(enabled: glass, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
