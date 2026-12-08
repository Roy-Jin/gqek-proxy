import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../domain/disclaimer_content.dart';

/// Renders the shared disclaimer with the same hierarchy FlClash uses: one
/// highlighted intro card, then numbered sections with circular badges.
class DisclaimerDocument extends StatelessWidget {
  const DisclaimerDocument({super.key, required this.intro});

  final String intro;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DisclaimerIntro(text: intro),
          for (
            int index = 0;
            index < disclaimerClauses.length;
            index++
          )
            _DisclaimerTerm(
              index: index + 1,
              title: disclaimerClauses[index].title,
              content: disclaimerClauses[index].body,
            ),
          const SizedBox(height: 28),
          Text(
            '如对本声明有任何疑问，可通过 QQ ${AppConfig.contactQq} 联系开发者。',
            style: AppTextStyle.footnote.of(context).copyWith(
              color: colors.onSurfaceVariant,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _DisclaimerIntro extends StatelessWidget {
  const _DisclaimerIntro({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colors),
        shape: AppShape.xl,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            GlyphIcon(AppGlyphs.gavel, size: 28, color: colors.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                style: AppTextStyle.subheadline.of(context).copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisclaimerTerm extends StatelessWidget {
  const _DisclaimerTerm({
    required this.index,
    required this.title,
    required this.content,
  });

  static const double _badgeSize = 28;

  final int index;
  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.raisedSurfaceLevel.colorOf(colors),
                  shape: AppShape.full,
                ),
                child: SizedBox.square(
                  dimension: _badgeSize,
                  child: Center(
                    child: Text(
                      '$index',
                      style: AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: AppTextStyle.headline.of(context)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TermParagraphs(content),
        ],
      ),
    );
  }
}

class _TermParagraphs extends StatelessWidget {
  const _TermParagraphs(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final TextStyle style = AppTextStyle.subheadline.of(context).copyWith(
      color: colors.onSurfaceVariant,
      height: 1.6,
    );
    final List<String> paragraphs = text.split('\n\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int index = 0; index < paragraphs.length; index++)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
            child: Text(paragraphs[index], style: style),
          ),
      ],
    );
  }
}
