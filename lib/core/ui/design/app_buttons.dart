import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// Semantic tone of an [AppButton]; also picks the tint of its glass pane.
enum AppButtonTone { primary, neutral, warning, success, danger }

/// Action button that always stands on liquid glass and answers a press with
/// the same elastic swell as [TonalButton].
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tone = AppButtonTone.primary,
    this.icon,
    this.height = 44,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonTone tone;
  final Widget? icon;
  final double height;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget labelWidget = loading
        ? const ActivityIndicator(size: 16)
        : Text(label);
    final VoidCallback? handler = loading ? null : onPressed;
    final Widget? icon = this.icon;
    final Widget button = icon == null
        ? FilledButton(
            onPressed: handler,
            style: _style(context, colors),
            child: labelWidget,
          )
        : FilledButton.icon(
            onPressed: handler,
            style: _style(context, colors),
            icon: icon,
            label: labelWidget,
          );
    return ElasticPress(enabled: handler != null, child: button);
  }

  ButtonStyle _style(BuildContext context, ColorScheme colors) {
    final Color fill = switch (tone) {
      AppButtonTone.primary => colors.primary,
      AppButtonTone.neutral => colors.surfaceContainerHigh,
      AppButtonTone.warning => colors.warningFill,
      AppButtonTone.success => colors.successFill,
      AppButtonTone.danger => colors.errorContainer,
    };
    final Color foreground = switch (tone) {
      AppButtonTone.primary => colors.onPrimary,
      AppButtonTone.neutral => colors.onSurface,
      AppButtonTone.warning => colors.onWarningFill,
      AppButtonTone.success => colors.onSuccessFill,
      AppButtonTone.danger => colors.onErrorContainer,
    };
    final Size minimum = Size(0, height);
    if (!LiquidGlassScope.of(context)) {
      // Match the tonal fill the global button theme draws without glass.
      final bool tinted =
          tone != AppButtonTone.primary && tone != AppButtonTone.neutral;
      return ButtonStyle.from(
        backgroundColor: tinted
            ? fill
            : context.raisedSurfaceLevel.colorOf(colors),
        foregroundColor: tinted ? foreground : colors.onSurface,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
        minimumSize: minimum,
      );
    }
    return ButtonStyle.from(
      backgroundColor: Colors.transparent,
      foregroundColor: foreground,
      disabledBackgroundColor: Colors.transparent,
      disabledForegroundColor: colors.onSurfaceVariant,
      minimumSize: minimum,
      backgroundBuilder: LiquidGlass.buttonBackground(
        (Set<WidgetState> states) => states.contains(WidgetState.disabled)
            ? LiquidGlassStyle.regular(colors)
            : tone == AppButtonTone.neutral
            ? LiquidGlassStyle.regular(colors)
            : LiquidGlassStyle.tinted(colors, fill),
      ),
    );
  }
}
