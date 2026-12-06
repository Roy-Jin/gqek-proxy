import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../domain/disclaimer_content.dart';

/// Renders the shared disclaimer as a single document.
class DisclaimerDocument extends StatelessWidget {
  const DisclaimerDocument({super.key, required this.intro});

  final String intro;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SelectionArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              intro,
              style: TextStyle(
                fontSize: 13,
                height: 1.7,
                color: colors.onSurfaceVariant,
              ),
            ),
            for (
              int index = 0;
              index < disclaimerClauses.length;
              index++
            ) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                '${index + 1}. ${disclaimerClauses[index].title}',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                disclaimerClauses[index].body,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.7,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              '如对本声明有任何疑问，可通过 QQ ${AppConfig.contactQq} 联系开发者。',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
