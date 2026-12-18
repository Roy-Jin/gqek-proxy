import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart' show rootNavigatorKey;

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_backend.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/state/app_reload_provider.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/ui/design/sheets.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/json_read.dart';
import '../data/auth_api.dart';
import '../domain/saved_account.dart';
import '../domain/school_option.dart';
import '../domain/user_brief.dart';
import '../domain/user_scope.dart';
import 'accounts_controller.dart';

/// Shown when an account belongs to no team and holds no organisation admin role.
const String kNoMembershipMessage = '本辅助工具仅面向团队及组织管理员（负责人）使用，当前账号暂无使用权限！';

/// Sign-in refused because the account has no eligible membership.
class NoMembershipException extends ApiException {
  NoMembershipException() : super(kNoMembershipMessage);
}

class SessionState {
  const SessionState({
    this.token = '',
    this.isAuthed = false,
    this.authChecked = false,
    this.loginMethod = '',
    this.user,
    this.scope,
    this.backend = ApiBackend.app,
    this.permissions = const <String>[],
  });

  final String token;
  final bool isAuthed;
  final bool authChecked;
  final String loginMethod;
  final UserBrief? user;

  /// Which activity types the account may create; null until resolved.
  final UserScope? scope;

  /// Target server of the signed-in account.
  final ApiBackend backend;

  /// Menu permissions returned by the backend `/getInfo`.
  final List<String> permissions;

  bool get isAdmin => backend == ApiBackend.admin;

  /// Storage namespace for per-account page caches.
  String get cacheScope =>
      AppStorage.cacheScope(backend, user?.userId ?? '');

