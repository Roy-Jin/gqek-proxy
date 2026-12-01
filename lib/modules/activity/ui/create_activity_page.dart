import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_result.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/widgets/app_dialogs.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/json_read.dart';
import '../../auth/domain/user_brief.dart';
import '../../auth/state/session_controller.dart';
import '../data/activity_api.dart';
import '../domain/activity_models.dart';
import '../domain/create_activity_models.dart';
import 'widgets/create_activity_pickers.dart';

const int _maxFileBytes = 10 * 1024 * 1024;
const int _maxAttachments = 5;
const int _maxTeachers = 5;

class CreateActivityFormPage extends ConsumerStatefulWidget {
  const CreateActivityFormPage({super.key, required this.kind});

  final ActivityCreateKind kind;

  @override
  ConsumerState<CreateActivityFormPage> createState() =>
      _CreateActivityFormPageState();
}

class _CreateActivityFormPageState
    extends ConsumerState<CreateActivityFormPage> {
  late final ActivityApi _api;
  UserBrief? _user;
  late final String _schoolId;
  String _processId = '';
  bool _loadingProcess = false;
  String _processError = '';
  final TextEditingController _name = TextEditingController();
  final TextEditingController _people = TextEditingController();
  final TextEditingController _location = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _intro = TextEditingController();
  final TextEditingController _fund = TextEditingController(text: '10');
  final TextEditingController _studentHours = TextEditingController(text: '1');
  final TextEditingController _assistHours = TextEditingController(text: '1');
  final TextEditingController _adminHours = TextEditingController(text: '1');
  final List<_TeacherDraft> _teachers = <_TeacherDraft>[];

  List<ActivityTeamOption> _teams = const <ActivityTeamOption>[];
  ActivityTeamOption? _team;
  bool _loadingTeams = false;
  String _teamError = '';

  List<ActivityDeptOption> _depts = const <ActivityDeptOption>[];
  ActivityDeptOption? _dept;
  bool _loadingDepts = false;
  String _deptError = '';

  List<ActivityClassifyOption> _classifies = const <ActivityClassifyOption>[];
  ActivityClassifyOption? _classify;
  bool _loadingClassifies = false;
  String _classifyError = '';

  ActivityUserCandidate? _admin;

  /// Host ids of activities the signed-in user created, used to preselect the
  /// department that actually belongs to them.
  Set<String> _ownOrgIds = <String>{};

  DateTimeRangeValue? _registerRange;
  DateTimeRangeValue? _activityRange;
  OSSFileInfo? _cover;
  final List<OSSFileInfo> _attachments = <OSSFileInfo>[];

  int _degree = 0;
  int _signUpType = 1;
  final int _signUpAudit = 1;
  int _checkinFlag = 1;
  final int _checkinType = 0;
  int _taskFlag = 0;

  bool _uploadingCover = false;
  bool _uploadingAttachments = false;
  int _attachDone = 0;
  int _attachTotal = 0;
  bool _submitting = false;
  bool _submitted = false;
  String _error = '';

  ActivityCreateKind get _kind => widget.kind;
  bool get _cultural => _kind.isCultural;

  @override
  void initState() {
    super.initState();
    _api = ref.read(activityApiProvider);
    _user = ref.read(sessionProvider).user;
    final String? schoolId = _user?.schoolId;
    _schoolId = schoolId != null && schoolId.isNotEmpty
        ? schoolId
        : AppConfig.defaultSchoolId;
    _loadProcess();
    if (_cultural) {
      _bootstrapCultural();
    } else {
      _loadTeams();
      _loadClassifies();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _people.dispose();
    _location.dispose();
    _phone.dispose();
    _intro.dispose();
    _fund.dispose();
    _studentHours.dispose();
    _assistHours.dispose();
    _adminHours.dispose();
    for (final _TeacherDraft teacher in _teachers) {
      teacher.dispose();
    }
    if (!_submitted) {
      final OSSFileInfo? cover = _cover;
      if (cover != null) unawaited(_api.deleteAttachment(cover.ossId));
      for (final OSSFileInfo file in _attachments) {
        unawaited(_api.deleteAttachment(file.ossId));
      }
    }
    super.dispose();
  }

  /// The account page reads the signed-in profile through `getInfo`; the create
  /// form reuses it so the admin and organizer default to the current account.
  Future<void> _bootstrapCultural() async {
    await _refreshCurrentUser();
    if (!mounted) return;
    final UserBrief? user = _user;
    if (user != null && _admin == null && user.userId.isNotEmpty) {
      setState(() {
        _admin = ActivityUserCandidate(
          userId: user.userId,
          nickName: user.nickName,
          userName: user.userName,
        );
      });
    }
    await _loadOwnOrgIds();
    await _loadDepts();
  }

  /// Resolves the organisers the user owns: maintainer ids from activities they
  /// created. `getInfo` returns these org ids as null for many accounts, so this
  /// is what lets the host default to "my own" department instead of the first.
  Future<void> _loadOwnOrgIds() async {
    final String userId = _user?.userId ?? '';
    if (userId.isEmpty) return;
    try {
      final ApiResult result = await _api.listActivities(
        tab: ActivityTab.sports,
        pageNum: 1,
        userId: userId,
      );
      result.ensureSuccess();
      final Set<String> ids = <String>{};
      for (final Map<String, dynamic> raw in result.rows) {
        if ('${raw['createBy'] ?? ''}' != userId) continue;
        final String maintainerId = '${raw['maintainerId'] ?? ''}';
        if (maintainerId.isNotEmpty) ids.add(maintainerId);
      }
      if (mounted) setState(() => _ownOrgIds = ids);
    } catch (_) {
      // Best effort: id/name matching still runs below.
    }
  }

  Future<void> _refreshCurrentUser() async {
    try {
      await ref.read(sessionProvider.notifier).refreshCurrentUser();
    } catch (_) {
      // Keep the cached profile when the refresh fails.
    }
    if (!mounted) return;
    final UserBrief? user = ref.read(sessionProvider).user;
    if (user != null) setState(() => _user = user);
  }

  Future<void> _loadProcess() async {
    setState(() {
      _loadingProcess = true;
      _processError = '';
    });
    try {
      final ApiResult result = await _api.listActivityProcesses(
        _schoolId,
        proType: _kind.processProType,
        status: _kind.processStatus,
        opeType: _kind.processOpeType,
      );
      result.ensureSuccess();
      final List<ActivityProcessOption> list = jsonMapList(result.payload)
          .map(ActivityProcessOption.fromJson)
          .where((ActivityProcessOption item) => item.processId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _processId = list.isEmpty ? '' : list.first.processId;
        _processError = list.isEmpty ? '暂无可用的活动流程' : '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _processError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingProcess = false);
    }
  }

  Future<void> _loadTeams() async {
    setState(() {
      _loadingTeams = true;
      _teamError = '';
    });
    try {
      final ApiResult result = await _api.listTeams();
      result.ensureSuccess();
      final List<ActivityTeamOption> teams = result.rows
          .map(ActivityTeamOption.fromJson)
          .where((ActivityTeamOption item) => item.teamId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _teams = teams;
        _team ??= teams.isEmpty ? null : teams.first;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _teamError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingTeams = false);
    }
  }

  Future<void> _loadClassifies() async {
    setState(() {
      _loadingClassifies = true;
      _classifyError = '';
    });
    try {
      final ApiResult result = await _api.listClassifies(_schoolId);
      result.ensureSuccess();
      final List<ActivityClassifyOption> list = jsonMapList(result.payload)
          .map(ActivityClassifyOption.fromJson)
          .where((ActivityClassifyOption item) => item.classifyId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _classifies = list;
        if (_classify == null && list.length == 1) _classify = list.first;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _classifyError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingClassifies = false);
    }
  }

  Future<void> _loadDepts() async {
    setState(() {
      _loadingDepts = true;
      _deptError = '';
    });
    try {
      final ApiResult result = await _api.listDepartments(
        _schoolId,
        depId: _user?.deptId,
      );
      result.ensureSuccess();
      final List<ActivityDeptOption> list = jsonMapList(result.payload)
          .map(ActivityDeptOption.fromJson)
          .where((ActivityDeptOption item) => item.deptId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _depts = list;
        _dept ??= _findOwnDept(list);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _deptError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingDepts = false);
    }
  }

  ActivityDeptOption? _findOwnDept(List<ActivityDeptOption> depts) {
    if (depts.isEmpty) return null;
    final UserBrief? user = _user;
    final List<String> ids = <String>[
      if (user != null && user.orgId.isNotEmpty) user.orgId,
      if (user != null && user.deptId.isNotEmpty) user.deptId,
      ..._ownOrgIds,
    ];
    // 1) Departments the signed-in user leads (memberFlag == 1).
    final List<ActivityDeptOption> owned =
        depts.where((ActivityDeptOption dept) => dept.isOwned).toList();
    if (owned.isNotEmpty) {
      for (final String id in ids) {
        for (final ActivityDeptOption dept in owned) {
          if (dept.deptId == id) return dept;
        }
      }
      return owned.first;
    }
    // 2) Exact id match against the account's own org/dept and created-activity
    //    hosts. These ids are how the backend links a department to the user.
    for (final String id in ids) {
      for (final ActivityDeptOption dept in depts) {
        if (dept.deptId == id) return dept;
      }
    }
    // 3) Fall back to the account's organisation name.
    final String orgName = user?.orgName ?? '';
    if (orgName.isNotEmpty) {
      for (final ActivityDeptOption dept in depts) {
        if (dept.deptName == orgName) return dept;
      }
      for (final ActivityDeptOption dept in depts) {
        if (dept.deptName.contains(orgName) ||
            orgName.contains(dept.deptName)) {
          return dept;
        }
      }
    }
    return depts.first;
  }

  Future<void> _chooseDept() async {
    if (_loadingDepts) return;
    if (_depts.isEmpty) {
      await _loadDepts();
      if (!mounted) return;
    }
    final ActivityDeptOption? selected = await showDeptPicker(context, _depts);
    if (selected == null || !mounted) return;
    setState(() {
      _dept = selected;
      _error = '';
    });
  }

  Future<void> _chooseAdmin() async {
    final ActivityUserCandidate? selected = await showUserPicker(
      context,
      api: _api,
      schoolId: _schoolId,
      title: '选择活动管理员',
      teacherOnly: false,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _admin = selected;
      _error = '';
    });
  }

  Future<void> _chooseTeam() async {
    if (_loadingTeams) return;
    if (_teams.isEmpty) {
      await _loadTeams();
      if (!mounted) return;
    }
    final ActivityTeamOption? selected = await showTeamPicker(context, _teams);
    if (selected == null || !mounted) return;
    setState(() {
      _team = selected;
      _error = '';
    });
  }

  Future<void> _chooseClassify() async {
    if (_loadingClassifies) return;
    if (_classifies.isEmpty) {
      await _loadClassifies();
      if (!mounted) return;
    }
    final ActivityClassifyOption? selected = await showClassifyPicker(
      context,
      _classifies,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _classify = selected;
      _error = '';
    });
  }

  Future<void> _pickRegisterRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRangeValue initial =
        _registerRange ??
        DateTimeRangeValue(
          now.add(const Duration(hours: 1)),
          now.add(const Duration(hours: 3)),
        );
    final DateTimeRangeValue? picked = await showDateTimeRangeDialog(
      context,
      title: '报名时间',
      initialStart: initial.start,
      initialEnd: initial.end,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _registerRange = picked;
      _error = '';
    });
  }

  Future<void> _pickActivityRange() async {
    final DateTime base = _registerRange?.end ?? DateTime.now();
    final DateTimeRangeValue initial =
        _activityRange ??
        DateTimeRangeValue(
          base.add(const Duration(hours: 1)),
          base.add(const Duration(hours: 3)),
        );
    final DateTimeRangeValue? picked = await showDateTimeRangeDialog(
      context,
      title: '活动时间',
      initialStart: initial.start,
      initialEnd: initial.end,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _activityRange = picked;
      _error = '';
    });
  }

  Future<int?> _fileSize(PlatformFile file) async {
    try {
      return file.lengthSync() ?? await file.length();
    } catch (_) {
      return null;
    }
  }

  Future<OSSFileInfo> _uploadFile(PlatformFile file) async {
    final String? path = file.path;
    final bool useBytes = path == null || path.startsWith('content://');
    final ApiResult result = useBytes
        ? await _api.uploadAttachment(
            fileName: file.name,
            bytes: await file.readAsBytes(),
          )
        : await _api.uploadAttachment(fileName: file.name, filePath: path);
    result.ensureSuccess();
    final Map<String, dynamic>? data = jsonMap(result.payload);
    if (data == null) throw Exception('上传返回数据为空');
    final OSSFileInfo parsed = OSSFileInfo.fromJson(data);
    if (parsed.ossId.isEmpty) throw Exception('上传返回附件 ID 为空');
    return OSSFileInfo(
      ossId: parsed.ossId,
      url: parsed.url,
      name: parsed.name.isNotEmpty ? parsed.name : file.name,
    );
  }

  Future<void> _pickCover() async {
    if (_uploadingCover || _submitting) return;
    final PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        type: FileType.image,
        dialogTitle: '选择活动海报',
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
      return;
    }
    if (file == null || !mounted) return;
    final int? size = await _fileSize(file);
    if (!mounted) return;
    if (size != null && size > _maxFileBytes) {
      setState(() => _error = '活动海报不能超过 10MB');
      return;
    }

    setState(() {
      _uploadingCover = true;
      _error = '';
    });
    OSSFileInfo? uploaded;
    try {
      uploaded = await _uploadFile(file);
      if (!mounted) {
        unawaited(_api.deleteAttachment(uploaded.ossId));
        return;
      }
      final OSSFileInfo? old = _cover;
      setState(() => _cover = uploaded);
      if (old != null) unawaited(_api.deleteAttachment(old.ossId));
    } catch (error) {
      if (mounted) {
        setState(() => _error = '活动海报上传失败：${errorMessage(error)}');
      }
    } finally {
      if (mounted) setState(() => _uploadingCover = false);
    }
  }

  void _removeCover() {
    if (_uploadingCover || _submitting) return;
    final OSSFileInfo? old = _cover;
    if (old == null) return;
    setState(() => _cover = null);
    unawaited(_api.deleteAttachment(old.ossId));
  }

  Future<void> _pickAttachments() async {
    if (_uploadingAttachments || _submitting) return;
    final int remaining = _maxAttachments - _attachments.length;
    if (remaining <= 0) {
      setState(() => _error = '最多上传 $_maxAttachments 个附件');
      return;
    }
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.any,
        dialogTitle: '选择活动附件',
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
      return;
    }
    if (files.isEmpty || !mounted) return;

    final List<PlatformFile> accepted = <PlatformFile>[];
    int skipped = 0;
    for (final PlatformFile file in files) {
      if (accepted.length >= remaining) break;
      final int? size = await _fileSize(file);
      if (size != null && size > _maxFileBytes) {
        skipped++;
        continue;
      }
      accepted.add(file);
    }
    if (!mounted) return;
    if (accepted.isEmpty) {
      setState(() => _error = '附件单个文件不能超过 10MB');
      return;
    }

    setState(() {
      _uploadingAttachments = true;
      _attachDone = 0;
      _attachTotal = accepted.length;
      _error = skipped > 0 ? '已跳过 $skipped 个超过 10MB 的文件' : '';
    });

    for (final PlatformFile file in accepted) {
      OSSFileInfo? info;
      try {
        info = await _uploadFile(file);
      } catch (error) {
        if (mounted) {
          setState(() => _error = '附件上传失败：${errorMessage(error)}');
        }
      }
      if (!mounted) {
        if (info != null) unawaited(_api.deleteAttachment(info.ossId));
        return;
      }
      setState(() {
        if (info != null) _attachments.add(info);
        _attachDone++;
      });
    }

    if (mounted) setState(() => _uploadingAttachments = false);
  }

  void _removeAttachment(OSSFileInfo file) {
    if (_uploadingAttachments || _submitting) return;
    setState(() => _attachments.remove(file));
    unawaited(_api.deleteAttachment(file.ossId));
  }

  Future<void> _addTeacher() async {
    if (_teachers.length >= _maxTeachers) {
      setState(() => _error = '最多添加 $_maxTeachers 位指导老师');
      return;
    }
    final ActivityUserCandidate? candidate = await showUserPicker(
      context,
      api: _api,
      schoolId: _schoolId,
      title: '选择指导老师',
      teacherOnly: true,
    );
    if (candidate == null || !mounted) return;
    if (_teachers.any(
      (_TeacherDraft item) => item.candidate.userId == candidate.userId,
    )) {
      setState(() => _error = '该指导老师已添加');
      return;
    }
    setState(() {
      _teachers.add(_TeacherDraft(candidate));
      _error = '';
    });
  }

  void _removeTeacher(_TeacherDraft teacher) {
    setState(() {
      _teachers.remove(teacher);
      teacher.dispose();
    });
  }

  void _fail(String message) => setState(() => _error = message);

  Future<void> _submit() async {
    if (_submitting || _uploadingCover || _uploadingAttachments) return;
    if (_loadingProcess) return _fail('活动流程加载中，请稍候');
    if (_processId.isEmpty) {
      return _fail(
        _processError.isNotEmpty ? _processError : '活动流程加载失败，请返回重试',
      );
    }

    final String name = _name.text.trim();
    if (name.isEmpty) return _fail('活动名称不能为空');
    if (name.length > 50) return _fail('活动名称应在50个字符之内');

    final int? people = int.tryParse(_people.text.trim());
    if (people == null || people <= 0) return _fail('召集人数不能为空');

    final String maintainerId;
    if (_cultural) {
      final ActivityDeptOption? dept = _dept;
      if (dept == null || dept.deptId.isEmpty) return _fail('主办单位不能为空');
      maintainerId = dept.deptId;
      final ActivityUserCandidate? admin = _admin;
      if (admin == null || admin.userId.isEmpty) {
        return _fail('活动管理员不能为空');
      }
      if (_teachers.isEmpty) return _fail('请至少添加一位指导老师');
    } else {
      final ActivityTeamOption? team = _team;
      if (team == null || team.teamId.isEmpty) return _fail('主办单位不能为空');
      maintainerId = team.teamId;
      final ActivityClassifyOption? classify = _classify;
      if (classify == null || classify.classifyId.isEmpty) {
        return _fail('活动分类不能为空');
      }
    }

    final DateTimeRangeValue? register = _registerRange;
    if (register == null) return _fail('报名时间不能为空');
    final DateTimeRangeValue? activity = _activityRange;
    if (activity == null) return _fail('活动时间不能为空');
    final String location = _location.text.trim();
    if (location.isEmpty) return _fail('活动地点不能为空');
    final String phone = _phone.text.trim();
    if (phone.isEmpty) return _fail('联系方式不能为空');
    final String intro = _intro.text.trim();
    if (intro.isEmpty) return _fail('活动简介不能为空');
    final OSSFileInfo? cover = _cover;
    if (cover == null) return _fail('请上传活动海报');

    final DateTime now = DateTime.now();
    if (!register.start.isAfter(now)) {
      return _fail('报名开始时间应当大于现在时间！');
    }
    if (!activity.start.isAfter(register.end)) {
      return _fail('活动开始时间应该大于活动报名结束时间！');
    }

    final String fundText = _fund.text.trim();
    final String studentHoursText = _cultural
        ? _studentHours.text.trim()
        : '';
    final String assistHoursText = _cultural ? _assistHours.text.trim() : '';
    final String adminHoursText = _cultural ? _adminHours.text.trim() : '';
    if (_cultural) {
      final double? fund = double.tryParse(fundText);
      if (fund == null || fund < 10 || fund > 99999999) {
        return _fail('活动经费应在 10~99999999 之间');
      }
      final int? studentHours = int.tryParse(studentHoursText);
      final int? assistHours = int.tryParse(assistHoursText);
      final int? adminHours = int.tryParse(adminHoursText);
      if (studentHours == null || studentHours <= 0) {
        return _fail('普通成员学时不能为空');
      }
      if (assistHours == null || assistHours <= 0) {
        return _fail('协管成员学时不能为空');
      }
      if (adminHours == null || adminHours <= 0) {
        return _fail('管理员学时不能为空');
      }
      for (final _TeacherDraft teacher in _teachers) {
        if (teacher.instruct.text.trim().isEmpty) {
          return _fail('请填写指导课时');
        }
        if (teacher.label.text.trim().isEmpty) {
          return _fail('请填写指导标签');
        }
      }
    }

    final String peopleText = people.toString();
    final String classifyId = _cultural
        ? culturalActivityClassifyId
        : _classify!.classifyId;
    final String? undertakeId = _cultural ? maintainerId : null;
    final String? adminId = _cultural ? _admin!.userId : null;

    final Map<String, Object?> payload = <String, Object?>{
      'activityType': _kind.activityType,
      'activityDegree': _cultural ? _degree.toString() : '',
      'activitiyTeacherBoList': <Map<String, Object?>>[
        for (final _TeacherDraft teacher in _teachers)
          <String, Object?>{
            'teacherId': teacher.candidate.userId,
            'teacherName': teacher.candidate.displayName,
            'nickName': teacher.candidate.nickName.isNotEmpty
                ? teacher.candidate.nickName
                : teacher.candidate.displayName,
            'userId': teacher.candidate.userId,
            'instructTime': teacher.instruct.text.trim(),
            if (_cultural) 'instructLabel': teacher.label.text.trim(),
          },
      ],
      'activitiyLimitInfoBo': <String, Object?>{
        'signUpType': _cultural ? _signUpType.toString() : '0',
        'signUpAudit': _signUpAudit.toString(),
        'limitSex': '0',
        'limitSchool': '',
        'limitPeople': peopleText,
      },
      'checkinType': _checkinType.toString(),
      'checkinFlag': _checkinFlag.toString(),
      'taskFlag': _cultural ? _taskFlag.toString() : '0',
      'activityStartTime': formatActivityDateTime(activity.start),
      'activityEndTime': formatActivityDateTime(activity.end),
      'registerStartTime': formatActivityDateTime(register.start),
      'registerEndTime': formatActivityDateTime(register.end),
      'studentHours': studentHoursText,
      'assistHours': assistHoursText,
      'adminHours': adminHoursText,
      if (_cultural) 'importEndTime': '',
      'activityName': name,
      'maintainerId': maintainerId,
      if (undertakeId != null) 'undertakeId': undertakeId,
      if (adminId != null) 'studentId': adminId,
      'limitPeople': peopleText,
      'activityClassifyId': classifyId,
      'activityLocation': location,
      'studentPhone': phone,
      'activityMsg': intro,
      if (_cultural) 'fund': fundText,
      'activityAvatar': cover.ossId,
      if (!_cultural || _attachments.isNotEmpty)
        'activityAttach': _attachments
            .map((OSSFileInfo file) => file.ossId)
            .join(','),
      'activitiyClassHourList': <Map<String, Object?>>[
        <String, Object?>{
          'studentIdentity': 0,
          'attendTime': studentHoursText,
        },
        <String, Object?>{
          'studentIdentity': 1,
          'attendTime': assistHoursText,
        },
        <String, Object?>{
          'studentIdentity': 2,
          'attendTime': adminHoursText,
        },
      ],
      'provinceFlag': _cultural && _schoolId != '103' ? 0 : 1,
      'schoolId': _schoolId,
      'processId': _processId,
    };

    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      final ApiResult result = _cultural
          ? await _api.createCulturalActivity(payload)
          : await _api.createVolunteerActivity(payload);
      result.ensureSuccess();
      _submitted = true;
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '创建成功',
        message: _cultural ? '文体活动已创建' : '志愿活动已创建',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _rangeLabel(DateTimeRangeValue? range) {
    if (range == null) return '';
    String short(DateTime value) {
      String two(int number) => number.toString().padLeft(2, '0');
      return '${value.year}-${two(value.month)}-${two(value.day)} '
          '${two(value.hour)}:${two(value.minute)}';
    }

    return '${short(range.start)}  -  ${short(range.end)}';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final bool busy = _submitting || _uploadingCover || _uploadingAttachments;
    return AppSubpageScaffold(
      title: _kind.pageTitle,
      body: AppPageBody(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page + safe.left,
          context.appBarInset + 8,
          AppSpacing.page + safe.right,
          120,
        ),
        children: <Widget>[
          if (_processError.isNotEmpty && !_loadingProcess)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.error_outline_rounded,
                    size: 15,
                    color: colors.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _processError,
                      style: TextStyle(fontSize: 12, color: colors.error),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadProcess,
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          const SectionHeader(title: '基本信息'),
          AppListGroup(
            children: <Widget>[
              _FieldTile(
                title: '活动名称',
                required: true,
                child: TextField(
                  controller: _name,
                  enabled: !_submitting,
                  inputFormatters: <TextInputFormatter>[
                    LengthLimitingTextInputFormatter(50),
                  ],
                  decoration: const InputDecoration(
                    hintText: '请输入活动名称',
                    isDense: true,
                  ),
                ),
              ),
              if (_cultural) ...<Widget>[
                _SelectorRow(
                  title: '主办单位',
                  required: true,
                  value: _dept?.deptName ?? '',
                  hint: _deptError.isNotEmpty ? '加载失败，点击重试' : '请选择主办单位',
                  loading: _loadingDepts,
                  onTap: _chooseDept,
                ),
                AppOptionsRow<int>(
                  title: '级别',
                  options: const <int>[0, 1, 2],
                  value: _degree,
                  textBuilder: (int value) => switch (value) {
                    1 => '院系',
                    2 => '班级',
                    _ => '校级',
                  },
                  onChanged: (int value) {
                    if (_submitting) return;
                    setState(() => _degree = value);
                  },
                ),
                _SelectorRow(
                  title: '活动管理员',
                  required: true,
                  value: _admin?.displayName ?? '',
                  hint: '请选择活动管理员',
                  onTap: _chooseAdmin,
                ),
              ] else ...<Widget>[
                _SelectorRow(
                  title: '主办单位',
                  required: true,
                  value: _team?.teamName ?? '',
                  hint: _teamError.isNotEmpty ? '加载失败，点击重试' : '请选择主办单位',
                  loading: _loadingTeams,
                  onTap: _chooseTeam,
                ),
                _SelectorRow(
                  title: '活动分类',
                  required: true,
                  value: _classify?.classifyName ?? '',
                  hint: _classifyError.isNotEmpty ? '加载失败，点击重试' : '请选择活动分类',
                  loading: _loadingClassifies,
                  onTap: _chooseClassify,
                ),
              ],
              _FieldTile(
                title: _cultural ? '限制人数' : '召集人数',
                required: true,
                child: TextField(
                  controller: _people,
                  enabled: !_submitting,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    hintText: _cultural ? '请输入限制人数' : '请输入召集人数',
                    isDense: true,
                  ),
                ),
              ),
              _SelectorRow(
                title: '报名时间',
                required: true,
                value: _rangeLabel(_registerRange),
                hint: '请选择报名时间',
                onTap: _pickRegisterRange,
              ),
              _SelectorRow(
                title: '活动时间',
                required: true,
                value: _rangeLabel(_activityRange),
                hint: '请选择活动时间',
                onTap: _pickActivityRange,
              ),
              _FieldTile(
                title: '活动地点',
                required: true,
                child: TextField(
                  controller: _location,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    hintText: '请输入活动地点',
                    isDense: true,
                  ),
                ),
              ),
              _FieldTile(
                title: '联系方式',
                required: true,
                child: TextField(
                  controller: _phone,
                  enabled: !_submitting,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: '请输入联系方式',
                    isDense: true,
                  ),
                ),
              ),
              _FieldTile(
                title: '活动简介',
                required: true,
                child: TextField(
                  controller: _intro,
                  enabled: !_submitting,
                  minLines: 4,
                  maxLines: 8,
                  inputFormatters: <TextInputFormatter>[
                    LengthLimitingTextInputFormatter(300),
                  ],
                  decoration: const InputDecoration(
                    hintText: '请输入活动简介',
                    isDense: true,
                  ),
                ),
              ),
              if (_cultural)
                _FieldTile(
                  title: '活动经费(元)',
                  child: TextField(
                    controller: _fund,
                    enabled: !_submitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: const InputDecoration(
                      hintText: '请输入活动经费',
                      isDense: true,
                    ),
                  ),
                ),
            ],
          ),
          const SectionHeader(title: '活动海报', subtitle: '必填，最多 1 张'),
          _CoverField(
            cover: _cover,
            uploading: _uploadingCover,
            onPick: _pickCover,
            onRemove: _removeCover,
          ),
          const SectionHeader(
            title: '附件（上传活动方案等）',
            subtitle: '选填，最多 5 个',
          ),
          _AttachmentField(
            attachments: _attachments,
            uploading: _uploadingAttachments,
            progress: _attachTotal > 0 ? '$_attachDone/$_attachTotal' : '',
            maxCount: _maxAttachments,
            onPick: _pickAttachments,
            onRemove: _removeAttachment,
          ),
          if (_cultural) ...<Widget>[
            const SectionHeader(title: '学时设置'),
            AppListGroup(
              children: <Widget>[
                _HoursTile(
                  title: '普通成员',
                  controller: _studentHours,
                  enabled: !_submitting,
                ),
                _HoursTile(
                  title: '协管成员',
                  controller: _assistHours,
                  enabled: !_submitting,
                ),
                _HoursTile(
                  title: '管理员',
                  controller: _adminHours,
                  enabled: !_submitting,
                ),
              ],
            ),
          ],
          SectionHeader(
            title: '指导老师',
            subtitle: _cultural ? '必填，最多 5 位' : '可选填，最多 5 位',
            trailing: IconButton(
              tooltip: '添加指导老师',
              onPressed: _submitting ? null : _addTeacher,
              icon: Icon(Icons.add_rounded, color: colors.primary, size: 20),
            ),
          ),
          AppListGroup(
            children: <Widget>[
              if (_teachers.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Text(
                    _cultural ? '请至少添加一位指导老师' : '暂未添加指导老师',
                    style: TextStyle(
                      fontSize: 13,
                      color: _cultural ? colors.error : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              for (final _TeacherDraft teacher in _teachers)
                _TeacherRow(
                  draft: teacher,
                  enabled: !_submitting,
                  showLabel: _cultural,
                  onRemove: () => _removeTeacher(teacher),
                ),
            ],
          ),
          if (_cultural) ...<Widget>[
            const SectionHeader(title: '报名信息'),
            AppListGroup(
              children: <Widget>[
                AppOptionsRow<int>(
                  title: '报名方式',
                  options: const <int>[0, 1, 2],
                  value: _signUpType,
                  textBuilder: (int value) => switch (value) {
                    1 => '个人',
                    2 => '团队',
                    _ => '不限',
                  },
                  onChanged: (int value) {
                    if (_submitting) return;
                    setState(() => _signUpType = value);
                  },
                ),
              ],
            ),
          ],
          const SectionHeader(title: '考核方式'),
          AppListGroup(
            children: <Widget>[
              if (_cultural)
                AppOptionsRow<int>(
                  title: '提交作业',
                  options: const <int>[0, 1, 2],
                  value: _taskFlag,
                  textBuilder: (int value) => switch (value) {
                    1 => '是',
                    2 => '不限',
                    _ => '否',
                  },
                  onChanged: (int value) {
                    if (_submitting) return;
                    setState(() => _taskFlag = value);
                  },
                ),
              AppOptionsRow<int>(
                title: '考勤标准',
                options: const <int>[0, 1, 2, 3],
                value: _checkinFlag,
                textBuilder: (int value) => switch (value) {
                  1 => '签到+签退',
                  2 => '签到',
                  3 => '签退',
                  _ => '无需考勤',
                },
                onChanged: (int value) {
                  if (_submitting) return;
                  setState(() => _checkinFlag = value);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
      bottomBar: _SubmitBar(
        error: _error,
        busy: busy,
        submitting: _submitting,
        onSubmit: _submit,
      ),
    );
  }
}

class _TeacherDraft {
  _TeacherDraft(this.candidate)
    : instruct = TextEditingController(text: candidate.instructTime),
      label = TextEditingController(text: '1');

  final ActivityUserCandidate candidate;
  final TextEditingController instruct;
  final TextEditingController label;

  void dispose() {
    instruct.dispose();
    label.dispose();
  }
}

class _FieldTile extends StatelessWidget {
  const _FieldTile({
    required this.title,
    required this.child,
    this.required = false,
  });

  final String title;
  final Widget child;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text.rich(
            TextSpan(
              text: title,
              children: <InlineSpan>[
                if (required)
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: colors.error),
                  ),
              ],
            ),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          FilledInputTheme(
            fillColor: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _SelectorRow extends StatelessWidget {
  const _SelectorRow({
    required this.title,
    required this.value,
    required this.hint,
    this.onTap,
    this.required = false,
    this.loading = false,
  });

  final String title;
  final String value;
  final String hint;
  final VoidCallback? onTap;
  final bool required;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool filled = value.isNotEmpty;
    return AppListRow(
      title: required ? '$title *' : title,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (loading)
            const ActivityIndicator(size: 14)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                filled ? value : hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  color: filled ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: colors.onSurfaceVariant.withValues(alpha: 0.6),
          ),
        ],
      ),
      onTap: loading ? null : onTap,
    );
  }
}

class _HoursTile extends StatelessWidget {
  const _HoursTile({
    required this.title,
    required this.controller,
    required this.enabled,
  });

  final String title;
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: <Widget>[
          Text(
            '$title *',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SizedBox(
              height: 38,
              child: FilledInputTheme(
                fillColor: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    hintText: '请输入学时',
                    isDense: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverField extends StatelessWidget {
  const _CoverField({
    required this.cover,
    required this.uploading,
    required this.onPick,
    required this.onRemove,
  });

  static const double _size = 96;

  final OSSFileInfo? cover;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final OSSFileInfo? file = cover;
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: _size,
        height: _size,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                onTap: uploading ? null : onPick,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  child: uploading
                      ? const Center(
                          child: ActivityIndicator(size: 20),
                        )
                      : file != null
                      ? AppNetworkImage(
                          url: file.url,
                          width: _size,
                          height: _size,
                          memCacheWidth: 320,
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 24,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '上传海报',
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            if (file != null && !uploading)
              Positioned(
                top: 4,
                right: 4,
                child: GestureDetector(
                  onTap: onRemove,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: colors.scrim.withValues(alpha: 0.62),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: colors.surface,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentField extends StatelessWidget {
  const _AttachmentField({
    required this.attachments,
    required this.uploading,
    required this.progress,
    required this.maxCount,
    required this.onPick,
    required this.onRemove,
  });

  static const double _size = 86;

  final List<OSSFileInfo> attachments;
  final bool uploading;
  final String progress;
  final int maxCount;
  final VoidCallback onPick;
  final void Function(OSSFileInfo file) onRemove;
  @override
  Widget build(BuildContext context) {
    final bool canAdd = attachments.length < maxCount;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (final OSSFileInfo file in attachments)
          _AttachmentThumb(
            file: file,
            size: _size,
            onRemove: () => onRemove(file),
          ),
        if (canAdd)
          _AddAttachmentTile(
            size: _size,
            uploading: uploading,
            progress: progress,
            onTap: onPick,
          ),
      ],
    );
  }
}

class _AttachmentThumb extends StatelessWidget {
  const _AttachmentThumb({
    required this.file,
    required this.size,
    required this.onRemove,
  });

  final OSSFileInfo file;
  final double size;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: _isImageFile(file)
                ? AppNetworkImage(
                    url: file.url,
                    width: size,
                    height: size,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    memCacheWidth: 240,
                  )
                : Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          _documentIcon(
                            file.name.isNotEmpty ? file.name : file.url,
                          ),
                          size: 24,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          file.name.isNotEmpty ? file.name : '附件',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.25,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: colors.scrim.withValues(alpha: 0.62),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: colors.surface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddAttachmentTile extends StatelessWidget {
  const _AddAttachmentTile({
    required this.size,
    required this.uploading,
    required this.progress,
    required this.onTap,
  });

  final double size;
  final bool uploading;
  final String progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: uploading ? null : onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.8),
          ),
        ),
        child: uploading
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const ActivityIndicator(size: 20),
                  if (progress.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        progress,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.attach_file_rounded,
                    size: 24,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '添加附件',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _TeacherRow extends StatelessWidget {
  const _TeacherRow({
    required this.draft,
    required this.enabled,
    required this.showLabel,
    required this.onRemove,
  });

  final _TeacherDraft draft;
  final bool enabled;
  final bool showLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppListRow(
      title: draft.candidate.displayName,
      subtitle: '指导课时',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: showLabel ? 62 : 74,
            height: 36,
            child: FilledInputTheme(
              fillColor: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
              child: TextField(
                controller: draft.instruct,
                enabled: enabled,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(
                    RegExp(r'^\d*\.?\d{0,2}'),
                  ),
                ],
                decoration: const InputDecoration(
                  hintText: '课时',
                  isDense: true,
                ),
              ),
            ),
          ),
          if (showLabel) ...<Widget>[
            const SizedBox(width: 6),
            SizedBox(
              width: 62,
              height: 36,
              child: FilledInputTheme(
                fillColor: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
                child: TextField(
                  controller: draft.label,
                  enabled: enabled,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    hintText: '标签',
                    isDense: true,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 2),
          IconButton(
            tooltip: '移除',
            onPressed: enabled ? onRemove : null,
            icon: Icon(
              Icons.close_rounded,
              size: 17,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmitBar extends StatelessWidget {
  const _SubmitBar({
    required this.error,
    required this.busy,
    required this.submitting,
    required this.onSubmit,
  });

  final String error;
  final bool busy;
  final bool submitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.error_outline_rounded,
                        size: 15,
                        color: colors.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          error,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : onSubmit,
                  child: submitting
                      ? const ActivityIndicator(size: 16)
                      : const Text('提交'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const Set<String> _imageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'gif',
  'webp',
  'bmp',
  'heic',
  'heif',
};

String _extensionOf(String source) {
  final int dot = source.lastIndexOf('.');
  if (dot < 0 || dot == source.length - 1) return '';
  return source.substring(dot + 1).toLowerCase();
}

bool _isImageFile(OSSFileInfo file) {
  final String source = file.name.isNotEmpty ? file.name : file.url;
  return _imageExtensions.contains(_extensionOf(source));
}

IconData _documentIcon(String name) {
  switch (_extensionOf(name)) {
    case 'pdf':
      return Icons.picture_as_pdf_outlined;
    case 'doc':
    case 'docx':
      return Icons.description_outlined;
    case 'xls':
    case 'xlsx':
    case 'csv':
      return Icons.table_chart_outlined;
    case 'ppt':
    case 'pptx':
      return Icons.slideshow_outlined;
    case 'zip':
    case 'rar':
    case '7z':
      return Icons.folder_zip_outlined;
    default:
      return Icons.insert_drive_file_outlined;
  }
}
