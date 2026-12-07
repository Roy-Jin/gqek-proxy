import '../../../core/utils/json_read.dart';

const String culturalActivityClassifyId = '1852671226462961666';
const String culturalActivityClassifyName = '文体活动及会务服务类';

enum ActivityCreateKind {
  volunteer,
  cultural;

  bool get isCultural => this == ActivityCreateKind.cultural;

  String get pageTitle => isCultural ? '创建文体活动' : '创建志愿活动';

  String get activityType => isCultural ? '0' : '2';

  String get processProType => isCultural ? '0' : '3';

  String? get processStatus => isCultural ? null : '0';

  int? get processOpeType => isCultural ? 60 : null;
}

class ActivityTeamOption {
  const ActivityTeamOption({
    this.teamId = '',
    this.teamName = '',
    this.avatar = '',
  });

  final String teamId;
  final String teamName;

  /// An OSS file id or a full URL, resolved by the shared avatar widget.
  final String avatar;

  factory ActivityTeamOption.fromJson(Map<String, dynamic> json) {
    return ActivityTeamOption(
      teamId: jsonText(json['teamId']),
      teamName: jsonText(json['teamName']),
      avatar: jsonText(json['teamAvatar']),
    );
  }
}

class ActivityDeptOption {
  const ActivityDeptOption({
    this.deptId = '',
    this.deptName = '',
    this.memberFlag = 0,
    this.identity = 0,
    this.avatar = '',
  });

  final String deptId;
  final String deptName;

  /// 1 means the signed-in user leads this department, mirroring `TeamInfo`.
  final int memberFlag;

  /// 1 admin, 2 owner in `deptApply/list`; 0 when unknown.
  final int identity;

  /// An OSS file id or a full URL, resolved by the shared avatar widget.
  final String avatar;

  bool get isOwned => memberFlag == 1;

  factory ActivityDeptOption.fromJson(Map<String, dynamic> json) {
    final String avatarUrl = jsonText(json['avatarUrl']);
    return ActivityDeptOption(
      deptId: jsonText(json['deptId']),
      deptName: jsonText(json['deptName']),
      memberFlag: _readInt(json['memberFlag']),
      identity: _readInt(json['identity']),
      avatar: avatarUrl.isNotEmpty ? avatarUrl : jsonText(json['avatar']),
    );
  }

  static int _readInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}

class ActivityClassifyOption {
  const ActivityClassifyOption({this.classifyId = '', this.classifyName = ''});

  final String classifyId;
  final String classifyName;

  factory ActivityClassifyOption.fromJson(Map<String, dynamic> json) {
    return ActivityClassifyOption(
      classifyId: jsonText(json['classifyId']),
      classifyName: jsonText(json['classifyName']),
    );
  }
}

class ActivityProcessOption {
  const ActivityProcessOption({
    this.processId = '',
    this.processName = '',
    this.processDesc = '',
  });

  final String processId;
  final String processName;
  final String processDesc;

  factory ActivityProcessOption.fromJson(Map<String, dynamic> json) {
    return ActivityProcessOption(
      processId: jsonText(json['processId']),
      processName: jsonText(json['processName']),
      processDesc: jsonText(json['processDesc']),
    );
  }
}

class ActivityUserCandidate {
  const ActivityUserCandidate({
    this.userId = '',
    this.nickName = '',
    this.userName = '',
    this.instructTime = '',
  });

  final String userId;
  final String nickName;
  final String userName;
  final String instructTime;

  String get displayName => nickName.isNotEmpty ? nickName : userName;

  factory ActivityUserCandidate.fromJson(Map<String, dynamic> json) {
    return ActivityUserCandidate(
      userId: jsonText(json['userId']),
      nickName: jsonText(json['nickName']),
      userName: jsonText(json['userName']),
      instructTime: jsonText(json['instructTime']),
    );
  }
}
