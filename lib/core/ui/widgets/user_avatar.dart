import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'app_network_image.dart';

/// Round avatar for a person; falls back to the name's initial.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.url,
    required this.name,
    this.size = 40,
  });

  final String url;

  /// Display name; its first character is shown when [url] is empty.
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String label = name.trim();
    final Widget fallback = Container(
      alignment: Alignment.center,
      color: colors.primaryContainer,
      child: Text(
        label.isEmpty ? '?' : label.substring(0, 1).toUpperCase(),
        maxLines: 1,
        style: TextStyle(
          fontSize: size * 0.38,
          fontWeight: FontWeight.w700,
          color: colors.onPrimaryContainer,
        ),
      ),
    );
    return Semantics(
      label: label,
      image: true,
      child: ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: url.isEmpty
              ? fallback
              : url.startsWith('assets/')
              ? Image.asset(
                  url,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : AppNetworkImage(
                  url: url,
                  fit: BoxFit.cover,
                  memCacheWidth: (size * 3).round(),
                  fallback: fallback,
                ),
        ),
      ),
    );
  }
}
