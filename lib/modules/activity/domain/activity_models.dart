import '../../../core/utils/json_read.dart';

enum ActivityTab {
  volunteer('volunteer', '志愿活动'),
  sports('sports', '文体活动');

  const ActivityTab(this.query, this.label);

  final String query;
  final String label;

  static ActivityTab parse(Object? value) =>
      value == 'sports' ? ActivityTab.sports : ActivityTab.volunteer;
}

enum ChipTone { neutral, primary, success, warning, info, danger }

class ActivityStatus {
  ActivityStatus._();

  static const Map<int, String> labels = <int, String>{
    0: '草稿',
    1: '待审核',
    2: '待报名',
    3: '正在报名',
    4: '待开始',
    5: '进行中',
    6: '等待完结',
    7: '完结审核',
    8: '完结被驳',
    9: '完结被拒',
    10: '已完结',
    98: '已取消',
    99: '被驳回',
  };

  static String labelOf(int status) => labels[status] ?? '状态 $status';

  static ChipTone toneOf(int status) {
    if (status == 10) return ChipTone.success;
    if (status == 5) return ChipTone.primary;
    if (status == 8 || status == 9 || status == 98 || status == 99) {
      return ChipTone.danger;
    }
    if (status == 1 || status == 6 || status == 7) return ChipTone.warning;
    if (status >= 2 && status <= 4) return ChipTone.info;
    return ChipTone.neutral;
  }
}

class ActivityTeacher {
  const ActivityTeacher({
    this.name = '',
    this.instructTime = '',
    this.instructLabel = '',
  });

  final String name;
  final String instructTime;
  final String instructLabel;

  factory ActivityTeacher.fromJson(Map<String, dynamic> json) {
    return ActivityTeacher(
      name: jsonText(json['teacherName']),
      instructTime: jsonText(json['instructTime']),
      instructLabel: jsonText(json['instructLabel']),
    );
  }

  /// "1.5小时" style summary used by the detail page; the label follows the
  /// hour setting and is not shown separately.
  String get summary {
    return instructTime.isEmpty ? '' : '$instructTime小时';
  }
}

class ActivityItem {
  const ActivityItem({
    required this.activityId,
    required this.activityName,
    this.activityAvatarUrl = '',
    this.maintainerName = '',
    this.maintainerId = '',
    this.createBy = '',
    this.teacherName = '',
    this.activityClassifyName = '',
    this.activityLocation = '',
    this.duration = '',
    this.memberNum = 0,
    this.status = 0,
    this.activityStartTime = '',
    this.activityEndTime = '',
  });

  final String activityId;
  final String activityName;
  final String activityAvatarUrl;
  final String maintainerName;
  final String maintainerId;
  final String createBy;
  final String teacherName;
  final String activityClassifyName;
  final String activityLocation;
  final String duration;
  final int memberNum;
  final int status;
  final String activityStartTime;
  final String activityEndTime;

  factory ActivityItem.fromJson(ActivityTab tab, Map<String, dynamic> json) {
    final String attendTime = jsonText(json['attendTime']);
    final String serviceTime = jsonText(json['serviceTime']);
    final String duration = tab == ActivityTab.volunteer
        ? (serviceTime.isNotEmpty ? serviceTime : attendTime)
        : attendTime;
    return ActivityItem(
      activityId: jsonText(json['activityId']),
      activityName: jsonText(json['activityName']),
      activityAvatarUrl: jsonText(json['activityAvatarUrl']),
      maintainerName: jsonText(json['maintainerName']),
      maintainerId: jsonText(json['maintainerId']),
      createBy: jsonText(json['createBy']),
      teacherName: jsonText(json['teacherName']),
      activityClassifyName: jsonText(json['activityClassifyName']),
      activityLocation: jsonText(json['activityLocation']),
      duration: duration,
      memberNum: jsonInt(json['memberNum']),
      status: jsonInt(json['status']),
      activityStartTime: jsonText(json['activityStartTime']),
      activityEndTime: jsonText(json['activityEndTime']),
    );
  }

