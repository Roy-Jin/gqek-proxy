import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/app_storage.dart';
import '../providers/app_providers.dart';

final NotifierProvider<DisclaimerConsentController, bool>
disclaimerConsentProvider =
    NotifierProvider<DisclaimerConsentController, bool>(
      DisclaimerConsentController.new,
    );

/// Remembers whether the user accepted the disclaimer before using the app.
class DisclaimerConsentController extends Notifier<bool> {
  @override
  bool build() {
    final SharedPreferences prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(AppStorage.disclaimerAcceptedKey) ?? false;
  }

  Future<void> accept() async {
    await ref
        .read(sharedPreferencesProvider)
        .setBool(AppStorage.disclaimerAcceptedKey, true);
    state = true;
  }
}
