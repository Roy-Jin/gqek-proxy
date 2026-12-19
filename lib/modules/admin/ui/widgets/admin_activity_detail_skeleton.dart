import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/design/design.dart';

/// Loading placeholder for the admin activity detail page. It follows the
/// information / audit / management section structure of the real page.
class AdminActivityDetailSkeleton extends StatelessWidget {
  const AdminActivityDetailSkeleton({super.key, this.showAudit = false});

  final bool showAudit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            14,
            AppSpacing.page,
            0,
          ),
          child: _SkeletonHeaderCard(),
        ),
        if (showAudit)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              12,
              AppSpacing.page,
              0,
            ),
            child: _SkeletonAuditCard(),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            18,
            AppSpacing.page,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppSection(
                title: '活动信息',
                icon: Icon(LucideIcons.info),
                items: <Widget>[_SkeletonRow()],
              ),
              AppSection(
                title: '审核记录',
                icon: Icon(LucideIcons.history),
                items: <Widget>[_SkeletonRow()],
              ),
              AppSection(
                title: '活动管理',
                icon: Icon(LucideIcons.clipboardList),
                items: <Widget>[
                  _SkeletonRow(),
                  _SkeletonRow(),
                  _SkeletonRow(),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SkeletonHeaderCard extends StatelessWidget {
  const _SkeletonHeaderCard();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SkeletonPill(width: 200, height: 19),
          const SizedBox(height: 10),
          const Row(
            spacing: 8,
            children: <Widget>[
              SkeletonPill(width: 56, height: 22),
              SkeletonPill(width: 72, height: 22),
            ],
          ),
          const SizedBox(height: 14),
          const SkeletonPill(width: 150, height: 12),
          const SizedBox(height: 8),
          const SkeletonPill(width: 120, height: 12),
          const SizedBox(height: 16),
          Container(
            height: 1,
            color: colors.onSurface.withValues(alpha: 0.06),
          ),
          const SizedBox(height: 14),
          const Row(
            children: <Widget>[
              Expanded(child: _SkeletonStat()),
              _SkeletonStatRule(),
              Expanded(child: _SkeletonStat()),
              _SkeletonStatRule(),
              Expanded(child: _SkeletonStat()),
            ],
          ),
        ],
      ),
    );
  }
}

class _SkeletonAuditCard extends StatelessWidget {
  const _SkeletonAuditCard();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      padding: EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SkeletonPill(width: 16, height: 16),
              SizedBox(width: 8),
              SkeletonPill(width: 72, height: 14),
            ],
          ),
          SizedBox(height: 12),
          SkeletonPill(width: 96, height: 40),
        ],
      ),
    );
  }
}

class _SkeletonStat extends StatelessWidget {
  const _SkeletonStat();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: <Widget>[
        SkeletonPill(width: 44, height: 18),
        SizedBox(height: 6),
        SkeletonPill(width: 34, height: 10),
      ],
    );
  }
}

class _SkeletonStatRule extends StatelessWidget {
  const _SkeletonStatRule();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: ColorScheme.of(context).onSurface.withValues(alpha: 0.07),
    );
  }
}

/// Same metrics as [AppListRow]: 16 side padding, 34 badge, 16 title gap.
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: <Widget>[
          SkeletonPill(width: 34, height: 34),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonPill(width: 108, height: 12),
                SizedBox(height: 7),
                SkeletonPill(width: 160, height: 10),
              ],
            ),
          ),
          SizedBox(width: 12),
          SkeletonPill(width: 14, height: 14),
        ],
      ),
    );
  }
}
