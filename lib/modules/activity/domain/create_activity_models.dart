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
    this.avatarOssId = '',
  });

  final String teamId;
  final String teamName;

  /// An OSS file id or a full URL, resolved by the shared avatar widget.
  final String avatar;

  /// Set when [avatar] is an OSS file id, which can be submitted as a cover.
  final String avatarOssId;

  factory ActivityTeamOption.fromJson(Map<String, dynamic> json) {
    final String avatar = jsonText(json['teamAvatar']);
    return ActivityTeamOption(
      teamId: jsonText(json['teamId']),
      teamName: jsonText(json['teamName']),
      avatar: avatar,
      avatarOssId: _isOssId(avatar) ? avatar : '',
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
    this.avatarOssId = '',
  });

  final String deptId;
  final String deptName;

  /// 1 means the signed-in user leads this department, mirroring `TeamInfo`.
  final int memberFlag;

  /// 1 admin, 2 owner in `deptApply/list`; 0 when unknown.
  final int identity;

  /// An OSS file id or a full URL, resolved by the shared avatar widget.
  final String avatar;

  /// Set when the organisation logo has an OSS file id.
  final String avatarOssId;

  bool get isOwned => memberFlag == 1;

  factory ActivityDeptOption.fromJson(Map<String, dynamic> json) {
    final String avatarUrl = jsonText(json['avatarUrl']);
    final String avatarOssId = jsonText(json['avatar']);
    return ActivityDeptOption(
      deptId: jsonText(json['deptId']),
      deptName: jsonText(json['deptName']),
      memberFlag: _readInt(json['memberFlag']),
      identity: _readInt(json['identity']),
      avatar: avatarUrl.isNotEmpty ? avatarUrl : avatarOssId,
      avatarOssId: _isOssId(avatarOssId) ? avatarOssId : '',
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
    this.phone = '',
    this.instructTime = '',
  });

  final String userId;
  final String nickName;
  final String userName;
  final String phone;
  final String instructTime;

  String get displayName => nickName.isNotEmpty ? nickName : userName;

  factory ActivityUserCandidate.fromJson(Map<String, dynamic> json) {
    return ActivityUserCandidate(
      userId: jsonText(json['userId']),
      nickName: jsonText(json['nickName']),
      userName: jsonText(json['userName']),
      phone: jsonText(json['phone']).isNotEmpty
          ? jsonText(json['phone'])
          : jsonText(json['phonenumber']),
      instructTime: jsonText(json['instructTime']),
    );
  }
}

/// Servers describe a logo either as a plain OSS id or as a URL (absolute or
/// host-relative). Only the former can be submitted as a poster id directly.
bool _isOssId(String value) =>
    value.isNotEmpty && !value.contains('/') && !value.contains(':');
