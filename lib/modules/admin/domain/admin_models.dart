import '../../../core/network/api_result.dart';
import '../../../core/utils/json_read.dart';

enum AdminActivityKind {
  volunteer('志愿活动'),
  cultural('文体活动');

  const AdminActivityKind(this.label);

  final String label;
}

bool adminBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final String text = '$value'.trim().toLowerCase();
  return text == 'true' || text == '1' || text == 'yes';
}

/// Reads a list out of an admin response, accepting bare arrays and paged envelopes.
List<Map<String, dynamic>> adminList(ApiResult result) {
  final Object? payload = result.payload;
  if (payload is List) return jsonMapList(payload);
  if (payload is Map) {
    if (payload['rows'] is List) return jsonMapList(payload['rows']);
    if (payload['data'] is List) return jsonMapList(payload['data']);
  }
  final Object? body = result.data;
  if (body is List) return jsonMapList(body);
  return result.rows;
}

Map<String, dynamic>? adminPayloadMap(ApiResult result) {
  final Object? payload = result.payload;
  if (payload is Map) return payload.cast<String, dynamic>();
  return result.map;
}

int adminTotal(ApiResult result) {
  if (result.map?['total'] != null) return result.total;
  final Object? payload = result.payload;
  if (payload is Map && payload['total'] != null) {
    final Object? value = payload['total'];
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }
  return 0;
}

class AdminDictItem {
  const AdminDictItem({
    required this.label,
    required this.value,
    this.listClass = '',
    this.cssClass = '',
  });

  final String label;
  final String value;
  final String listClass;
  final String cssClass;

  factory AdminDictItem.fromJson(Map<String, dynamic> json) {
    return AdminDictItem(
      label: jsonText(json['dictLabel']),
      value: jsonText(json['dictValue']),
      listClass: jsonText(json['listClass']),
      cssClass: jsonText(json['cssClass']),
    );
  }
}

String adminDictLabel(
  List<AdminDictItem> items,
  String value, [
  String? fallback,
]) {
  for (final AdminDictItem item in items) {
    if (item.value == value) return item.label;
  }
  return fallback ?? (value.isEmpty ? '—' : value);
}

class AdminClassifyOption {
  const AdminClassifyOption({
    required this.classifyId,
    required this.classifyName,
    this.covertHour = '',
  });

  final String classifyId;
  final String classifyName;
  final String covertHour;

  factory AdminClassifyOption.fromJson(Map<String, dynamic> json) {
    return AdminClassifyOption(
      classifyId: jsonText(json['classifyId']),
      classifyName: jsonText(json['classifyName']),
      covertHour: jsonText(json['covertHour']),
    );
  }
}

class AdminDeptOption {
  const AdminDeptOption({
    required this.deptId,
    required this.deptName,
    this.orgType = 0,
    this.avatar = '',
  });

  final String deptId;
  final String deptName;
  final int orgType;
  final String avatar;

  factory AdminDeptOption.fromJson(Map<String, dynamic> json) {
    final String avatarUrl = jsonText(json['avatarUrl']);
    final String avatar = jsonText(json['avatar']);
    return AdminDeptOption(
      deptId: jsonText(json['deptId']),
      deptName: jsonText(json['deptName']),
      orgType: jsonInt(json['orgType']),
      avatar: avatarUrl.isNotEmpty ? avatarUrl : avatar,
    );
  }
}

class AdminCollegeOption {
  const AdminCollegeOption({
    required this.collegeId,
    required this.collegeName,
  });

  final String collegeId;
  final String collegeName;

  factory AdminCollegeOption.fromJson(Map<String, dynamic> json) {
    return AdminCollegeOption(
      collegeId: jsonText(json['collegeId']),
      collegeName: jsonText(json['collegeName']),
    );
  }
}

class AdminMajorOption {
  const AdminMajorOption({required this.majorId, required this.majorName});

  final String majorId;
  final String majorName;

