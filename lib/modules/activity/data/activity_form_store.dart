import '../../../core/storage/app_storage.dart';
import '../../../core/utils/json_read.dart';
import '../domain/create_activity_models.dart';

const int activityTemplateNameMaxLength = 20;

/// One teacher row of the create form, serialized for drafts and templates.
class ActivityFormTeacher {
  const ActivityFormTeacher({
    this.userId = '',
    this.nickName = '',
    this.userName = '',
    this.instruct = '',
    this.label = '1',
  });

  final String userId;
  final String nickName;
  final String userName;
  final String instruct;
  final String label;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'userId': userId,
      'nickName': nickName,
      'userName': userName,
      'instruct': instruct,
      'label': label,
    };
  }

  factory ActivityFormTeacher.fromJson(Map<String, dynamic> json) {
    return ActivityFormTeacher(
      userId: jsonText(json['userId']),
      nickName: jsonText(json['nickName']),
      userName: jsonText(json['userName']),
      instruct: jsonText(json['instruct']),
      label: jsonText(json['label']).isEmpty ? '1' : jsonText(json['label']),
    );
  }
}

/// One uploaded OSS record kept with a draft or template.
class ActivityFormFile {
  const ActivityFormFile({this.ossId = '', this.url = '', this.name = ''});

  final String ossId;
  final String url;
  final String name;

  Map<String, Object?> toJson() {
    return <String, Object?>{'ossId': ossId, 'url': url, 'name': name};
  }

  factory ActivityFormFile.fromJson(Map<String, dynamic> json) {
    return ActivityFormFile(
      ossId: jsonText(json['ossId']),
      url: jsonText(json['url']),
      name: jsonText(json['name']),
    );
  }
}

/// A full form value that can be stored as a draft or a reusable template.
///
/// Uploaded files are kept as OSS records; loading checks that they still
/// exist before applying them.
class ActivityFormSnapshot {
  const ActivityFormSnapshot({
    this.name = '',
    this.people = '',
    this.location = '',
    this.phone = '',
    this.intro = '',
    this.fund = '',
    this.studentHours = '',
    this.assistHours = '',
    this.adminHours = '',
    this.serviceTime = '',
    this.degree = 0,
    this.signUpType = 1,
    this.checkinFlag = 1,
    this.taskFlag = 0,
    this.teamId = '',
    this.teamName = '',
    this.deptId = '',
    this.deptName = '',
    this.classifyId = '',
    this.classifyName = '',
    this.adminId = '',
    this.adminNickName = '',
    this.adminUserName = '',
    this.teachers = const <ActivityFormTeacher>[],
    this.cover,
    this.attachments = const <ActivityFormFile>[],
    this.registerStart,
    this.registerEnd,
    this.activityStart,
    this.activityEnd,
  });

  final String name;
  final String people;
  final String location;
  final String phone;
  final String intro;
  final String fund;
  final String studentHours;
  final String assistHours;
  final String adminHours;
  final String serviceTime;
  final int degree;
  final int signUpType;
  final int checkinFlag;
  final int taskFlag;
  final String teamId;
  final String teamName;
  final String deptId;
  final String deptName;
  final String classifyId;
  final String classifyName;
  final String adminId;
  final String adminNickName;
  final String adminUserName;
  final List<ActivityFormTeacher> teachers;
  final ActivityFormFile? cover;
  final List<ActivityFormFile> attachments;
  final DateTime? registerStart;
  final DateTime? registerEnd;
  final DateTime? activityStart;
  final DateTime? activityEnd;

  bool get hasContent {
    return name.isNotEmpty ||
        people.isNotEmpty ||
        location.isNotEmpty ||
        phone.isNotEmpty ||
        intro.isNotEmpty ||
        serviceTime.isNotEmpty ||
        teachers.isNotEmpty ||
        registerStart != null ||
        activityStart != null;
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'name': name,
      'people': people,
      'location': location,
      'phone': phone,
      'intro': intro,
      'fund': fund,
      'studentHours': studentHours,
      'assistHours': assistHours,
      'adminHours': adminHours,
      'serviceTime': serviceTime,
      'degree': degree,
      'signUpType': signUpType,
      'checkinFlag': checkinFlag,
      'taskFlag': taskFlag,
      'teamId': teamId,
      'teamName': teamName,
      'deptId': deptId,
      'deptName': deptName,
      'classifyId': classifyId,
      'classifyName': classifyName,
      'adminId': adminId,
      'adminNickName': adminNickName,
      'adminUserName': adminUserName,
      'teachers': <Map<String, Object?>>[
        for (final ActivityFormTeacher teacher in teachers) teacher.toJson(),
      ],
      'cover': cover?.toJson(),
      'attachments': <Map<String, Object?>>[
        for (final ActivityFormFile file in attachments) file.toJson(),
      ],
      'registerStart': registerStart?.toIso8601String(),
      'registerEnd': registerEnd?.toIso8601String(),
      'activityStart': activityStart?.toIso8601String(),
      'activityEnd': activityEnd?.toIso8601String(),
    };
  }

  factory ActivityFormSnapshot.fromJson(Map<String, dynamic> json) {
    DateTime? readTime(String key) {
      final String value = jsonText(json[key]);
      return value.isEmpty ? null : DateTime.tryParse(value);
    }

    return ActivityFormSnapshot(
      name: jsonText(json['name']),
      people: jsonText(json['people']),
      location: jsonText(json['location']),
      phone: jsonText(json['phone']),
      intro: jsonText(json['intro']),
      fund: jsonText(json['fund']),
      studentHours: jsonText(json['studentHours']),
      assistHours: jsonText(json['assistHours']),
      adminHours: jsonText(json['adminHours']),
      serviceTime: jsonText(json['serviceTime']),
      degree: jsonInt(json['degree']),
      signUpType: jsonInt(json['signUpType']),
      checkinFlag: jsonInt(json['checkinFlag']),
      taskFlag: jsonInt(json['taskFlag']),
      teamId: jsonText(json['teamId']),
      teamName: jsonText(json['teamName']),
      deptId: jsonText(json['deptId']),
      deptName: jsonText(json['deptName']),
      classifyId: jsonText(json['classifyId']),
      classifyName: jsonText(json['classifyName']),
      adminId: jsonText(json['adminId']),
      adminNickName: jsonText(json['adminNickName']),
      adminUserName: jsonText(json['adminUserName']),
      teachers: jsonMapList(
        json['teachers'],
      ).map(ActivityFormTeacher.fromJson).toList(growable: false),
      cover: jsonMap(json['cover']) == null
          ? null
          : ActivityFormFile.fromJson(jsonMap(json['cover'])!),
      attachments: jsonMapList(
        json['attachments'],
      ).map(ActivityFormFile.fromJson).toList(growable: false),
      registerStart: readTime('registerStart'),
      registerEnd: readTime('registerEnd'),
      activityStart: readTime('activityStart'),
      activityEnd: readTime('activityEnd'),
    );
  }
}

