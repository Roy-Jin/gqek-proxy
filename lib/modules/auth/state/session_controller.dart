import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/state/app_reload_provider.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/ui/toast_service.dart';
import '../data/auth_api.dart';
import '../domain/saved_account.dart';
import '../domain/user_brief.dart';
import '../domain/user_scope.dart';
import 'accounts_controller.dart';

/// Shown when an account has no team and no organisation admin rights.
const String kNoMembershipMessage = '当前账号未加入任何团队，也未在任何组织中担任管理员及以上职务，无法登录';

class SessionState {
  const SessionState({
    this.token = '',
    this.isAuthed = false,
    this.authChecked = false,
    this.loginMethod = '',
    this.user,
    this.scope,
    this.pending,
  });

  final String token;
  final bool isAuthed;
  final bool authChecked;
  final String loginMethod;
  final UserBrief? user;

  /// Which activity types the account may create; null until resolved.
  final UserScope? scope;

  /// The session parked while the reader adds another account.
  ///
  /// Adding an account used to drop the current token entirely, so switching
  /// back to a saved account left the reader signed out. The parked session is
  /// kept here and replaced once the new account signs in.
  final Map<String, dynamic>? pending;

  bool get addingAccount => pending != null;

  factory SessionState.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? user = (json['user'] as Map?)
        ?.cast<String, dynamic>();
    final Map<String, dynamic>? scope = (json['scope'] as Map?)
        ?.cast<String, dynamic>();
    final Map<String, dynamic>? pending = (json['pending'] as Map?)
        ?.cast<String, dynamic>();
    return SessionState(
      token: (json['token'] as String?) ?? '',
      isAuthed: json['isAuthed'] == true,
      authChecked: json['authChecked'] == true,
      loginMethod: (json['loginMethod'] as String?) ?? '',
      user: user == null ? null : UserBrief.fromJson(user),
      scope: scope == null ? null : UserScope.fromJson(scope),
      pending: pending,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'token': token,
    'isAuthed': isAuthed,
    'authChecked': authChecked,
    'loginMethod': loginMethod,
    'user': user?.toJson(),
    'scope': scope?.toJson(),
    'isOnline': true,
    if (pending != null) 'pending': pending,
  };

  SessionState copyWith({
    String? token,
    bool? isAuthed,
    bool? authChecked,
    String? loginMethod,
    UserBrief? user,
    UserScope? scope,
    bool clearUser = false,
    Map<String, dynamic>? pending,
    bool clearPending = false,
  }) {
    return SessionState(
      token: token ?? this.token,
      isAuthed: isAuthed ?? this.isAuthed,
      authChecked: authChecked ?? this.authChecked,
      loginMethod: loginMethod ?? this.loginMethod,
      user: clearUser ? null : (user ?? this.user),
      scope: scope ?? this.scope,
      pending: clearPending ? null : (pending ?? this.pending),
    );
  }
}

final NotifierProvider<SessionController, SessionState> sessionProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

class SessionController extends Notifier<SessionState> {
  AppStorage get _storage => ref.read(appStorageProvider);

  AuthApi get _api => ref.read(authApiProvider);

  AccountsController get _accounts => ref.read(accountsProvider.notifier);

