import 'package:flutter/widgets.dart';

import '../../../core/config/app_config.dart';
import '../../../core/ui/design/design.dart';
import 'widgets/disclaimer_document.dart';

/// Full disclaimer text, rendered as an in-app document.
class StatementPage extends StatelessWidget {
  const StatementPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSubpageScaffold(
      title: AppConfig.statementTitle,
      body: AppPageBody(
        children: const <Widget>[
          DisclaimerDocument(
            intro: '请在使用本软件前仔细阅读以下内容。继续使用即表示您已理解并同意本声明。',
          ),
        ],
      ),
    );
  }
}
