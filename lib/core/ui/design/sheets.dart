import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../tokens.dart';

/// The grabber drawn at the top of every sheet. One source of truth so the
/// pinned and scrolling sheet layouts cannot drift apart.
class AppSheetGrabber extends StatelessWidget {
  const AppSheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Center(
      child: Container(
        width: 38,
        height: 4,
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(
          color: colors.onSurfaceVariant.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
      ),
    );
  }
}

/// Content of a sheet: a grabber, a title, then rows.
class AppSheetBody extends StatelessWidget {
  const AppSheetBody({
    super.key,
    required this.title,
    required this.children,
    this.description,
    this.actions = const <Widget>[],
  });

  final String title;
  final String? description;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AppSheetGrabber(),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                description!,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 14),
          ...children,
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 18),
            ...actions,
          ],
        ],
      ),
    );
  }
}

/// Opens a sheet.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showSheet<T>(context: context, builder: builder);
}

/// Tells the reader something that only needs an acknowledgement.
Future<void> showAppNotice(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = '我知道了',
}) async {
  final ColorScheme colors = ColorScheme.of(context);
  await showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(confirmText),
        ),
      ],
      child: Text(
        message,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.55,
          color: colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}

/// Asks before a destructive or irreversible step.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) async {
  final ColorScheme colors = ColorScheme.of(context);
  final bool? result = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      destructive: danger,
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
      child: Text(
        message,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.55,
          color: colors.onSurfaceVariant,
        ),
      ),
    ),
  );
  return result ?? false;
}
