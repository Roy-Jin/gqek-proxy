import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/app_network_image.dart';
import '../../domain/activity_models.dart';
import 'activity_status_chip.dart';

/// Cover fading into the page: the bar stays legible on bright photos and the
/// glass card below reads as a pane lifted off the image.
class ActivityHeroCover extends StatelessWidget {
  const ActivityHeroCover({
    super.key,
    required this.cover,
    required this.cultural,
  });

  final String cover;
  final bool cultural;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SizedBox(
      height: 240,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ActivityCover(url: cover, cultural: cultural),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  colors.scrim.withValues(alpha: 0.20),
                  colors.scrim.withValues(alpha: 0.05),
                  SurfaceLevel.page.colorOf(colors),
                ],
                stops: const <double>[0, 0.55, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ActivityCover extends StatelessWidget {
  const ActivityCover({super.key, required this.url, required this.cultural});

  final String url;
  final bool cultural;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget image = url.isEmpty
        ? Container(
            color: colors.primaryContainer,
            alignment: Alignment.center,
            child: cultural
                ? GlyphIcon(
                    AppGlyphs.palette,
                    size: 26,
                    color: colors.onPrimaryContainer.withValues(alpha: 0.7),
                  )
                : Icon(
                    LucideIcons.heartHandshake,
                    size: 26,
                    color: colors.onPrimaryContainer.withValues(alpha: 0.7),
                  ),
          )
        : AppNetworkImage(url: url, fit: BoxFit.cover, memCacheWidth: 1080);

    return SizedBox.expand(child: image);
  }
}

/// Identity card under the cover: name, tags and the three headline numbers.
class ActivityHeaderCard extends StatelessWidget {
  const ActivityHeaderCard({
    super.key,
    required this.detail,
    this.sports = false,
    this.listDuration = '',
    this.hostOverride,
    this.footer,
  });

  final ActivityDetail detail;
  final bool sports;
  final String listDuration;
  final String? hostOverride;
  final Widget? footer;

  /// Sports details may omit the duration, so fall back to the row value or
  /// the class-hour entries (both equal the credit shown in the list).
  String _credit() {
    final List<String> candidates = <String>[
      listDuration,
      detail.duration,
      ...detail.classHours,
    ];
    for (final String raw in candidates) {
      final String value = raw.trim();
      if (value.isEmpty) continue;
      final double? number = double.tryParse(value);
      if (number != null && number == 0) continue;
      return value;
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final int? limit = detail.limitPeople;
    final String people =
        '${detail.memberNum}${limit != null && limit > 0 ? '/$limit' : ''}';
    final String fund = detail.fund.isEmpty ? '—' : detail.fund;
    final String credit = _credit();
    final String host = hostOverride ?? detail.maintainerName;
    final List<String> owner = <String>[
      if (detail.studentName.isNotEmpty) detail.studentName,
      if (detail.studentPhone.isNotEmpty) detail.studentPhone,
    ];

    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            detail.activityName.isEmpty ? '未命名活动' : detail.activityName,
            style: TextStyle(
              fontSize: 19,
              height: 1.3,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              ActivityStatusChip(status: detail.status),
              if (detail.activityClassifyName.isNotEmpty)
                AppPill(
                  label: detail.activityClassifyName,
                  background: colors.surfaceContainerHighest,
                  foreground: colors.onSurfaceVariant,
                ),
            ],
          ),
          if (detail.processName.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              detail.processName,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (host.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            ActivityMetaLine(
              icon: const Icon(LucideIcons.landmark),
              text: host,
            ),
          ],
          if (owner.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            ActivityMetaLine(
              icon: const GlyphIcon(AppGlyphs.account),
              text: owner.join(' · '),
            ),
          ],
          const SizedBox(height: 16),
          Container(height: 1, color: colors.onSurface.withValues(alpha: 0.06)),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: ActivityStat(label: '参与人数', value: people, unit: '人'),
              ),
              const ActivityStatRule(),
              Expanded(
                child: sports
                    ? ActivityStat(
                        label: '活动学分',
                        value: credit,
                        unit: credit == '—' ? '' : '分',
                      )
                    : ActivityStat(
                        label: '活动时长',
                        value: detail.duration.isEmpty ? '—' : detail.duration,
                        unit: detail.duration.isEmpty ? '' : '小时',
                      ),
              ),
              const ActivityStatRule(),
              Expanded(
                child: ActivityStat(
                  label: '活动经费',
                  value: fund,
                  unit: fund == '—' ? '' : '元',
                ),
              ),
            ],
          ),
          if (footer != null) ...<Widget>[const SizedBox(height: 14), footer!],
        ],
      ),
    );
  }
}

class ActivityMetaLine extends StatelessWidget {
  const ActivityMetaLine({super.key, required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Row(
      children: <Widget>[
        IconTheme(
          data: IconThemeData(
            size: 15,
            color: colors.primary.withValues(alpha: 0.85),
          ),
          child: icon,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class ActivityStat extends StatelessWidget {
  const ActivityStat({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            if (unit.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class ActivityStatRule extends StatelessWidget {
  const ActivityStatRule({super.key});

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
