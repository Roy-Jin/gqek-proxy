import '../../../core/utils/json_read.dart';
import '../domain/activity_models.dart';
import 'activity_form_store.dart';

/// Everything the edit form needs from a raw activity detail payload.
class ActivityEditForm {
  const ActivityEditForm({
    required this.snapshot,
    this.processId = '',
    this.cover,
    this.attachments = const <OSSFileInfo>[],
  });

  final ActivityFormSnapshot snapshot;
  final String processId;
  final OSSFileInfo? cover;
  final List<OSSFileInfo> attachments;

  bool get hasContent => snapshot.hasContent;
}

/// Maps the backend detail JSON back onto the create form's field set.
///
/// Only ids present in the payload are filled; a field whose id is missing is
/// left empty, so the user reselects it instead of updating with a blank id.
ActivityEditForm activityEditFormFromDetail(
  Map<String, dynamic> raw, {
  required ActivityTab tab,
  String coverUrl = '',
}) {
  final Map<String, dynamic>? limit = jsonMap(raw['activitiyLimitInfoVo']);
  final List<Map<String, dynamic>> teachers = _teacherRows(raw);
  final List<Map<String, dynamic>> hours = jsonMapList(
    raw['activitiyClassHourList'],
  );
  final String maintainerId = jsonText(raw['maintainerId']);
  final String maintainerName = jsonText(raw['maintainerName']);
  final String avatar = jsonText(raw['activityAvatar']);

  String hourOf(int identity) {
    for (final Map<String, dynamic> row in hours) {
      if (jsonInt(row['studentIdentity']) == identity) {
        return jsonText(row['attendTime']);
      }
    }
    return '';
  }

  final ActivityFormSnapshot snapshot = ActivityFormSnapshot(
    name: jsonText(raw['activityName']),
    people: _firstText(<Object?>[limit?['limitPeople'], raw['limitPeople']]),
    location: jsonText(raw['activityLocation']),
    phone: jsonText(raw['studentPhone']),
    intro: _firstText(<Object?>[
      raw['activityMsg'],
      raw['content'],
      raw['purpose'],
    ]),
    fund: jsonText(raw['fund']),
    studentHours: _firstText(<Object?>[hourOf(0), raw['studentHours']]),
    assistHours: _firstText(<Object?>[hourOf(1), raw['assistHours']]),
    adminHours: _firstText(<Object?>[hourOf(2), raw['adminHours']]),
    serviceTime: jsonText(raw['serviceTime']),
    degree: _intOr(raw['activityDegree'], 0),
    signUpType: _intOr(limit?['signUpType'] ?? raw['signUpType'], 1),
    checkinFlag: _intOr(raw['checkinFlag'], 1),
    taskFlag: _intOr(raw['taskFlag'], 0),
    teamId: maintainerId,
    teamName: maintainerName,
    deptId: maintainerId,
    deptName: maintainerName,
    classifyId: jsonText(raw['activityClassifyId']),
    classifyName: jsonText(raw['activityClassifyName']),
    adminId: jsonText(raw['studentId']),
    adminNickName: jsonText(raw['studentName']),
    adminUserName: jsonText(raw['userName']),
    teachers: <ActivityFormTeacher>[
      for (final Map<String, dynamic> row in teachers)
        ActivityFormTeacher(
          userId: _firstText(<Object?>[row['userId'], row['teacherId']]),
          nickName: jsonText(row['nickName']),
          userName: _firstText(<Object?>[row['teacherName'], row['userName']]),
          instruct: jsonText(row['instructTime']),
          label: _firstText(<Object?>[row['instructLabel'], '1']),
        ),
    ],
    registerStart: _time(raw['registerStartTime']),
    registerEnd: _time(raw['registerEndTime']),
    activityStart: _time(raw['activityStartTime']),
    activityEnd: _time(raw['activityEndTime']),
  );

  return ActivityEditForm(
    snapshot: snapshot,
    processId: jsonText(raw['processId']),
    cover: avatar.isEmpty ? null : OSSFileInfo(ossId: avatar, url: coverUrl),
    attachments: <OSSFileInfo>[
      for (final String id in _attachmentIds(raw['activityAttach']))
        OSSFileInfo(ossId: id, name: '附件'),
    ],
  );
}

List<Map<String, dynamic>> _teacherRows(Map<String, dynamic> raw) {
  final List<Map<String, dynamic>> bo = jsonMapList(
    raw['activitiyTeacherBoList'],
  );
  if (bo.isNotEmpty) return bo;
  return jsonMapList(raw['activitiyTeacherVoList'])
      .where(
        (Map<String, dynamic> row) =>
            jsonText(row['userId']).isNotEmpty ||
            jsonText(row['teacherId']).isNotEmpty,
      )
      .toList(growable: false);
}

List<String> _attachmentIds(Object? value) {
  final List<String> ids = <String>[];
  if (value is List) {
    for (final Object? item in value) {
      final String id = jsonText(item).trim();
      if (id.isNotEmpty) ids.add(id);
    }
    return ids;
  }
  for (final String part in jsonText(value).split(',')) {
    final String id = part.trim();
    if (id.isNotEmpty) ids.add(id);
  }
  return ids;
}

String _firstText(List<Object?> values) {
  for (final Object? value in values) {
    final String text = jsonText(value).trim();
    if (text.isNotEmpty) return text;
  }
  return '';
}

int _intOr(Object? value, int fallback) {
  final String text = jsonText(value).trim();
  if (text.isEmpty) return fallback;
  return int.tryParse(text) ?? fallback;
}

DateTime? _time(Object? value) {
  final String text = jsonText(value).trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}
