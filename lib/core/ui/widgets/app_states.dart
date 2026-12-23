import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../app_glyphs.dart';
import '../design/design.dart';

/// Centred placeholder for empty content.
class AppEmpty extends StatelessWidget {
  const AppEmpty({
    super.key,
    this.title = '暂无数据',
    this.description,
    this.icon = const Icon(LucideIcons.inbox),
    this.action,
  });

  final String title;
  final String? description;
  final Widget? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return AppStateView(
      title: title,
      description: description,
      icon: icon,
      action: action,
    );
  }
}

/// Centred failure state with a retry action.
class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = '加载失败',
  });

  final String message;
  final VoidCallback onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AppStateView(
      title: title,
      description: message,
      icon: const GlyphIcon(AppGlyphs.warning, size: 30),
      action: AppButton(
        label: '重试',
        tone: AppButtonTone.neutral,
        onPressed: onRetry,
      ),
    );
  }
}

/// Skeleton block list used while a first page loads.
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({
    super.key,
    this.count = 4,
    this.height = 108,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.page),
  });

  final int count;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int index = 0; index < count; index++) ...<Widget>[
            if (index > 0) const SizedBox(height: AppSpacing.gap),
            SkeletonPill(width: double.infinity, height: height),
          ],
        ],
      ),
    );
  }
}
