import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/native_service.dart';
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
    final Widget child = !session.authChecked
        ? const BootPage()
        : !session.isAuthed
        ? const LoginPage()
        : const RootShell();
    // At the root a system back moves the app to the background instead of
    // finishing the task, so it resumes where the user left it.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(NativeService.moveToBackground());
      },
      child: child,
    );
  }
}
