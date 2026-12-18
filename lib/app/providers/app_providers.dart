import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/app_storage.dart';
import '../../modules/activity/data/activity_api.dart';
import '../../modules/activity/data/activity_form_store.dart';
import '../../modules/auth/data/auth_api.dart';
import '../../modules/auth/state/session_controller.dart';

final Provider<SharedPreferences> sharedPreferencesProvider =
    Provider<SharedPreferences>(
      (Ref ref) =>
          throw UnimplementedError('SharedPreferences must be overridden'),
    );

final Provider<AppStorage> appStorageProvider = Provider<AppStorage>(
  (Ref ref) => AppStorage(ref.watch(sharedPreferencesProvider)),
);

final Provider<AuthApi> authApiProvider = Provider<AuthApi>(
  (Ref ref) => AuthApi(ref.watch(apiClientProvider)),
);

final Provider<ActivityApi> activityApiProvider = Provider<ActivityApi>(
  (Ref ref) => ActivityApi(ref.watch(apiClientProvider)),
);

final Provider<ActivityFormStore> activityFormStoreProvider =
    Provider<ActivityFormStore>(
      (Ref ref) => ActivityFormStore(ref.watch(appStorageProvider)),
    );

/// Reads the token lazily so a session change never rebuilds the HTTP client.
final Provider<ApiClient> apiClientProvider = Provider<ApiClient>((Ref ref) {
  return ApiClient(
    baseUrlResolver: () =>
        AppConfig.baseUrlFor(ref.read(sessionProvider).backend),
    tokenResolver: () => ref.read(sessionProvider).token,
    onUnauthorized: (String token) =>
        ref.read(sessionProvider.notifier).handleSessionExpired(token),
  );
});
