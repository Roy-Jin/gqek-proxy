import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/native_service.dart';
import '../../modules/auth/state/session_controller.dart';
import '../../modules/auth/ui/login_page.dart';
import '../state/disclaimer_consent_controller.dart';
import '../pages/boot_page.dart';
import '../shell/root_shell.dart';
import '../shell/admin_root_shell.dart';
import 'disclaimer_consent_page.dart';

/// Auth and first-launch disclaimer gate replacing go_router's redirect logic.
class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SessionState session = ref.watch(sessionProvider);
    final bool consentAccepted = ref.watch(disclaimerConsentProvider);
    final String accountKey =
        '${session.backend.id}:${session.user?.userId ?? ''}';
    final Widget child = !consentAccepted
        ? const DisclaimerConsentPage()
        : !session.authChecked
        ? const BootPage()
        : !session.isAuthed
        ? const LoginPage()
        // Keyed by account so switching users rebuilds the shell from scratch,
        // exactly like signing in on the login page does.
        : session.isAdmin
        ? AdminRootShell(key: ValueKey<String>(accountKey))
        : RootShell(key: ValueKey<String>(accountKey));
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
