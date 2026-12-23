import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../app_glyphs.dart';
import '../design/design.dart';

enum DialogTone { info, success, error }

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) async {
  final bool? result = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: <Widget>[
        AppButton(
          label: cancelText,
          tone: AppButtonTone.neutral,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: confirmText,
          tone: danger ? AppButtonTone.danger : AppButtonTone.primary,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
      child: message == null
          ? null
          : Text(
              message,
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: ColorScheme.of(context).onSurfaceVariant,
              ),
            ),
    ),
  );
  return result ?? false;
}

Future<void> showResultDialog(
  BuildContext context, {
  required String title,
  required String message,
  String okText = '知道了',
  DialogTone tone = DialogTone.success,
}) {
  final ColorScheme colors = ColorScheme.of(context);
  final ({Widget icon, Color color, Color background}) style = switch (tone) {
    DialogTone.success => (
      icon: const GlyphIcon(AppGlyphs.check),
      color: colors.onPrimaryContainer,
      background: colors.primaryContainer,
    ),
    DialogTone.error => (
      icon: const GlyphIcon(AppGlyphs.warning),
      color: colors.onErrorContainer,
      background: colors.errorContainer,
    ),
    DialogTone.info => (
      icon: const GlyphIcon(AppGlyphs.info),
      color: colors.onTertiaryContainer,
      background: colors.tertiaryContainer,
    ),
  };

  return showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: <Widget>[
        AppButton(
          label: okText,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppIconBadge(
            icon: style.icon,
            size: 54,
            color: style.color,
            background: style.background,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}
