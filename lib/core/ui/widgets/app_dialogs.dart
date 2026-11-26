import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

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
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmText),
        ),
      ],
      destructive: danger,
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
      icon: const Icon(Icons.check_rounded),
      color: colors.onPrimaryContainer,
      background: colors.primaryContainer,
    ),
    DialogTone.error => (
      icon: const Icon(Icons.priority_high_rounded),
      color: colors.onErrorContainer,
      background: colors.errorContainer,
    ),
    DialogTone.info => (
      icon: const Icon(Icons.info_outline_rounded),
      color: colors.onTertiaryContainer,
      background: colors.tertiaryContainer,
    ),
  };

  return showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: <Widget>[
        TonalButton(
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
