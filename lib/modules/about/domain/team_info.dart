class TeamInfo {
  const TeamInfo({
    this.teamId = '',
    this.teamName = '',
    this.teamAvatar = '',
    this.memberFlag = 0,
  });

  final String teamId;
  final String teamName;
  final String teamAvatar;

  /// 1 means the current user leads this team.
  final int memberFlag;

  factory TeamInfo.fromJson(Map<String, dynamic> json) {
    return TeamInfo(
      teamId: _readString(json['teamId']),
      teamName: _readString(json['teamName']),
      teamAvatar: _readString(json['teamAvatar']),
      memberFlag: _readInt(json['memberFlag']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'teamId': teamId,
    'teamName': teamName,
    'teamAvatar': teamAvatar,
    'memberFlag': memberFlag,
  };

  static String _readString(Object? value) {
    if (value is String) return value;
    if (value is num) return value.toString();
    return '';
  }

  static int _readInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}
