import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/design/design.dart';

/// Centered, width-limited scroll body shared by all debug subpages.
class DebugModuleBody extends StatelessWidget {
  const DebugModuleBody({
    super.key,
    required this.subtitle,
    required this.children,
    this.maxWidth = appContentMaxWidth,
    this.controller,
  });

  final String subtitle;
  final List<Widget> children;
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            context.appBarInset + 2,
            AppSpacing.page,
            36,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
              child: Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class DebugInfoRow extends StatelessWidget {
  const DebugInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                fontSize: mono ? 11.5 : 12.5,
                height: 1.5,
                fontWeight: FontWeight.w500,
                fontFamily: mono ? 'monospace' : null,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DebugCodeBlock extends StatelessWidget {
  const DebugCodeBlock({super.key, required this.text, this.maxHeight = 320});

  final String text;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadii.group),
      ),
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectableText(
            text,
            style: TextStyle(
              fontSize: 11,
              height: 1.55,
              fontFamily: 'monospace',
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact tonal action button; theme defaults are too tall for cards.
class DebugActionButton extends StatelessWidget {
  const DebugActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Glyph? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final Glyph? glyph = icon;
    return AppButton(
      label: label,
      tone: AppButtonTone.neutral,
      height: 32,
      icon: glyph == null ? null : GlyphIcon(glyph),
      loading: loading,
      onPressed: onPressed,
    );
  }
}