  factory SessionState.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? user = (json['user'] as Map?)
        ?.cast<String, dynamic>();
    final Map<String, dynamic>? scope = (json['scope'] as Map?)
        ?.cast<String, dynamic>();
    final List<String> permissions =
        (json['permissions'] as List?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const <String>[];
    return SessionState(
      token: (json['token'] as String?) ?? '',
      isAuthed: json['isAuthed'] == true,
      authChecked: json['authChecked'] == true,
      loginMethod: (json['loginMethod'] as String?) ?? '',
      user: user == null ? null : UserBrief.fromJson(user),
      scope: scope == null ? null : UserScope.fromJson(scope),
      backend: ApiBackend.parse(json['backend']),
      permissions: permissions,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'token': token,
    'isAuthed': isAuthed,
    'authChecked': authChecked,
    'loginMethod': loginMethod,
    'user': user?.toJson(),
    'scope': scope?.toJson(),
    'backend': backend.id,
    'permissions': permissions,
    'isOnline': true,
  };

  SessionState copyWith({
    String? token,
    bool? isAuthed,
    bool? authChecked,
    String? loginMethod,
    UserBrief? user,
    UserScope? scope,
    ApiBackend? backend,
    List<String>? permissions,
    bool clearUser = false,
    bool clearScope = false,
  }) {
    return SessionState(
      token: token ?? this.token,
      isAuthed: isAuthed ?? this.isAuthed,
      authChecked: authChecked ?? this.authChecked,
      loginMethod: loginMethod ?? this.loginMethod,
      user: clearUser ? null : (user ?? this.user),
      scope: clearScope ? null : (scope ?? this.scope),
      backend: backend ?? this.backend,
      permissions: permissions ?? this.permissions,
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
    ApiBackend backend = ApiBackend.app,
    List<String> permissions = const <String>[],
  }) {
    state = state.copyWith(
      token: token.trim(),
      loginMethod: method,
      user: user,
      scope: scope,
      clearScope: backend == ApiBackend.admin || scope == null,
      backend: backend,
      permissions: permissions,
      isAuthed: true,
      authChecked: true,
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
    _accounts.remember(user, state.token, state.loginMethod, state.backend);
  }

  void forgetCurrent() {
    final String? id = state.user?.userId;
    if (id != null && id.isNotEmpty) {
      _accounts.forget(id, state.backend);
      return;
    }
    for (final SavedAccount account in _accounts.state) {
      if (account.token == state.token) {
        _accounts.forget(account.user.userId, account.backend);
        break;
      }
    }
  }

  Future<void> refreshCurrentUser() async {
    if (state.token.isEmpty) return;
    final ApiBackend backend = state.backend;
    try {
      final UserBrief user = await _api.getInfo();
      // An unchanged profile needs no rebuild and no storage write; a refresh
      // that rewrote SharedPreferences stalled the UI while it fsynced.
      final bool unchanged =
          _sameUser(user, state.user) &&
          listEquals(user.permissions, state.permissions) &&
          _accounts.findByUserId(user.userId, backend) != null;
      if (unchanged) return;
      state = state.copyWith(
        user: user,
        permissions: backend == ApiBackend.admin
            ? user.permissions
            : state.permissions,
      );
      _persist();
      _accounts.remember(user, state.token, state.loginMethod, backend);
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
    final ApiBackend backend = account.backend;
    final String baseUrl = AppConfig.baseUrlFor(backend);
    final UserBrief user = await _api.getInfo(
      token: account.token,
      baseUrl: baseUrl,
    );
    UserScope? scope;
    if (backend == ApiBackend.admin) {
      scope = null;
    } else {
      scope = await _api.fetchScope(
        userId: user.userId,
        schoolId: _resolveSchoolId(user.schoolId),
        token: account.token,
        baseUrl: baseUrl,
      );
      if (!scope.hasMembership) {
        throw NoMembershipException();
      }
    }
    state = state.copyWith(
      token: account.token,
      loginMethod: account.loginMethod,
      user: user,
      scope: scope,
      clearScope: scope == null,
      backend: backend,
      permissions: backend == ApiBackend.admin
          ? user.permissions
          : const <String>[],
      isAuthed: true,
      authChecked: true,
    );
    _persist();
    _accounts.remember(user, account.token, account.loginMethod, backend);
    _bumpReload();
  }

  /// Validate the persisted token on boot; mirrors App.vue's checkAuth().
  Future<void> checkAuth() async {
    final String token = state.token;
    if (token.isEmpty) {
      state = state.copyWith(isAuthed: false, authChecked: true);
      _persist();
      return;
    }
    final ApiBackend backend = state.backend;
    final String baseUrl = AppConfig.baseUrlFor(backend);
    try {
      final UserBrief user = await _api.getInfo();
      UserScope? scope;
      if (backend != ApiBackend.admin) {
        scope = await _api.fetchScope(
          userId: user.userId,
          schoolId: _resolveSchoolId(user.schoolId),
          baseUrl: baseUrl,
        );
        if (!scope.hasMembership) {
          // The token cannot be used by this app, so drop the server session too.
          final String deniedToken = state.token;
          unawaited(
            _api
                .logout(token: deniedToken, baseUrl: baseUrl)
                .catchError((Object _) {}),
          );
          forgetCurrent();
          clear();
          final BuildContext? dialogContext = rootNavigatorKey.currentContext;
          if (dialogContext != null && dialogContext.mounted) {
            await showAppNotice(
              dialogContext,
              title: '无法登录',
              message: kNoMembershipMessage,
            );
          } else {
            ToastService.error(kNoMembershipMessage);
          }
          return;
        }
      }
      state = state.copyWith(
        user: user,
        scope: scope,
        clearScope: scope == null,
        permissions: backend == ApiBackend.admin
            ? user.permissions
            : state.permissions,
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
        _accounts.forget(account.user.userId, account.backend);
        break;
      }
    }
    ToastService.error('登录已失效，请重新登录');
  }

  /// Lets every account-scoped list know it should refetch.
  void _bumpReload() {
    ref.read(appReloadProvider.notifier).state++;
  }

  String _resolveSchoolId(String userSchoolId) {
    final Map<String, dynamic>? json = _storage.readJson(
      AppStorage.selectedSchoolKey,
    );
    final String selectedSchoolId = jsonText(json?['schoolId']);
    return SchoolSelection.resolveSchoolId(userSchoolId, selectedSchoolId);
  }

  void _persist() {
    _storage.writeJson(AppStorage.globalKey, state.toJson());
  }
}
