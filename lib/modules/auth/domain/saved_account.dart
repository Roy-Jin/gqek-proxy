import 'user_brief.dart';

class SavedAccount {
  const SavedAccount({
    required this.user,
    required this.token,
    required this.lastUsedAt,
    this.loginMethod = '',
  });

  final UserBrief user;
  final String token;
  final int lastUsedAt;
  final String loginMethod;

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      user: UserBrief.fromJson(json),
      token: (json['token'] as String?) ?? '',
      lastUsedAt: (json['lastUsedAt'] as num?)?.toInt() ?? 0,
      loginMethod: (json['loginMethod'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...user.toJson(),
    'token': token,
    'lastUsedAt': lastUsedAt,
    'loginMethod': loginMethod,
  };

  SavedAccount copyWith({
    UserBrief? user,
    String? token,
    int? lastUsedAt,
    String? loginMethod,
  }) {
    return SavedAccount(
      user: user ?? this.user,
      token: token ?? this.token,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      loginMethod: loginMethod ?? this.loginMethod,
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
  });

  final String userId;
  final String userName;
  final String nickName;
  final String schoolName;
  final String avatar;
}