  factory AdminMajorOption.fromJson(Map<String, dynamic> json) {
    return AdminMajorOption(
      majorId: jsonText(json['majorId']),
      majorName: jsonText(json['majorName']),
    );
  }
}

class AdminClassOption {
  const AdminClassOption({required this.classId, required this.className});

  final String classId;
  final String className;

  factory AdminClassOption.fromJson(Map<String, dynamic> json) {
    return AdminClassOption(
      classId: jsonText(json['classId']),
      className: jsonText(json['className']),
    );
  }
}

class AdminSchoolOption {
  const AdminSchoolOption({required this.schoolId, required this.schoolName});

  final String schoolId;
  final String schoolName;

  factory AdminSchoolOption.fromJson(Map<String, dynamic> json) {
    return AdminSchoolOption(
      schoolId: jsonText(json['schoolId']),
      schoolName: jsonText(json['schoolName']),
    );
  }
}

class AdminProcessOption {
  const AdminProcessOption({
    required this.processId,
    required this.processName,
    this.processDesc = '',
  });

  final String processId;
  final String processName;
  final String processDesc;

  factory AdminProcessOption.fromJson(Map<String, dynamic> json) {
    return AdminProcessOption(
      processId: jsonText(json['processId']),
      processName: jsonText(json['processName']),
      processDesc: jsonText(json['processDesc']),
    );
  }
}

class AdminUserOption {
  const AdminUserOption({
    required this.userId,
    this.userName = '',
    this.nickName = '',
    this.phone = '',
    this.avatar = '',
  });

  final String userId;
  final String userName;
  final String nickName;
  final String phone;
  final String avatar;

  String get displayName {
    if (nickName.isNotEmpty && userName.isNotEmpty) {
      return '$nickName（$userName）';
    }
    return nickName.isNotEmpty ? nickName : userName;
  }

  factory AdminUserOption.fromJson(Map<String, dynamic> json) {
    return AdminUserOption(
      userId: jsonText(json['userId']),
      userName: jsonText(json['userName']),
      nickName: jsonText(json['nickName']),
      phone: jsonText(json['phonenumber']).isNotEmpty
          ? jsonText(json['phonenumber'])
          : jsonText(json['phone']),
      avatar: jsonText(json['avatar']),
    );
  }
}

class AdminTeamOption {
  const AdminTeamOption({
    required this.teamId,
    required this.teamName,
    this.avatar = '',
  });

  final String teamId;
  final String teamName;
  final String avatar;

  factory AdminTeamOption.fromJson(Map<String, dynamic> json) {
    final String teamAvatar = jsonText(json['teamAvatar']);
    final String avatarUrl = jsonText(json['avatarUrl']);
    final String avatar = jsonText(json['avatar']);
    return AdminTeamOption(
      teamId: jsonText(json['teamId']),
      teamName: jsonText(json['teamName']),
      avatar: teamAvatar.isNotEmpty
          ? teamAvatar
          : (avatarUrl.isNotEmpty ? avatarUrl : avatar),
    );
  }
}

class AdminActivityRow {
  const AdminActivityRow({
    required this.activityId,
    required this.activityName,
    this.activityAvatar = '',
    this.maintainerName = '',
    this.provinceFlag = '',
    this.studentName = '',
    this.studentPhone = '',
    this.activityClassifyName = '',
    this.attendTime = '',
    this.serviceTime = '',
    this.activityStartTime = '',
    this.activityEndTime = '',
    this.status = 0,
    this.scoreFlag = '',
    this.createBy = '',
    this.studentId = '',
    this.maintainerFlag = false,
    this.schoolAdministrator = false,
    this.historyFlag = '',
    this.suggestFlag = '',
    this.leaderName = '',
    this.raw = const <String, dynamic>{},
  });

