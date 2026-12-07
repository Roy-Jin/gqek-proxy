/// Membership scope captured at sign-in: which activity types the account can
/// create. Team membership of any level unlocks volunteer activities;
/// organisation membership only counts with administrator rights and unlocks
/// cultural and sports activities.
class UserScope {
  const UserScope({this.hasTeam = false, this.hasOrg = false});

  final bool hasTeam;

  /// True when the user is an administrator or leader of some organisation.
  final bool hasOrg;

  bool get hasMembership => hasTeam || hasOrg;

  factory UserScope.fromJson(Map<String, dynamic> json) {
    return UserScope(
      hasTeam: json['hasTeam'] == true,
      hasOrg: json['hasOrg'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'hasTeam': hasTeam,
    'hasOrg': hasOrg,
  };
}
