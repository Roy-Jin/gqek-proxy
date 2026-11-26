import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modules/auth/state/session_controller.dart';
import '../../modules/auth/ui/login_page.dart';
import '../pages/boot_page.dart';
import '../shell/root_shell.dart';

/// Auth gate replacing go_router's redirect logic.
class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SessionState session = ref.watch(sessionProvider);
    if (!session.authChecked) return const BootPage();
    if (!session.isAuthed) return const LoginPage();
    return const RootShell();
  }
}
