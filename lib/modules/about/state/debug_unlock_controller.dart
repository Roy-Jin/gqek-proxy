import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Debug entry unlock flag. The Vue3 app kept it in sessionStorage, so it only
/// lives for the current app session.
final NotifierProvider<DebugUnlockController, bool> debugUnlockedProvider =
    NotifierProvider<DebugUnlockController, bool>(DebugUnlockController.new);

class DebugUnlockController extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() {
    if (state) return;
    state = true;
  }
}
