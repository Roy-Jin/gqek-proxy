import '../../../core/network/api_backend.dart';
import 'user_brief.dart';

class SavedAccount {
  const SavedAccount({
    required this.user,
    required this.token,
    required this.lastUsedAt,
    this.loginMethod = '',
    this.backend = ApiBackend.app,
  });

  final UserBrief user;
  final String token;
  final int lastUsedAt;
  final String loginMethod;
  final ApiBackend backend;

  /// Unique key across the app and admin backends.
  String get key => '${backend.id}:${user.userId}';

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      user: UserBrief.fromJson(json),
      token: (json['token'] as String?) ?? '',
      lastUsedAt: (json['lastUsedAt'] as num?)?.toInt() ?? 0,
      loginMethod: (json['loginMethod'] as String?) ?? '',
      backend: ApiBackend.parse(json['backend']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...user.toJson(),
    'token': token,
    'lastUsedAt': lastUsedAt,
    'loginMethod': loginMethod,
    'backend': backend.id,
  };

  SavedAccount copyWith({
    UserBrief? user,
    String? token,
    int? lastUsedAt,
    String? loginMethod,
    ApiBackend? backend,
  }) {
    return SavedAccount(
      user: user ?? this.user,
      token: token ?? this.token,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      loginMethod: loginMethod ?? this.loginMethod,
      backend: backend ?? this.backend,
    );
  }
}

class AccountSummary {
  const AccountSummary({
    required this.userId,
    required this.userName,
    this.nickName = '',
    this.schoolName = '',
    this.avatar = '',
    this.backend = ApiBackend.app,
  });

  final String userId;
  final String userName;
  final String nickName;
  final String schoolName;
  final String avatar;
  final ApiBackend backend;

  String get key => '${backend.id}:$userId';
}
