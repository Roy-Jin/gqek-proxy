import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/ui/design/design.dart';
import '../../core/ui/widgets/app_logo.dart';
import '../../modules/about/ui/widgets/disclaimer_document.dart';
import '../state/disclaimer_consent_controller.dart';

/// Blocks the app on first launch until the user accepts the disclaimer.
class DisclaimerConsentPage extends ConsumerWidget {
  const DisclaimerConsentPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPageScaffold(
      title: AppConfig.statementTitle,
      body: Column(
        children: <Widget>[
          Expanded(
            child: AppPageBody(
              children: <Widget>[
                Column(
                  children: <Widget>[
                    const AppLogo(size: 72),
                    const SizedBox(height: 12),
                    Text(
                      AppConfig.appName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                const DisclaimerDocument(
                  intro:
                      '在使用 赣青二课代理平台（以下简称“本软件”）前，请仔细阅读并充分理解本声明。'
                      '点击“同意”表示你已阅读并理解以下内容；如不想继续，可点击“退出”。',
                ),
              ],
            ),
          ),
          _ConsentActions(
            onExit: () => SystemNavigator.pop(),
            onAccept: () =>
                ref.read(disclaimerConsentProvider.notifier).accept(),
          ),
        ],
      ),
    );
  }
}

class _ConsentActions extends StatelessWidget {
  const _ConsentActions({required this.onExit, required this.onAccept});

  final VoidCallback onExit;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: SurfaceLevel.page.colorOf(colors)),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: appContentMaxWidth + AppSpacing.page * 2,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.page,
                vertical: 12,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AppButton(
                      label: '退出',
                      tone: AppButtonTone.neutral,
                      onPressed: onExit,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(label: '同意', onPressed: onAccept),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