  final String activityId;
  final String activityName;
  final String activityAvatar;
  final String maintainerName;
  final String provinceFlag;
  final String studentName;
  final String studentPhone;
  final String activityClassifyName;
  final String attendTime;
  final String serviceTime;
  final String activityStartTime;
  final String activityEndTime;
  final int status;
  final String scoreFlag;
  final String createBy;
  final String studentId;
  final bool maintainerFlag;
  final bool schoolAdministrator;
  final String historyFlag;
  final String suggestFlag;
  final String leaderName;
  final Map<String, dynamic> raw;

  factory AdminActivityRow.fromJson(Map<String, dynamic> json) {
    return AdminActivityRow(
      activityId: jsonText(json['activityId']),
      activityName: jsonText(json['activityName']),
      activityAvatar: jsonText(json['activityAvatarUrl']).isNotEmpty
          ? jsonText(json['activityAvatarUrl'])
          : jsonText(json['activityAvatar']),
      maintainerName: jsonText(json['maintainerName']),
      provinceFlag: jsonText(json['provinceFlag']),
      studentName: jsonText(json['studentName']),
      studentPhone: jsonText(json['studentPhone']),
      activityClassifyName: jsonText(json['activityClassifyName']),
      attendTime: jsonText(json['attendTime']),
      serviceTime: jsonText(json['serviceTime']),
      activityStartTime: jsonText(json['activityStartTime']),
      activityEndTime: jsonText(json['activityEndTime']),
      status: jsonInt(json['status']),
      scoreFlag: jsonText(json['scoreFlag']),
      createBy: jsonText(json['createBy']),
      studentId: jsonText(json['studentId']),
      maintainerFlag: adminBool(json['maintainerFlag']),
      schoolAdministrator: adminBool(json['schoolAdministrator']),
      historyFlag: jsonText(json['historyFlag']),
      suggestFlag: jsonText(json['suggestFlag']),
      leaderName: jsonText(json['leaderName']),
      raw: json,
    );
  }

  String get hostLabel => provinceFlag == '1' ? '省团委' : maintainerName;

  bool ownsRow(String userId) =>
      createBy == userId ||
      studentId == userId ||
      maintainerFlag ||
      schoolAdministrator;
}

class AdminMemberRow {
  const AdminMemberRow({
    this.memberId = '',
    this.studentId = '',
    this.studentName = '',
    this.userName = '',
    this.studentNo = '',
    this.collegeName = '',
    this.status = 0,
    this.dataSource = '',
    this.schoolScore = '',
    this.provinceScore = '',
    this.studentIdentity = 0,
    this.attendTime = '',
    this.signInfos = const <Map<String, dynamic>>[],
    this.taskInfoVos = const <Map<String, dynamic>>[],
  });

  final String memberId;
  final String studentId;
  final String studentName;
  final String userName;
  final String studentNo;
  final String collegeName;
  final int status;
  final String dataSource;
  final String schoolScore;
  final String provinceScore;
  final int studentIdentity;
  final String attendTime;
  final List<Map<String, dynamic>> signInfos;
  final List<Map<String, dynamic>> taskInfoVos;

  factory AdminMemberRow.fromJson(Map<String, dynamic> json) {
    final String no = jsonText(json['studentNo']).isNotEmpty
        ? jsonText(json['studentNo'])
        : jsonText(json['userName']);
    return AdminMemberRow(
      memberId: jsonText(json['memberId']),
      studentId: jsonText(json['studentId']),
      studentName: jsonText(json['studentName']),
      userName: jsonText(json['userName']),
      studentNo: no,
      collegeName: jsonText(json['collegeName']),
      status: jsonInt(json['status']),
      dataSource: jsonText(json['dataSource']),
      schoolScore: jsonText(json['schoolScore']),
      provinceScore: jsonText(json['provinceScore']),
      studentIdentity: jsonInt(json['studentIdentity']),
      attendTime: jsonText(json['attendTime']),
      signInfos: jsonMapList(json['signInfos']),
      taskInfoVos: jsonMapList(json['taskInfoVos']),
    );
  }

  String get displayName {
    if (studentIdentity == 1) return '$studentName（管理员）';
    if (studentIdentity == 2) return '$studentName（协管员）';
    return studentName;
  }
}