  /// Round-trips [toJson] output; the tab-specific duration was already
  /// resolved when the row was cached.
  factory ActivityItem.fromCache(Map<String, dynamic> json) {
    return ActivityItem(
      activityId: jsonText(json['activityId']),
      activityName: jsonText(json['activityName']),
      activityAvatarUrl: jsonText(json['activityAvatarUrl']),
      maintainerName: jsonText(json['maintainerName']),
      maintainerId: jsonText(json['maintainerId']),
      createBy: jsonText(json['createBy']),
      teacherName: jsonText(json['teacherName']),
      activityClassifyName: jsonText(json['activityClassifyName']),
      activityLocation: jsonText(json['activityLocation']),
      duration: jsonText(json['duration']),
      memberNum: jsonInt(json['memberNum']),
      status: jsonInt(json['status']),
      activityStartTime: jsonText(json['activityStartTime']),
      activityEndTime: jsonText(json['activityEndTime']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'activityId': activityId,
    'activityName': activityName,
    'activityAvatarUrl': activityAvatarUrl,
    'maintainerName': maintainerName,
    'maintainerId': maintainerId,
    'createBy': createBy,
    'teacherName': teacherName,
    'activityClassifyName': activityClassifyName,
    'activityLocation': activityLocation,
    'duration': duration,
    'memberNum': memberNum,
    'status': status,
    'activityStartTime': activityStartTime,
    'activityEndTime': activityEndTime,
  };
}

class ActivityDetail {
  const ActivityDetail({
    required this.activityId,
    required this.activityName,
    this.maintainerName = '',
    this.studentName = '',
    this.studentPhone = '',
    this.activityClassifyName = '',
    this.activityLocation = '',
    this.attendTime = '',
    this.serviceTime = '',
    this.activityStartTime = '',
    this.activityEndTime = '',
    this.registerStartTime = '',
    this.registerEndTime = '',
    this.memberNum = 0,
    this.status = 0,
    this.activityAvatarUrl = '',
    this.activityAvatarImg = '',
    this.activityAvatar = '',
    this.processName = '',
    this.fund = '',
    this.teacherName = '',
    this.content = '',
    this.purpose = '',
    this.teachers = const <ActivityTeacher>[],
    this.classHours = const <String>[],
    this.limitPeople,
    this.signFlag = '',
    this.signOutFlag = '',
    this.activityDegree = 0,
    this.signUpType = 1,
    this.checkinFlag = 1,
    this.taskFlag = 0,
  });

  final String activityId;
  final String activityName;
  final String maintainerName;
  final String studentName;
  final String studentPhone;
  final String activityClassifyName;
  final String activityLocation;
  final String attendTime;
  final String serviceTime;
  final String activityStartTime;
  final String activityEndTime;
  final String registerStartTime;
  final String registerEndTime;
  final int memberNum;
  final int status;
  final String activityAvatarUrl;
  final String activityAvatarImg;

  /// Raw cover reference; usually an OSS file id that needs a URL lookup.
  final String activityAvatar;
  final String processName;
  final String fund;
  final String teacherName;
  final String content;
  final String purpose;
  final List<ActivityTeacher> teachers;
  final List<String> classHours;

  /// Null when the activity has no registration cap.
  final int? limitPeople;
  final String signFlag;
  final String signOutFlag;

  /// 1 school, 2 college, 3 major, 4 class.
  final int activityDegree;

  /// 0 unlimited, 1 individual, 2 team.
  final int signUpType;

  /// 0 none, 1 sign in and out, 2 sign in, 3 sign out.
  final int checkinFlag;

  /// 0 no, 1 yes, 2 unlimited.
  final int taskFlag;

  String get duration => serviceTime.isNotEmpty ? serviceTime : attendTime;

  String get degreeLabel => switch (activityDegree) {
    1 => '校级',
    2 => '院系级',
    3 => '专业',
    4 => '班级',
    _ => '—',
  };

  String get signUpTypeLabel => switch (signUpType) {
    1 => '个人',
    2 => '团队',
    _ => '不限',
  };

  String get checkinFlagLabel => switch (checkinFlag) {
    1 => '签到+签退',
    2 => '签到',
    3 => '签退',
    _ => '无需考勤',
  };

  String get taskFlagLabel => switch (taskFlag) {
    1 => '是',
    2 => '不限',
    _ => '否',
  };

  factory ActivityDetail.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? limit = jsonMap(json['activitiyLimitInfoVo']);
    final int? limitPeople = limit == null
        ? null
        : (limit['limitPeople'] == null ? null : jsonInt(limit['limitPeople']));
    return ActivityDetail(
      activityId: jsonText(json['activityId']),
      activityName: jsonText(json['activityName']),
      maintainerName: jsonText(json['maintainerName']),
      studentName: jsonText(json['studentName']),
      studentPhone: jsonText(json['studentPhone']),
      activityClassifyName: jsonText(json['activityClassifyName']),
      activityLocation: jsonText(json['activityLocation']),
      attendTime: jsonText(json['attendTime']),
      serviceTime: jsonText(json['serviceTime']),
      activityStartTime: jsonText(json['activityStartTime']),
      activityEndTime: jsonText(json['activityEndTime']),
      registerStartTime: jsonText(json['registerStartTime']),
      registerEndTime: jsonText(json['registerEndTime']),
      memberNum: jsonInt(json['memberNum']),
      status: jsonInt(json['status']),
      activityAvatarUrl: jsonText(json['activityAvatarUrl']),
      activityAvatarImg: jsonText(json['activityAvatarImg']),
      activityAvatar: jsonText(json['activityAvatar']),
      processName: jsonText(json['processName']),
      fund: jsonText(json['fund']),
      teacherName: jsonText(json['teacherName']),
      // The detail payload carries the intro as activityMsg; content is kept
      // as a fallback for responses that use the form's field naming.
      content: jsonText(json['activityMsg']).isNotEmpty
          ? jsonText(json['activityMsg'])
          : jsonText(json['content']),
      purpose: jsonText(json['purpose']),
      teachers: jsonMapList(
        json['activitiyTeacherVoList'],
      ).map(ActivityTeacher.fromJson).toList(growable: false),
      classHours: jsonMapList(json['activitiyClassHourList'])
          .map((Map<String, dynamic> item) => jsonText(item['attendTime']))
          .where((String value) => value.isNotEmpty)
          .toList(growable: false),
      limitPeople: limitPeople,
      signFlag: jsonText(json['signFlag']),
      signOutFlag: jsonText(json['signOutFlag']),
      activityDegree: jsonInt(json['activityDegree']),
      signUpType: jsonInt(limit?['signUpType'] ?? json['signUpType']),
      checkinFlag: json['checkinFlag'] == null
          ? 1
          : jsonInt(json['checkinFlag']),
      taskFlag: jsonInt(json['taskFlag']),
    );
  }

  ActivityDetail copyWith({String? signFlag, String? signOutFlag}) {
    return ActivityDetail(
      activityId: activityId,
      activityName: activityName,
      maintainerName: maintainerName,
      studentName: studentName,
      studentPhone: studentPhone,
      activityClassifyName: activityClassifyName,
      activityLocation: activityLocation,
      attendTime: attendTime,
      serviceTime: serviceTime,
      activityStartTime: activityStartTime,
      activityEndTime: activityEndTime,
      registerStartTime: registerStartTime,
      registerEndTime: registerEndTime,
      memberNum: memberNum,
      status: status,
      activityAvatarUrl: activityAvatarUrl,
      activityAvatarImg: activityAvatarImg,
      activityAvatar: activityAvatar,
      processName: processName,
      fund: fund,
      teacherName: teacherName,
      content: content,
      purpose: purpose,
      teachers: teachers,
      classHours: classHours,
      limitPeople: limitPeople,
      signFlag: signFlag ?? this.signFlag,
      signOutFlag: signOutFlag ?? this.signOutFlag,
      activityDegree: activityDegree,
      signUpType: signUpType,
      checkinFlag: checkinFlag,
      taskFlag: taskFlag,
    );
  }
}

class MemberInfo {
  const MemberInfo({
    this.memberId = '',
    required this.studentId,
    this.studentName = '',
    this.userName = '',
    this.collegeName = '',
    this.majorName = '',
    this.className = '',
    this.signNum = 0,
    this.signOutNum = 0,
    this.studentIdentity = 0,
    this.avatarUrl = '',
    this.phone = '',
  });

