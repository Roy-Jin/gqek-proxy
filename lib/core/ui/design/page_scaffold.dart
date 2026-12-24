import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../app_glyphs.dart';
import 'bar_search.dart';

/// Breathing room between the bar's buttons/title and the screen edges.
const double _barEdgeMargin = 16;

/// The title bar every page draws.
///
/// A page owns its title. The back button and the title are mounted in
/// [BarItemPresence], so while a page is pushed or popped they are lifted into
/// the root overlay and hold still while the page moves under them. The bar
/// floats over the body, its scrim fading from the page colour to transparent.
class AppPageHeader extends StatefulWidget implements PreferredSizeWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    this.actions = const <Widget>[],
    this.leading,
    this.backgroundColor,
    this.search,
    this.searching = false,
    this.onSearchingChanged,
    this.onTitleTap,
  });

  final String title;
  final List<Widget> actions;

  /// Replaces the button the bar would otherwise draw.
  final Widget? leading;
  final Color? backgroundColor;

  /// Draws the bar's search button and the field it opens into.
  final AppBarSearch? search;

  /// Whether that field is open; the page owns the state.
  final bool searching;
  final ValueChanged<bool>? onSearchingChanged;

  /// Tapping the title runs this, which pages use to scroll back to the top.
  final VoidCallback? onTitleTap;

  @override
  Size get preferredSize => const Size.fromHeight(pageToolbarHeight);

  @override
  State<AppPageHeader> createState() => _AppPageHeaderState();
}