class AdminTeamMemberRow {
  const AdminTeamMemberRow({
    this.memberUserName = '',
    this.memberName = '',
    this.phone = '',
    this.memberFlag = 0,
    this.studentId = '',
    this.memberUserId = '',
  });

  final String memberUserName;
  final String memberName;
  final String phone;
  final int memberFlag;
  final String studentId;
  final String memberUserId;

  factory AdminTeamMemberRow.fromJson(Map<String, dynamic> json) {
    return AdminTeamMemberRow(
      memberUserName: jsonText(json['memberUserName']),
      memberName: jsonText(json['memberName']),
      phone: jsonText(json['phone']),
      memberFlag: jsonInt(json['memberFlag']),
      studentId: jsonText(json['studentId']),
      memberUserId: jsonText(json['memberUserId']),
    );
  }
}

class AdminTeamApplicationRow {
  const AdminTeamApplicationRow({
    this.teamId = '',
    this.teamName = '',
    this.teamCreationName = '',
    this.teamUserNo = '',
    this.teamNum = 0,
    this.status = 0,
    this.teamAvatar = '',
  });

  final String teamId;
  final String teamName;
  final String teamCreationName;
  final String teamUserNo;
  final int teamNum;
  final int status;
  final String teamAvatar;

  factory AdminTeamApplicationRow.fromJson(Map<String, dynamic> json) {
    return AdminTeamApplicationRow(
      teamId: jsonText(json['teamId']),
      teamName: jsonText(json['teamName']),
      teamCreationName: jsonText(json['teamCreationName']),
      teamUserNo: jsonText(json['teamUserNo']),
      teamNum: jsonInt(json['teamNum']),
      status: jsonInt(json['status']),
      teamAvatar: jsonText(json['teamAvatar']),
    );
  }
}

class AdminAuditRow {
  const AdminAuditRow({
    this.id = '',
    this.auditId = '',
    this.businessName = '',
    this.businessDesc = '',
    this.initiatorUserName = '',
    this.auditOption = '',
    this.businessTypeName = '',
    this.operationTypeName = '',
    this.auditResult = '',
    this.auditTime = '',
    this.createTime = '',
    this.link = '',
    this.operationType = '',
    this.businessId = '',
    this.raw = const <String, dynamic>{},
  });

  final String id;
  final String auditId;
  final String businessName;
  final String businessDesc;
  final String initiatorUserName;
  final String auditOption;
  final String businessTypeName;
  final String operationTypeName;
  final String auditResult;
  final String auditTime;
  final String createTime;
  final String link;
  final String operationType;
  final String businessId;
  final Map<String, dynamic> raw;

  factory AdminAuditRow.fromJson(Map<String, dynamic> json) {
    return AdminAuditRow(
      id: jsonText(json['id']),
      auditId: jsonText(json['auditId']),
      businessName: jsonText(json['businessName']),
      businessDesc: jsonText(json['businessDesc']),
      initiatorUserName: jsonText(json['initiatorUserName']),
      auditOption: jsonText(json['auditOption']),
      businessTypeName: jsonText(json['businessTypeName']),
      operationTypeName: jsonText(json['operationTypeName']),
      auditResult: jsonText(json['auditResult']),
      auditTime: jsonText(json['auditTime']),
      createTime: jsonText(json['createTime']),
      link: jsonText(json['link']),
      operationType: jsonText(json['operationType']),
      businessId: jsonText(json['businessId']),
      raw: json,
    );
  }

  /// Attachment id embedded in the row link query, when present.
  String get linkOssId {
    final Uri? uri = Uri.tryParse(link);
    final Map<String, String> query =
        uri?.queryParameters ?? const <String, String>{};
    for (final String key in const <String>['ossId', 'ossIds', 'fileId']) {
      final String value = (query[key] ?? '').trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }
}

class AdminTrajectoryRow {
  const AdminTrajectoryRow({
    this.actualAuditName = '',
    this.auditOption = '',
    this.auditTime = '',
    this.auditResult = '',
    this.auditUserNameList = const <String>[],
  });