  final String memberId;
  final String studentId;
  final String studentName;
  final String userName;
  final String collegeName;
  final String majorName;
  final String className;
  final int signNum;
  final int signOutNum;

  /// 0 normal member, 1 activity admin, 2 assistant.
  final int studentIdentity;
  final String avatarUrl;
  final String phone;

  factory MemberInfo.fromJson(Map<String, dynamic> json) {
    return MemberInfo(
      memberId: jsonText(json['memberId']),
      studentId: jsonText(json['studentId']),
      studentName: jsonText(json['studentName']),
      userName: jsonText(json['userName']),
      collegeName: jsonText(json['collegeName']),
      majorName: jsonText(json['majorName']),
      className: jsonText(json['className']),
      signNum: jsonInt(json['signNum']),
      signOutNum: jsonInt(json['signOutNum']),
      studentIdentity: jsonInt(json['studentIdentity']),
      avatarUrl: jsonText(json['avatarUrl']),
      phone: jsonText(json['phone']),
    );
  }

  /// Student and class combined for the member list subtitle.
  String get classLine {
    final List<String> parts = <String>[
      if (collegeName.isNotEmpty) collegeName,
      if (className.isNotEmpty) className,
    ];
    return parts.join(' · ');
  }

  bool matches(String query) {
    final String needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return <String>[
      studentName,
      userName,
      studentId,
      collegeName,
      majorName,
      className,
    ].any((String value) => value.toLowerCase().contains(needle));
  }
}

class StudentUser {
  const StudentUser({
    required this.userId,
    this.userName = '',
    this.nickName = '',
    this.className = '',
    this.collegeName = '',
    this.avatarUrl = '',
    this.userNameAndNickName = '',
  });

