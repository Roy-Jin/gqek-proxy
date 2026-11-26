import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/design/design.dart';
import '../../domain/activity_models.dart';

class ActivityStatusChip extends StatelessWidget {
  const ActivityStatusChip({super.key, required this.status});

  final int status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final ({Color background, Color foreground}) style =
        switch (ActivityStatus.toneOf(status)) {
          ChipTone.success => (
            background: colors.successContainer,
            foreground: colors.onSuccessContainer,
          ),
          ChipTone.primary => (
            background: colors.primaryContainer,
            foreground: colors.onPrimaryContainer,
          ),
          ChipTone.danger => (
            background: colors.errorContainer,
            foreground: colors.onErrorContainer,
          ),
          ChipTone.warning => (
            background: colors.warningContainer,
            foreground: colors.onWarningContainer,
          ),
          ChipTone.info => (
            background: colors.secondaryContainer,
            foreground: colors.onSecondaryContainer,
          ),
          ChipTone.neutral => (
            background: colors.surfaceContainerHighest,
            foreground: colors.onSurfaceVariant,
          ),
        };

    return AppPill(
      label: ActivityStatus.labelOf(status),
      background: style.background,
      foreground: style.foreground,
    );
  }
}
