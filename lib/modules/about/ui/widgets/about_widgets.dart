import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/app_network_image.dart';

/// The identity card both the about page and the accounts page show, so the
/// two pages share one card instead of two that merely look alike.
class AccountIdentityCard extends StatelessWidget {
  const AccountIdentityCard({
    super.key,
    required this.userName,
    required this.schoolLabel,
    required this.avatarUrl,
    required this.avatarName,
    this.accountLabel = '',
    this.teamLabel = '',
    this.nameTrailing,
  });

  final String userName;

  /// Account name line under the title; hidden when empty.
  final String accountLabel;

  /// Team line under the name; hidden when empty.
  final String teamLabel;
  final String schoolLabel;
  final String avatarUrl;

  /// Fallback initial for the avatar when [avatarUrl] is empty.
  final String avatarName;

  /// Sits right after the name, as the version pill does.
  final Widget? nameTrailing;

  @override
  Widget build(BuildContext context) {
    final Widget? nameTrailing = this.nameTrailing;
    return AppCard(
      glass: true,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Row(
        children: <Widget>[
          TeamAvatar(
            avatarUrl: avatarUrl,
            teamName: avatarName,
            size: 58,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    if (nameTrailing != null) ...<Widget>[
                      const SizedBox(width: 8),
                      nameTrailing,
                    ],
                  ],
                ),
                if (accountLabel.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  _MetaLine(
                    icon: const GlyphIcon(AppGlyphs.account),
                    text: accountLabel,
                  ),
                ],
                if (teamLabel.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 7),
                  _MetaLine(
                    icon: const Icon(LucideIcons.users),
                    text: teamLabel,
                  ),
                ],
                const SizedBox(height: 3),
                _MetaLine(
                  icon: const Icon(LucideIcons.graduationCap),
                  text: schoolLabel,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Row(
      children: <Widget>[
        IconTheme(
          data: IconThemeData(size: 14, color: colors.onSurfaceVariant),
          child: icon,
        ),
        const SizedBox(width: 6),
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

/// Team avatar with an initial fallback, shared by the account page.
class TeamAvatar extends StatelessWidget {
  const TeamAvatar({
    super.key,
    required this.avatarUrl,
    required this.teamName,
    this.size = 56,
  });

  final String avatarUrl;
  final String teamName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (avatarUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: SizedBox(
          width: size,
          height: size,
          child: AppNetworkImage(
            url: avatarUrl,
            fit: BoxFit.cover,
            memCacheWidth: (size * 3).round(),
          ),
        ),
      );
    }
    final String initial = teamName.isEmpty
        ? 'LOGO'
        : teamName.substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        maxLines: 1,
        style: TextStyle(
          fontSize: size * 0.3,
          fontWeight: FontWeight.w700,
          color: colors.onPrimaryContainer,
        ),
      ),
    );
  }
}