  final String userId;
  final String userName;
  final String nickName;
  final String className;
  final String collegeName;
  final String avatarUrl;
  final String userNameAndNickName;

  factory StudentUser.fromJson(Map<String, dynamic> json) {
    return StudentUser(
      userId: jsonText(json['userId']),
      userName: jsonText(json['userName']),
      nickName: jsonText(json['nickName']),
      className: jsonText(json['className']),
      collegeName: jsonText(json['collegeName']),
      avatarUrl: jsonText(json['avatarUrl']),
      userNameAndNickName: jsonText(json['userNameAndNickName']),
    );
  }

  String get displayName => nickName.isNotEmpty ? nickName : userName;
}

/// File metadata returned by the OSS upload and lookup endpoints.
class OSSFileInfo {
  const OSSFileInfo({required this.ossId, this.url = '', this.name = ''});

  final String ossId;
  final String url;
  final String name;

  factory OSSFileInfo.fromJson(Map<String, dynamic> json) {
    return OSSFileInfo(
      ossId: jsonText(json['ossId']),
      url: jsonText(json['url']),
      name: jsonText(json['name']),
    );
  }
}

/// Pending signup audit row from the todo list endpoint.
class SignupAuditRow {
  const SignupAuditRow({
    required this.businessId,
    this.fromUserName = '',
    this.createTime = '',
    this.messageTitle = '',
    this.messageContent = '',
    this.link = '',
  });

  final String businessId;
  final String fromUserName;
  final String createTime;
  final String messageTitle;
  final String messageContent;
  final String link;

  /// Activity id carried by [link]; empty when the link has no id.
  String get linkedActivityId {
    final Uri? uri = Uri.tryParse(link);
    final Map<String, String> query =
        uri?.queryParameters ?? const <String, String>{};
    for (final String key in const <String>['activityId', 'businessId', 'id']) {
      final String value = (query[key] ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  factory SignupAuditRow.fromJson(Map<String, dynamic> json) {
    return SignupAuditRow(
      businessId: jsonText(json['businessId']),
      fromUserName: jsonText(json['fromUserName']),
      createTime: jsonText(json['createTime']),
      messageTitle: jsonText(json['messageTitle']),
      messageContent: jsonText(json['messageContent']),
      link: jsonText(json['link']),
    );
  }
}