  final String actualAuditName;
  final String auditOption;
  final String auditTime;
  final String auditResult;
  final List<String> auditUserNameList;

  factory AdminTrajectoryRow.fromJson(Map<String, dynamic> json) {
    final Object? names = json['auditUserNameList'];
    final List<String> userNames = names is List
        ? names
              .map((Object? item) {
                if (item is Map) {
                  return jsonText(item['nickName']).isNotEmpty
                      ? jsonText(item['nickName'])
                      : jsonText(item['userName']);
                }
                return jsonText(item);
              })
              .where((String item) => item.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    return AdminTrajectoryRow(
      actualAuditName: jsonText(json['actualAuditName']),
      auditOption: jsonText(json['auditOption']),
      auditTime: jsonText(json['auditTime']),
      auditResult: jsonText(json['auditResult']),
      auditUserNameList: userNames,
    );
  }
}

class AdminStudentRow {
  const AdminStudentRow({
    required this.userId,
    this.nickName = '',
    this.userName = '',
    this.sex = '',
    this.identity = '',
    this.campusName = '',
    this.collegeName = '',
    this.majorName = '',
    this.grade = '',
    this.className = '',
    this.integrityValue = '',
    this.hours = '',
    this.score = '',
    this.creditHour = '',
    this.status = '',
    this.schoolId = '',
    this.userType = '1',
    this.phonenumber = '',
    this.email = '',
    this.qqAccount = '',
    this.wxAccount = '',
    this.classId = '',
    this.collegeId = '',
    this.majorId = '',
    this.nation = '',
    this.raw = const <String, dynamic>{},
  });

  final String userId;
  final String nickName;
  final String userName;
  final String sex;
  final String identity;
  final String campusName;
  final String collegeName;
  final String majorName;
  final String grade;
  final String className;
  final String integrityValue;
  final String hours;
  final String score;
  final String creditHour;
  final String status;
  final String schoolId;
  final String userType;
  final String phonenumber;
  final String email;
  final String qqAccount;
  final String wxAccount;
  final String classId;
  final String collegeId;
  final String majorId;
  final String nation;
  final Map<String, dynamic> raw;

  static bool isNormalStatus(Object? value) {
    if (value is num) return value == 1;
    final String text = '$value'.trim().toLowerCase();
    if (text.isEmpty || text == 'null') return false;
    final double? parsed = double.tryParse(text);
    if (parsed != null) return parsed == 1;
    return text == 'true';
  }

  bool get isNormal => isNormalStatus(status);

  factory AdminStudentRow.fromJson(Map<String, dynamic> json) {
    return AdminStudentRow(
      userId: jsonText(json['userId']),
      nickName: jsonText(json['nickName']),
      userName: jsonText(json['userName']),
      sex: jsonText(json['sex']),
      identity: jsonText(json['identity']),
      campusName: jsonText(json['campusName']),
      collegeName: jsonText(json['collegeName']),
      majorName: jsonText(json['majorName']),
      grade: jsonText(json['grade']),
      className: jsonText(json['className']),
      integrityValue: jsonText(json['integrityValue']),
      hours: jsonText(json['hours']),
      score: jsonText(json['score']),
      creditHour: jsonText(json['creditHour']),
      status: jsonText(json['status']).trim(),
      schoolId: jsonText(json['schoolId']),
      userType: jsonText(json['userType']).isEmpty
          ? '1'
          : jsonText(json['userType']),
      phonenumber: jsonText(json['phonenumber']),
      email: jsonText(json['email']),
      qqAccount: jsonText(json['qqAccount']),
      wxAccount: jsonText(json['wxAccount']),
      classId: jsonText(json['classId']),
      collegeId: jsonText(json['collegeId']),
      majorId: jsonText(json['majorId']),
      nation: jsonText(json['nation']),
      raw: json,
    );
  }
}

class AdminReportStudent {
  const AdminReportStudent({
    this.avatar = '',
    this.nickName = '',
    this.userName = '',
    this.sex = '',
    this.collegeName = '',
    this.majorName = '',
    this.className = '',
    this.grade = '',
    this.identity = '',
  });