class _AppPageHeaderState extends State<AppPageHeader>
    with SingleTickerProviderStateMixin {
  late final BarSearchMotion _motion = BarSearchMotion(this);
  final FocusNode _searchFocus = FocusNode();
  final GlobalKey _barKey = GlobalKey();
  final GlobalKey _searchButtonKey = GlobalKey();
  Rect? _origin;

  @override
  void initState() {
    super.initState();
    _motion.addStatusListener(_handleMotionStatus);
    if (widget.searching) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSearch());
    }
  }

  @override
  void didUpdateWidget(AppPageHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searching == oldWidget.searching) return;
    if (widget.searching) {
      _openSearch();
    } else {
      _closeSearch();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Unmounts the field once it has finished closing.
  void _handleMotionStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !widget.searching && mounted) {
      setState(() {});
    }
  }

  Rect? _measureSearchButton() {
    final BuildContext? button = _searchButtonKey.currentContext;
    final BuildContext? bar = _barKey.currentContext;
    if (button == null || bar == null) return null;
    final RenderBox? box = button.findRenderObject() as RenderBox?;
    final RenderBox? barBox = bar.findRenderObject() as RenderBox?;
    if (box == null || barBox == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: barBox) & box.size;
  }

  void _openSearch() {
    _origin = _measureSearchButton();
    _motion.moveTo(open: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.searching) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _origin ??= _measureSearchButton();
    _searchFocus.unfocus();
    _motion.moveTo(open: false);
  }

  Widget _fading(Widget child, double Function() opacity) {
    return AnimatedBuilder(
      animation: _motion.listenable,
      builder: (BuildContext context, Widget? child) {
        return Opacity(opacity: opacity().clamp(0.0, 1.0), child: child);
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color surface =
        widget.backgroundColor ?? SurfaceLevel.page.colorOf(colors);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final double topInset = safe.top;
    // A page over another one takes the compact bar: centred title, a leading
    // button that pops it. A root page keeps the page-title bar.
    final bool pushed = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    // Inactive tab pages stay mounted off screen, so their bar items must not
    // lift into the overlay; otherwise hidden tab titles pile up over pushes.
    final bool activeTab = PageActivityScope.isActiveOf(context);
    final TextStyle titleStyle =
        (pushed ? AppTextStyle.headline : AppTextStyle.pageTitle).of(context);
    final Color ink = colors.onSurface;
    final Widget? leading =
        widget.leading ?? (pushed ? const AppBackButton() : null);
    final AppBarSearch? search = widget.search;
    final bool searching = widget.searching;

    Widget? titleChild;
    if (widget.title.isNotEmpty) {
      Widget text = Text(widget.title, style: titleStyle.copyWith(color: ink));
      final VoidCallback? onTitleTap = widget.onTitleTap;
      if (onTitleTap != null) {
        text = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTitleTap,
          // A taller target, so the short title is still easy to hit.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: text,
          ),
        );
      }
      final Widget title = search == null
          ? text
          : _fading(text, () => _motion.titleOpacity);
      titleChild = activeTab ? BarItemPresence.title(child: title) : title;
    }

    final List<Widget> actionItems = <Widget>[];
    if (search != null) {
      actionItems.add(
        AnimatedBuilder(
          animation: _motion.listenable,
          builder: (BuildContext context, Widget? child) {
            final double collapse = _motion.slotCollapse.clamp(0.0, 1.0);
            return ClipRect(
              clipBehavior: collapse > 0 ? Clip.hardEdge : Clip.none,
              child: Align(
                widthFactor: 1 - collapse,
                heightFactor: 1,
                child: Opacity(opacity: _motion.glyphOpacity, child: child),
              ),
            );
          },
          child: ElasticPress(
            child: IconButton(
              key: _searchButtonKey,
              tooltip: '搜索',
              onPressed: searching
                  ? null
                  : () => widget.onSearchingChanged?.call(true),
              icon: GlyphIcon(Glyphs.search, size: 22, color: ink),
            ),
          ),
        ),
      );
    }
    for (final Widget action in widget.actions) {
      actionItems.add(
        _fading(
          IgnorePointer(
            ignoring: searching,
            child: ElasticPress(child: action),
          ),
          () => _motion.actionsOpacity,
        ),
      );
    }

    final Widget appBar = AppBar(
      centerTitle: pushed,
      titleTextStyle: titleStyle.copyWith(color: ink),
      titleSpacing: pushed ? null : _barEdgeMargin + safe.left,
      leading: leading == null
          ? null
          : Padding(
              padding: EdgeInsets.only(left: _barEdgeMargin / 2 + safe.left),
              child: Center(
                child: activeTab
                    ? BarItemPresence(child: ElasticPress(child: leading))
                    : ElasticPress(child: leading),
              ),
            ),
      // The lifted item is rebuilt over the routes, so the title carries
      // its ink itself instead of reading it from the bar.
      title: titleChild,
      actions: <Widget>[
        for (int i = 0; i < actionItems.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 10),
          Center(child: actionItems[i]),
        ],
        SizedBox(width: _barEdgeMargin + safe.right),
      ],
    );

    return FloatingHeader(
      backgroundColor: surface,
      fadeStart: topInset / (topInset + pageToolbarHeight),
      overhang: 16,
      child: TonalButtonTheme(
        glass: LiquidGlassScope.of(context),
        child: Stack(
          key: _barKey,
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: <Widget>[
            appBar,
            if (search != null && (searching || _motion.isAnimating))
              Positioned.fill(
                child: BarSearchOverlay(
                  motion: _motion,
                  searching: searching,
                  config: search,
                  origin: _origin,
                  focusNode: _searchFocus,
                  onCancel: () => widget.onSearchingChanged?.call(false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A root page: its body scrolls under the bar, which keeps its title.
class AppPageScaffold extends StatelessWidget {
  const AppPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const <Widget>[],
    this.search,
    this.searching = false,
    this.onSearchingChanged,
    this.onTitleTap,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final AppBarSearch? search;
  final bool searching;
  final ValueChanged<bool>? onSearchingChanged;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    final Color pageColor = SurfaceLevel.page.colorOf(ColorScheme.of(context));
    return PrismScaffold(
      backgroundColor: pageColor,
      bar: AppPageHeader(
        title: title,
        actions: actions,
        backgroundColor: pageColor,
        search: search,
        searching: searching,
        onSearchingChanged: onSearchingChanged,
        onTitleTap: onTitleTap,
      ),
      body: body,
    );
  }
}

/// A page pushed over another one; the bar's leading button pops it.
class AppSubpageScaffold extends StatelessWidget {
  const AppSubpageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const <Widget>[],
    this.resizeToAvoidBottomInset = true,
    this.bottomBar,
    this.search,
    this.searching = false,
    this.onSearchingChanged,
    this.onTitleTap,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool resizeToAvoidBottomInset;
  final Widget? bottomBar;
  final AppBarSearch? search;
  final bool searching;
  final ValueChanged<bool>? onSearchingChanged;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    final Color pageColor = SurfaceLevel.page.colorOf(ColorScheme.of(context));
    return CallbackShortcuts(
      // Desktop escape closes the search field first, then the page.
      bindings: <ShortcutActivator, VoidCallback>{
        SingleActivator(LogicalKeyboardKey.escape): () {
          if (searching) {
            onSearchingChanged?.call(false);
            return;
          }
          Navigator.maybePop(context);
        },
      },
      child: PrismScaffold(
        backgroundColor: pageColor,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        bar: AppPageHeader(
          title: title,
          actions: actions,
          backgroundColor: pageColor,
          search: search,
          searching: searching,
          onSearchingChanged: onSearchingChanged,
          onTitleTap: onTitleTap,
        ),
        body: body,
        foot: bottomBar,
      ),
    );
  }
}

/// Glass back button drawn with the app's own chevron glyph.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.tooltip = '返回'});

  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: () => Navigator.maybePop(context),
      icon: GlyphIcon(AppGlyphs.back, color: ColorScheme.of(context).onSurface),
    );
  }
}

/// An icon button for a page's title bar; the bar gives it its glass surface.
class AppBarIconButton extends StatelessWidget {
  const AppBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: IconTheme(
        data: IconThemeData(
          size: 22,
          color: ColorScheme.of(context).onSurface,
        ),
        child: icon,
      ),
    );
  }
}
