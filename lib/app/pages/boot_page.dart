import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/ui/widgets/app_logo.dart';
import '../../modules/auth/state/session_controller.dart';

/// First-launch gate: validates the persisted token before RootGate moves on.
class BootPage extends ConsumerStatefulWidget {
  const BootPage({super.key});

  @override
  ConsumerState<BootPage> createState() => _BootPageState();
}

class _BootPageState extends ConsumerState<BootPage> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(sessionProvider.notifier).checkAuth(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Stack(
      children: <Widget>[
        Positioned(
          top: -140,
          left: -80,
          right: -80,
          child: Container(
            height: 360,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: <Color>[
                  colors.primaryContainer.withValues(alpha: 0.9),
                  colors.primaryContainer.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const AppLogo(size: 84),
              const SizedBox(height: 22),
              const Text(
                '赣青',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '学生活动与志愿服务',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              ActivityIndicator(size: 20, color: colors.primary),
            ],
          ),
        ),
      ],
    );
  }
}