  final String avatar;
  final String nickName;
  final String userName;
  final String sex;
  final String collegeName;
  final String majorName;
  final String className;
  final String grade;
  final String identity;

  factory AdminReportStudent.fromJson(Map<String, dynamic> json) {
    return AdminReportStudent(
      avatar: jsonText(json['avatar']),
      nickName: jsonText(json['nickName']),
      userName: jsonText(json['userName']),
      sex: jsonText(json['sex']),
      collegeName: jsonText(json['collegeName']),
      majorName: jsonText(json['majorName']),
      className: jsonText(json['className']),
      grade: jsonText(json['grade']),
      identity: jsonText(json['identity']),
    );
  }
}

class AdminReportYearStat {
  const AdminReportYearStat({
    this.yearName = '',
    this.classHourTotal = 0,
    this.creditHourTotal = 0,
  });

  final String yearName;
  final double classHourTotal;
  final double creditHourTotal;

  factory AdminReportYearStat.fromJson(Map<String, dynamic> json) {
    return AdminReportYearStat(
      yearName: jsonText(json['yearName']),
      classHourTotal: jsonDoubleOrNull(json['classHourTotal']) ?? 0,
      creditHourTotal: jsonDoubleOrNull(json['creditHourTotal']) ?? 0,
    );
  }
}

class AdminReportRecord {
  const AdminReportRecord({
    this.yearName = '',
    this.semesterType = 0,
    this.classifyName = '',
    this.affirmDetail = '',
    this.operatorType = '',
    this.classHour = 0,
    this.getTime = '',
  });

  final String yearName;
  final int semesterType;
  final String classifyName;
  final String affirmDetail;
  final String operatorType;
  final double classHour;
  final String getTime;

  bool get isPlus => operatorType == '1';

  String get termLabel =>
      '${yearName.isEmpty ? '—' : yearName}年度${semesterType == 0 ? '上学期' : '下学期'}';

  factory AdminReportRecord.fromJson(Map<String, dynamic> json) {
    return AdminReportRecord(
      yearName: jsonText(json['yearName']),
      semesterType: jsonInt(json['semesterType']),
      classifyName: jsonText(json['classifyName']),
      affirmDetail: jsonText(json['affirmDetail']),
      operatorType: jsonText(json['operatorType']),
      classHour: jsonDoubleOrNull(json['classHour']) ?? 0,
      getTime: jsonText(json['getTime']),
    );
  }
}

class AdminReportVolunteer {
  const AdminReportVolunteer({
    this.activityName = '',
    this.serviceTime = 0,
    this.createTime = '',
  });

  final String activityName;
  final double serviceTime;
  final String createTime;

  factory AdminReportVolunteer.fromJson(Map<String, dynamic> json) {
    return AdminReportVolunteer(
      activityName: jsonText(json['activityName']),
      serviceTime: jsonDoubleOrNull(json['serviceTime']) ?? 0,
      createTime: jsonText(json['createTime']),
    );
  }
}

class AdminReportPrize {
  const AdminReportPrize({
    this.projectName = '',
    this.prizeName = '',
    this.getHours = 0,
    this.distributionTime = '',
    this.activityName = '',
    this.remark = '',
  });

  final String projectName;
  final String prizeName;
  final double getHours;
  final String distributionTime;
  final String activityName;
  final String remark;

  factory AdminReportPrize.fromJson(Map<String, dynamic> json) {
    return AdminReportPrize(
      projectName: jsonText(json['projectName']),
      prizeName: jsonText(json['prizeName']),
      getHours: jsonDoubleOrNull(json['getHours']) ?? 0,
      distributionTime: jsonText(json['distributionTime']),
      activityName: jsonText(json['activityName']),
      remark: jsonText(json['remark']),
    );
  }
}
