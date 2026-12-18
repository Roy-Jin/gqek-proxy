import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_backend.dart';
import '../../../core/storage/app_storage.dart';
import '../domain/saved_account.dart';
import '../domain/user_brief.dart';

final NotifierProvider<AccountsController, List<SavedAccount>>
accountsProvider = NotifierProvider<AccountsController, List<SavedAccount>>(
  AccountsController.new,
);

final Provider<List<AccountSummary>> accountSummariesProvider =
    Provider<List<AccountSummary>>((Ref ref) {
      final List<SavedAccount> sorted =
          List<SavedAccount>.of(ref.watch(accountsProvider))
            ..sort((SavedAccount a, SavedAccount b) {
              return b.lastUsedAt.compareTo(a.lastUsedAt);
            });
      return sorted
          .map((SavedAccount account) {
            return AccountSummary(
              userId: account.user.userId,
              userName: account.user.userName,
              nickName: account.user.nickName,
              schoolName: account.user.schoolName,
              avatar: account.user.avatar,
              backend: account.backend,
            );
          })
          .toList(growable: false);
    });

class AccountsController extends Notifier<List<SavedAccount>> {
  AppStorage get _storage => ref.read(appStorageProvider);

  @override
  List<SavedAccount> build() {
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.accountsKey);
    final List<dynamic> raw = (json?['accounts'] as List?) ?? const <dynamic>[];
    final List<SavedAccount> accounts = raw
        .whereType<Map>()
        .map((Map item) => SavedAccount.fromJson(item.cast<String, dynamic>()))
        .toList();
    accounts.sort((SavedAccount a, SavedAccount b) {
      return b.lastUsedAt.compareTo(a.lastUsedAt);
    });
    return accounts;
  }

  void remember(
    UserBrief user,
    String token, [
    String loginMethod = '',
    ApiBackend backend = ApiBackend.app,
  ]) {
    final String id = user.userId;
    if (id.isEmpty || token.isEmpty) return;

    final List<SavedAccount> next = List<SavedAccount>.of(state);
    final int index = next.indexWhere(
      (SavedAccount item) =>
          item.user.userId == id && item.backend == backend,
    );
    final String previousMethod = index >= 0 ? next[index].loginMethod : '';

    final SavedAccount record = SavedAccount(
      user: user,
      token: token,
      lastUsedAt: DateTime.now().millisecondsSinceEpoch,
      loginMethod: loginMethod.isNotEmpty ? loginMethod : previousMethod,
      backend: backend,
    );
    if (index >= 0) {
      next[index] = record;
    } else {
      next.add(record);
    }
    state = next;
    _persist();
  }

  void forget(String userId, [ApiBackend backend = ApiBackend.app]) {
    state = state
        .where(
          (SavedAccount item) =>
              !(item.user.userId == userId && item.backend == backend),
        )
        .toList(growable: false);
    _persist();
    // Saved pages of a removed account must not outlive its login.
    unawaited(_storage.clearCache(AppStorage.cacheScope(backend, userId)));
  }

  SavedAccount? findByKey(String key) {
    for (final SavedAccount account in state) {
      if (account.key == key) return account;
    }
    return null;
  }

  SavedAccount? findByUserId(
    String userId, [
    ApiBackend backend = ApiBackend.app,
  ]) {
    for (final SavedAccount account in state) {
      if (account.user.userId == userId && account.backend == backend) {
        return account;
      }
    }
    return null;
  }

  void _persist() {
    _storage.writeJson(AppStorage.accountsKey, <String, Object?>{
      'accounts': state.map((SavedAccount item) => item.toJson()).toList(),
    });
  }
}