class ActivityTemplate {
  const ActivityTemplate({
    required this.name,
    required this.savedAt,
    required this.form,
  });

  final String name;
  final DateTime savedAt;
  final ActivityFormSnapshot form;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'name': name,
      'savedAt': savedAt.toIso8601String(),
      'form': form.toJson(),
    };
  }

  factory ActivityTemplate.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? form = jsonMap(json['form']);
    return ActivityTemplate(
      name: jsonText(json['name']),
      savedAt:
          DateTime.tryParse(jsonText(json['savedAt'])) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      form: form == null
          ? const ActivityFormSnapshot()
          : ActivityFormSnapshot.fromJson(form),
    );
  }
}

/// Stores one draft and a named template list per activity kind, so a
/// volunteer form and a cultural form never see each other's data.
class ActivityFormStore {
  ActivityFormStore(this._storage);

  final AppStorage _storage;

  static String _draftKey(ActivityCreateKind kind) =>
      'gqek:activity:draft:${kind.name}';

  static String _templatesKey(ActivityCreateKind kind) =>
      'gqek:activity:templates:${kind.name}';

  ActivityFormSnapshot? readDraft(ActivityCreateKind kind) {
    final Map<String, dynamic>? json = _storage.readJson(_draftKey(kind));
    return json == null ? null : ActivityFormSnapshot.fromJson(json);
  }

  Future<void> saveDraft(ActivityCreateKind kind, ActivityFormSnapshot form) =>
      _storage.writeJson(_draftKey(kind), form.toJson());

  Future<void> clearDraft(ActivityCreateKind kind) =>
      _storage.remove(_draftKey(kind));

  List<ActivityTemplate> readTemplates(ActivityCreateKind kind) {
    final List<dynamic>? raw = _storage.readJsonList(_templatesKey(kind));
    if (raw == null) return const <ActivityTemplate>[];
    return raw
        .whereType<Map>()
        .map(
          (Map item) => ActivityTemplate.fromJson(item.cast<String, dynamic>()),
        )
        .toList(growable: false);
  }

  bool hasTemplate(ActivityCreateKind kind, String name) =>
      readTemplates(kind).any((ActivityTemplate item) => item.name == name);

  Future<void> saveTemplate(
    ActivityCreateKind kind,
    ActivityTemplate template,
  ) async {
    final List<ActivityTemplate> list = readTemplates(kind).toList();
    final int index = list.indexWhere(
      (ActivityTemplate item) => item.name == template.name,
    );
    if (index >= 0) {
      list[index] = template;
    } else {
      list.insert(0, template);
    }
    await _writeTemplates(kind, list);
  }

  Future<void> renameTemplate(
    ActivityCreateKind kind,
    String from,
    String to,
  ) async {
    final List<ActivityTemplate> list = readTemplates(kind).toList();
    final int index = list.indexWhere(
      (ActivityTemplate item) => item.name == from,
    );
    if (index < 0) return;
    list[index] = ActivityTemplate(
      name: to,
      savedAt: list[index].savedAt,
      form: list[index].form,
    );
    await _writeTemplates(kind, list);
  }

  Future<void> deleteTemplate(ActivityCreateKind kind, String name) async {
    final List<ActivityTemplate> list = readTemplates(kind)
        .where((ActivityTemplate item) => item.name != name)
        .toList(growable: false);
    await _writeTemplates(kind, list);
  }

  Future<void> _writeTemplates(
    ActivityCreateKind kind,
    List<ActivityTemplate> templates,
  ) {
    return _storage.writeJson(_templatesKey(kind), <Map<String, Object?>>[
      for (final ActivityTemplate item in templates) item.toJson(),
    ]);
  }
}