  @override
  SessionState build() {
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.globalKey);
    return SessionState.fromJson(json ?? <String, dynamic>{});
  }

  void setToken(String value) {
    state = state.copyWith(token: value.trim());
    _persist();
  }

  void setLoginMethod(String value) {
    state = state.copyWith(loginMethod: value);
    _persist();
  }

  void setUser(UserBrief user) {
    state = state.copyWith(user: user);
    _persist();
  }

  /// Adopt a token whose [user] and [scope] were already validated.
  void loginWithUser(
    UserBrief user, {
    required String token,
    required String method,
    UserScope? scope,
  }) {
    state = state.copyWith(
      token: token.trim(),
      loginMethod: method,
      user: user,
      scope: scope,
      isAuthed: true,
      authChecked: true,
      clearPending: true,
    );
    _persist();
    rememberCurrent();
  }

  /// Reset in-memory auth state; keeps `authChecked` truthy so the login page renders.
  void clear() {
    state = const SessionState(authChecked: true);
    _persist();
  }

  Future<void> logout() async {
    try {
      await _api.logout();
    } catch (_) {
      // Local logout must succeed even when the server call fails.
    }
    forgetCurrent();
    state = const SessionState(authChecked: true);
    await _storage.remove(AppStorage.globalKey);
  }

  void rememberCurrent() {
    final UserBrief? user = state.user;
    if (user == null) return;
    _accounts.remember(user, state.token, state.loginMethod);
  }

  void forgetCurrent() {
    String? id = state.user?.userId;
    if (id == null || id.isEmpty) {
      for (final SavedAccount account in _accounts.state) {
        if (account.token == state.token) {
          id = account.user.userId;
          break;
        }
      }
    }
    if (id != null && id.isNotEmpty) _accounts.forget(id);
  }

  Future<void> refreshCurrentUser() async {
    if (state.token.isEmpty) return;
    try {
      final UserBrief user = await _api.getInfo();
      // An unchanged profile needs no rebuild and no storage write; a refresh
      // that rewrote SharedPreferences stalled the UI while it fsynced.
      if (_sameUser(user, state.user) &&
          _accounts.findByUserId(user.userId) != null) {
        return;
      }
      state = state.copyWith(user: user);
      _persist();
      _accounts.remember(user, state.token, state.loginMethod);
    } catch (_) {
      // About page falls back to placeholders when fields are missing.
    }
  }

  static bool _sameUser(UserBrief user, UserBrief? other) {
    if (other == null) return false;
    return user.userId == other.userId &&
        user.userName == other.userName &&
        user.nickName == other.nickName &&
        user.schoolName == other.schoolName &&
        user.schoolId == other.schoolId &&
        user.avatar == other.avatar &&
        user.className == other.className &&
        user.userType == other.userType &&
        user.orgName == other.orgName &&
        user.orgId == other.orgId &&
        user.deptId == other.deptId &&
        user.phone == other.phone &&
        listEquals(user.roles, other.roles);
  }

  /// Validate a saved token, adopt it, then refresh every account-scoped list.
  ///
  /// Nothing is dropped until the new token has answered `getInfo`, so a dead
  /// saved account leaves the reader on the session they were already using.
  Future<void> switchAccount(SavedAccount account) async {
    final UserBrief user = await _api.getInfo(token: account.token);
    final UserScope scope = await _api.fetchScope(
      userId: user.userId,
      schoolId: user.schoolId,
      token: account.token,
    );
    if (!scope.hasMembership) {
      throw ApiException(kNoMembershipMessage);
    }
    state = state.copyWith(
      token: account.token,
      loginMethod: account.loginMethod,
      user: user,
      scope: scope,
      isAuthed: true,
      authChecked: true,
      clearPending: true,
    );
    _persist();
    _accounts.remember(user, account.token, account.loginMethod);
    _bumpReload();
  }

  /// Parks the current session and shows the login page for a new account.
  void beginAddAccount() {
    if (state.token.isEmpty || state.addingAccount) return;
    rememberCurrent();
    final Map<String, dynamic> parked = state.toJson();
    state = SessionState(authChecked: true, pending: parked);
    _persist();
  }

  /// Validate the persisted token on boot; mirrors App.vue's checkAuth().
  Future<void> checkAuth() async {
    final String token = state.token;
    if (token.isEmpty) {
      state = state.copyWith(isAuthed: false, authChecked: true);
      _persist();
      return;
    }
    try {
      final UserBrief user = await _api.getInfo();
      final UserScope scope = await _api.fetchScope(
        userId: user.userId,
        schoolId: user.schoolId,
      );
      if (!scope.hasMembership) {
        forgetCurrent();
        clear();
        ToastService.error(kNoMembershipMessage);
        return;
      }
      state = state.copyWith(
        user: user,
        scope: scope,
        isAuthed: true,
        authChecked: true,
      );
      _persist();
      rememberCurrent();
    } on ApiException catch (error) {
      if (error.status != null) {
        forgetCurrent();
        clear();
      } else {
        state = state.copyWith(isAuthed: false, authChecked: true);
        _persist();
      }
    } catch (_) {
      state = state.copyWith(isAuthed: false, authChecked: true);
      _persist();
    }
  }

  /// 401 guard: only the active token can expire a session.
  void handleSessionExpired(String failedToken) {
    if (failedToken.isEmpty || state.token != failedToken) return;
    clear();
    for (final SavedAccount account in _accounts.state) {
      if (account.token == failedToken) {
        _accounts.forget(account.user.userId);
        break;
      }
    }
    ToastService.error('登录已失效，请重新登录');
  }

  /// Lets every account-scoped list know it should refetch.
  void _bumpReload() {
    ref.read(appReloadProvider.notifier).state++;
  }

  void _persist() {
    _storage.writeJson(AppStorage.globalKey, state.toJson());
  }
}
