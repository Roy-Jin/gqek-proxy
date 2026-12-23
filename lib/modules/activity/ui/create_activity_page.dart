import 'dart:async';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_result.dart';
import '../../../core/services/oss_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_dialogs.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../../../core/ui/widgets/attachment_preview.dart';
import '../../../core/ui/widgets/team_avatar.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/json_read.dart';
import '../../auth/domain/school_option.dart';
import '../../auth/domain/user_brief.dart';
import '../../auth/state/school_controller.dart';
import '../../auth/state/session_controller.dart';
import '../data/activity_api.dart';
import '../data/activity_form_store.dart';
import '../domain/activity_models.dart';
import '../domain/create_activity_models.dart';
import 'widgets/activity_form_templates.dart';
import 'widgets/create_activity_pickers.dart';
import 'widgets/number_stepper.dart';

const int _maxFileBytes = 10 * 1024 * 1024;
const int _maxAttachments = 5;
const int _maxTeachers = 5;

class CreateActivityFormPage extends ConsumerStatefulWidget {
  const CreateActivityFormPage({
    super.key,
    required this.kind,
    this.editActivityId,
    this.initialSnapshot,
    this.initialProcessId = '',
    this.initialCover,
    this.initialAttachments = const <OSSFileInfo>[],
    this.editRaw,
    this.limitedEdit = false,
    this.adminMode = false,
    this.loadTeams,
    this.loadDepts,
    this.pickAdmin,
  });

  final ActivityCreateKind kind;

  /// When set the form edits this activity instead of creating a new one.
  final String? editActivityId;
  final ActivityFormSnapshot? initialSnapshot;
  final String initialProcessId;
  final OSSFileInfo? initialCover;
  final List<OSSFileInfo> initialAttachments;

  /// The full detail payload; the update endpoint, like the H5 client, expects
  /// the loaded object with its relation ids, not only the form fields.
  final Map<String, Object?>? editRaw;

  /// After the initial review only a subset of fields stay editable.
  final bool limitedEdit;

  /// Admin creation uses the same form but may choose any host and a specific
  /// activity administrator instead of being bound to the signed-in account.
  final bool adminMode;
  final Future<List<ActivityTeamOption>> Function()? loadTeams;
  final Future<List<ActivityDeptOption>> Function()? loadDepts;
  final Future<ActivityUserCandidate?> Function(BuildContext context)?
  pickAdmin;

  @override
  ConsumerState<CreateActivityFormPage> createState() =>
      _CreateActivityFormPageState();
}

class _CreateActivityFormPageState
    extends ConsumerState<CreateActivityFormPage> {
  late final ActivityApi _api;
  late final ActivityFormStore _formStore;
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
  final TextEditingController _hours = TextEditingController(text: '0.5');
  final TextEditingController _serviceTime = TextEditingController(text: '0.5');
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
  DateTimeRangeValue? _registerRange;
  DateTimeRangeValue? _activityRange;
  OSSFileInfo? _cover;
  final List<OSSFileInfo> _attachments = <OSSFileInfo>[];

  int _degree = 2;
  int _signUpType = 1;
  final int _signUpAudit = 1;
  int _checkinFlag = 1;
  final int _checkinType = 0;
  int _taskFlag = 0;

  bool _uploadingCover = false;
  bool _applyingLogo = false;
  bool _uploadingAttachments = false;
  int _attachDone = 0;
  int _attachTotal = 0;
  bool _submitting = false;
  bool _submitted = false;
  bool _leaveDialogOpen = false;
  String _error = '';

  ActivityCreateKind get _kind => widget.kind;
  bool get _cultural => _kind.isCultural;
  bool get _editing => widget.editActivityId != null;
  bool get _copying => !_editing && widget.initialSnapshot != null;
  bool get _hostLogoAvailable =>
      ((_cultural ? _dept?.avatar : _team?.avatar) ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _api = ref.read(activityApiProvider);
    _formStore = ref.read(activityFormStoreProvider);
    _user = ref.read(sessionProvider).user;
    _schoolId = SchoolSelection.resolveSchoolId(
      _user?.schoolId ?? '',
      ref.read(selectedSchoolProvider).schoolId,
    );
    _prefillPhone();
    if (_editing || _copying) {
      _processId = widget.initialProcessId;
      final ActivityFormSnapshot? snapshot = widget.initialSnapshot;
      if (snapshot != null) _applySnapshot(snapshot, notify: false);
      _cover = widget.initialCover;
      _attachments.addAll(widget.initialAttachments);
    }
    // Keep the activity's own workflow instead of the default first one.
    if (!((_editing || _copying) && _processId.isNotEmpty)) {
      _loadProcess();
    }
    if (_cultural) {
      if (!widget.adminMode) _bindCurrentAdmin(notify: false);
      _bootstrapCultural();
    } else {
      _loadTeams();
      _loadClassifies();
      unawaited(_refreshCurrentUser().then((_) => _prefillPhone()));
    }
    if (!_editing && !_copying) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_restoreDraftIfAny());
      });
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
    _hours.dispose();
    _serviceTime.dispose();
    for (final _TeacherDraft teacher in _teachers) {
      teacher.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrapCultural() async {
    await _refreshCurrentUser();
    if (!mounted) return;
    _prefillPhone();
    if (!widget.adminMode) _bindCurrentAdmin();
    await _loadDepts();
  }

  void _bindCurrentAdmin({bool notify = true}) {
    final ActivityUserCandidate? value = _currentAdminValue();
    if (value == null) return;
    if (notify) {
      setState(() => _admin = value);
    } else {
      _admin = value;
    }
  }

  ActivityUserCandidate? _currentAdminValue() {
    final UserBrief? user = _user;
    if (user == null || user.userId.isEmpty) return null;
    return ActivityUserCandidate(
      userId: user.userId,
      nickName: user.nickName,
      userName: user.userName,
    );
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

  /// Fills the contact phone from the signed-in profile for a new activity.
  void _prefillPhone() {
    if (!mounted || _editing) return;
    final String phone = _user?.phone ?? '';
    if (_phone.text.trim().isEmpty && phone.isNotEmpty) {
      _phone.text = phone;
    }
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
      final List<ActivityTeamOption> loaded;
      if (widget.loadTeams != null) {
        loaded = await widget.loadTeams!();
      } else {
        final ApiResult result = await _api.listTeams();
        result.ensureSuccess();
        loaded = result.rows.map(ActivityTeamOption.fromJson).toList();
      }
      final List<ActivityTeamOption> teams = loaded
          .where((ActivityTeamOption item) => item.teamId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _teams = teams;
        final ActivityTeamOption? current = _team;
        // Rebind a restored selection so its avatar comes from the loaded list.
        _team = current == null
            ? (widget.adminMode || teams.isEmpty ? null : teams.first)
            : teams.firstWhere(
                (ActivityTeamOption item) => item.teamId == current.teamId,
                orElse: () => current,
              );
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
      final List<ActivityDeptOption> loaded;
      if (widget.loadDepts != null) {
        loaded = await widget.loadDepts!();
      } else {
        final ApiResult result = await _api.listOwnDepartments(
          userId: _user?.userId ?? '',
          schoolId: _schoolId,
        );
        result.ensureSuccess();
        // The organisations endpoint may return a bare array or a page envelope.
        final Object? payload = result.payload;
        final List<Map<String, dynamic>> rows = payload is List
            ? payload
                  .whereType<Map>()
                  .map((Map item) => item.cast<String, dynamic>())
                  .toList(growable: false)
            : result.rows;
        loaded = rows.map(ActivityDeptOption.fromJson).toList();
      }
      final List<ActivityDeptOption> list = loaded
          // Only admin/owner organisations may host a cultural activity.
          .where(
            (ActivityDeptOption item) =>
                item.deptId.isNotEmpty &&
                (widget.adminMode || item.identity >= 1),
          )
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _depts = list;
        final ActivityDeptOption? current = _dept;
        // Rebind a restored selection so its avatar comes from the loaded list.
        _dept = current == null
            ? (widget.adminMode ? null : _findOwnDept(list))
            : list.firstWhere(
                (ActivityDeptOption item) => item.deptId == current.deptId,
                orElse: () => current,
              );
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
    ];
    for (final String id in ids) {
      for (final ActivityDeptOption dept in depts) {
        if (dept.deptId == id) return dept;
      }
    }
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

  /// Closes the keyboard before a picker opens. Otherwise the pushed route
  /// restores focus to the last field when it pops and the keyboard jumps back.
  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _chooseDept() async {
    _dismissKeyboard();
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

  Future<void> _chooseTeam() async {
    _dismissKeyboard();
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
    _dismissKeyboard();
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

  Future<void> _chooseAdmin() async {
    _dismissKeyboard();
    final Future<ActivityUserCandidate?> Function(BuildContext)? picker =
        widget.pickAdmin;
    if (picker == null) return;
    final ActivityUserCandidate? selected = await picker(context);
    if (selected == null || !mounted) return;
    setState(() {
      _admin = selected;
      if (selected.phone.isNotEmpty) _phone.text = selected.phone;
      _error = '';
    });
  }

  Future<void> _pickRegisterRange() async {
    _dismissKeyboard();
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
      // Editing keeps the original past times; a new activity must stay ahead.
      minStart: _editing ? null : now,
      minStartHint: '报名开始时间不能早于当前时间',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _registerRange = picked;
      _error = '';
    });
  }

  Future<void> _pickActivityRange() async {
    _dismissKeyboard();
    final DateTime? registerEnd = _registerRange?.end;
    final DateTime base = registerEnd ?? DateTime.now();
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
      minStart: registerEnd,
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
    _dismissKeyboard();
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
      if (!mounted) return;
      setState(() => _cover = uploaded);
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
    if (_cover == null) return;
    setState(() => _cover = null);
  }

  /// Reuses the selected host's logo as the poster. When the host only exposes
  /// a URL, the image is uploaded once and the resulting id is cached.
  Future<void> _useHostLogo() async {
    if (_applyingLogo || _uploadingCover || _submitting) return;
    final String label = _cultural ? '组织' : '团队';
    final String rawAvatar = (_cultural ? _dept?.avatar : _team?.avatar) ?? '';
    final String avatarOssId =
        (_cultural ? _dept?.avatarOssId : _team?.avatarOssId) ?? '';
    if (rawAvatar.isEmpty && avatarOssId.isEmpty) return;

    final String sourceUrl = _absoluteLogoUrl(rawAvatar);
    String ossId = avatarOssId;
    String displayUrl = sourceUrl;
    setState(() => _applyingLogo = true);
    try {
      if (ossId.isEmpty) {
        final String cached = ref.read(ossServiceProvider).cachedId(sourceUrl);
        if (cached.isNotEmpty && await _ossIdExists(cached)) ossId = cached;
      }
      if (ossId.isEmpty) {
        final OSSFileInfo uploaded = await _uploadLogoFromUrl(sourceUrl);
        ossId = uploaded.ossId;
        if (_isRemoteUrl(uploaded.url)) displayUrl = uploaded.url;
        ref.read(ossServiceProvider).rememberId(sourceUrl, ossId);
      }
      // The host may only expose an OSS id, so resolve it for the preview.
      if (!_isRemoteUrl(displayUrl)) {
        try {
          final String resolved = await ref
              .read(ossServiceProvider)
              .resolveUrl(ossId);
          if (resolved.isNotEmpty) displayUrl = resolved;
        } catch (_) {
          // Keep the failure handling below.
        }
      }
      if (!mounted) return;
      if (ossId.isEmpty || displayUrl.isEmpty) {
        ToastService.error('无法获取${label}LOGO');
        return;
      }
      setState(() {
        _cover = OSSFileInfo(
          ossId: ossId,
          url: displayUrl,
          name: '${label}LOGO',
        );
        _error = '';
      });
    } catch (error) {
      if (mounted) {
        ToastService.error('使用${label}LOGO失败：${errorMessage(error)}');
      }
    } finally {
      if (mounted) setState(() => _applyingLogo = false);
    }
  }

  /// A remembered upload can be stale, so confirm the id still resolves before
  /// reusing it; otherwise the created activity would reference a dead file.
  Future<bool> _ossIdExists(String ossId) async {
    try {
      final ApiResult result = await _api.listOssByIds(<String>[ossId]);
      result.ensureSuccess();
      final Object? payload = result.payload;
      if (payload is! List) return false;
      for (final Object? item in payload) {
        if (item is Map && jsonText(item['ossId']) == ossId) return true;
      }
    } catch (_) {
      // Fall through so a fresh copy is uploaded instead.
    }
    return false;
  }

  /// Downloads a logo that only has a URL and stores it as an OSS file.
  Future<OSSFileInfo> _uploadLogoFromUrl(String url) async {
    if (!_isRemoteUrl(url)) throw Exception('LOGO 地址无效');
    final Dio dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    final Response<List<int>> response = await dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: <String, Object?>{'Accept': 'image/*'},
      ),
    );
    final List<int>? data = response.data;
    if (data == null || data.isEmpty) throw Exception('LOGO 下载失败');
    if (data.length > _maxFileBytes) throw Exception('LOGO 超过 10MB');

    // Re-encode so the stored file always matches its extension and decodes on
    // every client, even when the source is a compressed or mislabeled variant.
    final Uint8List png = await _normalizeLogoBytes(Uint8List.fromList(data));
    final ApiResult result = await _api.uploadAttachment(
      fileName: 'logo.png',
      bytes: png,
    );
    result.ensureSuccess();
    final Map<String, dynamic>? payload = jsonMap(result.payload);
    if (payload == null) throw Exception('上传返回数据为空');
    final OSSFileInfo parsed = OSSFileInfo.fromJson(payload);
    if (parsed.ossId.isEmpty) throw Exception('上传返回附件 ID 为空');
    return parsed;
  }

  /// Decodes the downloaded image and re-encodes it as PNG.
  static Future<Uint8List> _normalizeLogoBytes(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      image = (await codec.getNextFrame()).image;
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (data == null) throw Exception('LOGO 转换失败');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      throw Exception('LOGO 图片格式不受支持');
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  /// Server logos may be absolute, protocol-relative or anchored at the API
  /// host; normalize them so both the download and the preview work.
  static String _absoluteLogoUrl(String raw) {
    if (raw.isEmpty) return '';
    if (_isRemoteUrl(raw)) return raw;
    if (raw.startsWith('//')) return 'https:$raw';
    final Uri base = Uri.parse(AppConfig.apiBaseUrl);
    final String basePath = base.path.replaceAll(RegExp(r'/+$'), '');
    if (basePath.isNotEmpty && raw.startsWith('$basePath/')) {
      return '${base.origin}$raw';
    }
    return raw.startsWith('/') ? '${base.origin}$raw' : '${base.origin}/$raw';
  }

  static bool _isRemoteUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  Future<void> _pickAttachments() async {
    _dismissKeyboard();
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
      if (!mounted) return;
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
  }

  Future<void> _addTeacher() async {
    _dismissKeyboard();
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

  bool get _hasFormContent {
    // A phone prefilled from the profile is not content the user typed.
    final String phone = _phone.text.trim();
    final bool phoneChanged = phone.isNotEmpty && phone != (_user?.phone ?? '');
    return _name.text.trim().isNotEmpty ||
        _people.text.trim().isNotEmpty ||
        _location.text.trim().isNotEmpty ||
        phoneChanged ||
        _intro.text.trim().isNotEmpty ||
        _teachers.isNotEmpty ||
        _registerRange != null ||
        _activityRange != null ||
        _cover != null ||
        _attachments.isNotEmpty;
  }

  ActivityFormSnapshot _captureSnapshot() {
    final DateTimeRangeValue? register = _registerRange;
    final DateTimeRangeValue? activity = _activityRange;
    return ActivityFormSnapshot(
      name: _name.text.trim(),
      people: _people.text.trim(),
      location: _location.text.trim(),
      phone: _phone.text.trim(),
      intro: _intro.text.trim(),
      fund: _fund.text.trim(),
      studentHours: _hours.text.trim(),
      assistHours: _hours.text.trim(),
      adminHours: _hours.text.trim(),
      serviceTime: _serviceTime.text.trim(),
      degree: _degree,
      signUpType: _signUpType,
      checkinFlag: _checkinFlag,
      taskFlag: _taskFlag,
      teamId: _team?.teamId ?? '',
      teamName: _team?.teamName ?? '',
      deptId: _dept?.deptId ?? '',
      deptName: _dept?.deptName ?? '',
      classifyId: _classify?.classifyId ?? '',
      classifyName: _classify?.classifyName ?? '',
      adminId: _admin?.userId ?? '',
      adminNickName: _admin?.nickName ?? '',
      adminUserName: _admin?.userName ?? '',
      teachers: <ActivityFormTeacher>[
        for (final _TeacherDraft teacher in _teachers)
          ActivityFormTeacher(
            userId: teacher.candidate.userId,
            nickName: teacher.candidate.nickName,
            userName: teacher.candidate.userName,
            instruct: teacher.instruct.text.trim(),
            label: teacher.label.text.trim(),
          ),
      ],
      cover: _cover == null
          ? null
          : ActivityFormFile(
              ossId: _cover!.ossId,
              url: _cover!.url,
              name: _cover!.name,
            ),
      attachments: <ActivityFormFile>[
        for (final OSSFileInfo file in _attachments)
          ActivityFormFile(ossId: file.ossId, url: file.url, name: file.name),
      ],
      registerStart: register?.start,
      registerEnd: register?.end,
      activityStart: activity?.start,
      activityEnd: activity?.end,
    );
  }

  void _applySnapshot(ActivityFormSnapshot snapshot, {bool notify = true}) {
    _dismissKeyboard();
    for (final _TeacherDraft teacher in _teachers) {
      teacher.dispose();
    }
    _name.text = snapshot.name;
    _people.text = snapshot.people;
    _location.text = snapshot.location;
    _phone.text = snapshot.phone;
    if (_phone.text.trim().isEmpty) _prefillPhone();
    _intro.text = snapshot.intro;
    _fund.text = snapshot.fund;
    _hours.text = snapshot.studentHours.isNotEmpty
        ? snapshot.studentHours
        : '0.5';
    _serviceTime.text = snapshot.serviceTime;
    DateTimeRangeValue? rangeOf(DateTime? start, DateTime? end) {
      if (start == null || end == null) return null;
      return DateTimeRangeValue(start, end);
    }

    void apply() {
      _teachers
        ..clear()
        ..addAll(<_TeacherDraft>[
          for (final ActivityFormTeacher teacher in snapshot.teachers)
            _TeacherDraft(
              ActivityUserCandidate(
                userId: teacher.userId,
                nickName: teacher.nickName,
                userName: teacher.userName,
              ),
              instruct: teacher.instruct,
              label: teacher.label,
            ),
        ]);
      final ActivityTeamOption? restoredTeam = snapshot.teamId.isEmpty
          ? null
          : ActivityTeamOption(
              teamId: snapshot.teamId,
              teamName: snapshot.teamName,
            );
      final ActivityDeptOption? restoredDept = snapshot.deptId.isEmpty
          ? null
          : ActivityDeptOption(
              deptId: snapshot.deptId,
              deptName: snapshot.deptName,
            );
      // Reuse the loaded list entry so a restored host keeps its logo.
      _team = restoredTeam == null
          ? null
          : _teams.firstWhere(
              (ActivityTeamOption item) => item.teamId == restoredTeam.teamId,
              orElse: () => restoredTeam,
            );
      _dept = restoredDept == null
          ? null
          : _depts.firstWhere(
              (ActivityDeptOption item) => item.deptId == restoredDept.deptId,
              orElse: () => restoredDept,
            );
      _classify = snapshot.classifyId.isEmpty
          ? null
          : ActivityClassifyOption(
              classifyId: snapshot.classifyId,
              classifyName: snapshot.classifyName,
            );
      _admin = snapshot.adminId.isEmpty
          ? null
          : ActivityUserCandidate(
              userId: snapshot.adminId,
              nickName: snapshot.adminNickName,
              userName: snapshot.adminUserName,
            );
      // Ordinary cultural creation binds the admin to the signed-in account.
      // Admin creation keeps the chosen admin (for example from a copied form).
      if (_cultural && !widget.adminMode) {
        final ActivityUserCandidate? self = _currentAdminValue();
        if (self != null) _admin = self;
      }
      _registerRange = rangeOf(snapshot.registerStart, snapshot.registerEnd);
      _activityRange = rangeOf(snapshot.activityStart, snapshot.activityEnd);
      _degree = snapshot.degree;
      _signUpType = snapshot.signUpType;
      _checkinFlag = snapshot.checkinFlag;
      _taskFlag = snapshot.taskFlag;
      _error = '';
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  /// Applies a snapshot and keeps only the cover and attachments that still
  /// exist on the OSS service.
  Future<void> _applySnapshotWithFiles(ActivityFormSnapshot snapshot) async {
    final List<String> ids = <String>[
      if ((snapshot.cover?.ossId ?? '').isNotEmpty) snapshot.cover!.ossId,
      for (final ActivityFormFile file in snapshot.attachments)
        if (file.ossId.isNotEmpty) file.ossId,
    ];
    Set<String>? valid;
    if (ids.isNotEmpty) {
      try {
        final ApiResult result = await _api.listOssByIds(ids);
        result.ensureSuccess();
        valid = <String>{
          for (final Map<String, dynamic> raw in jsonMapList(result.payload))
            jsonText(raw['ossId']),
        };
      } catch (_) {
        // Verification failed; keep the saved records untouched.
      }
    }
    if (!mounted) return;

    final ActivityFormFile? cover = snapshot.cover;
    final bool keepCover =
        cover != null &&
        cover.ossId.isNotEmpty &&
        (valid == null || valid.contains(cover.ossId));
    final List<ActivityFormFile> kept = <ActivityFormFile>[
      for (final ActivityFormFile file in snapshot.attachments)
        if (file.ossId.isNotEmpty &&
            (valid == null || valid.contains(file.ossId)))
          file,
    ];
    final int dropped =
        (cover != null && cover.ossId.isNotEmpty && !keepCover ? 1 : 0) +
        snapshot.attachments.length -
        kept.length;

    setState(() {
      _applySnapshot(snapshot, notify: false);
      _cover = keepCover
          ? OSSFileInfo(ossId: cover.ossId, url: cover.url, name: cover.name)
          : null;
      _attachments
        ..clear()
        ..addAll(<OSSFileInfo>[
          for (final ActivityFormFile file in kept)
            OSSFileInfo(ossId: file.ossId, url: file.url, name: file.name),
        ]);
    });
    if (dropped > 0) ToastService.error('已忽略 $dropped 个失效的附件');
  }

  Future<void> _restoreDraftIfAny() async {
    final ActivityFormSnapshot? snapshot = _formStore.readDraft(_kind);
    if (snapshot == null) return;
    if (!snapshot.hasContent) {
      await _formStore.clearDraft(_kind);
      return;
    }
    if (!mounted) return;
    final bool? restore = await showRestoreDraftDialog(context);
    if (!mounted || restore == null) return;
    if (restore) await _applySnapshotWithFiles(snapshot);
    await _formStore.clearDraft(_kind);
  }

  Future<void> _handleBack() async {
    if (_leaveDialogOpen || _submitting) return;
    if (_editing || _copying) {
      Navigator.of(context).pop();
      return;
    }
    if (!_hasFormContent) {
      Navigator.of(context).pop();
      return;
    }
    _leaveDialogOpen = true;
    _dismissKeyboard();
    final ActivityLeaveChoice? choice = await showLeaveDraftDialog(context);
    _leaveDialogOpen = false;
    if (choice == null || !mounted) return;
    if (choice == ActivityLeaveChoice.saveDraft) {
      await _formStore.saveDraft(_kind, _captureSnapshot());
    } else {
      await _formStore.clearDraft(_kind);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openTemplates() async {
    _dismissKeyboard();
    final ActivityFormSnapshot? snapshot = await showActivityTemplatesSheet(
      context,
      store: _formStore,
      kind: _kind,
      form: _hasFormContent ? _captureSnapshot() : null,
    );
    if (snapshot == null || !mounted) return;
    await _applySnapshotWithFiles(snapshot);
    if (!mounted) return;
    ToastService.success('模板已加载');
  }

  Future<void> _submit() async {
    if (_submitting || _uploadingCover || _uploadingAttachments) return;
    if (_loadingProcess) return _fail('活动流程加载中，请稍候');
    if (_processId.isEmpty) {
      return _fail(_processError.isNotEmpty ? _processError : '活动流程加载失败，请返回重试');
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
      if (widget.adminMode) {
        final ActivityUserCandidate? admin = _admin;
        if (admin == null || admin.userId.isEmpty) {
          return _fail('活动管理员不能为空');
        }
      }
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
    // Only a new activity needs a future register start; the server accepts
    // past times when editing an activity that already passed its review.
    if (!_editing && !register.start.isAfter(now)) {
      return _fail('报名开始时间应当大于现在时间！');
    }
    if (!activity.start.isAfter(register.end)) {
      return _fail('活动开始时间应该大于活动报名结束时间！');
    }

    final String fundText = _fund.text.trim();
    final String hoursText = _cultural ? _hours.text.trim() : '';
    final String serviceTimeText = _cultural ? '' : _serviceTime.text.trim();
    if (!_cultural) {
      final double? serviceTime = double.tryParse(serviceTimeText);
      if (serviceTime == null || serviceTime <= 0) {
        return _fail('活动时长不能为空');
      }
    }
    if (_cultural) {
      final double? fund = double.tryParse(fundText);
      if (fund == null || fund < 10 || fund > 99999999) {
        return _fail('活动经费应在 10~99999999 之间');
      }
      final double? hours = double.tryParse(hoursText);
      if (hours == null || hours <= 0) {
        return _fail('学时设置不能为空');
      }
    }

    final String peopleText = people.toString();
    final String classifyId = _cultural
        ? culturalActivityClassifyId
        : _classify!.classifyId;
    final String? undertakeId = _cultural ? maintainerId : null;
    final String? adminId = (_cultural || widget.adminMode)
        ? _admin!.userId
        : null;

    final Map<String, Object?> formPayload = <String, Object?>{
      if (_editing) 'activityId': widget.editActivityId,
      'activityType': _kind.activityType,
      'activityDegree': _cultural || _editing ? _degree.toString() : '',
      'activitiyTeacherBoList': <Map<String, Object?>>[
        for (final _TeacherDraft teacher in _teachers)
          <String, Object?>{
            'teacherId': teacher.candidate.userId,
            'teacherName': teacher.candidate.displayName,
            'nickName': teacher.candidate.nickName.isNotEmpty
                ? teacher.candidate.nickName
                : teacher.candidate.displayName,
            'userId': teacher.candidate.userId,
            'instructTime': _cultural ? hoursText : serviceTimeText,
            if (_cultural) 'instructLabel': hoursText,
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
      'studentHours': hoursText,
      'assistHours': hoursText,
      'adminHours': hoursText,
      if (serviceTimeText.isNotEmpty) 'serviceTime': serviceTimeText,
      if (_cultural) 'importEndTime': '',
      'activityName': name,
      'maintainerId': maintainerId,
      'undertakeId': ?undertakeId,
      'studentId': ?adminId,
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
        <String, Object?>{'studentIdentity': 0, 'attendTime': hoursText},
        <String, Object?>{'studentIdentity': 1, 'attendTime': hoursText},
        <String, Object?>{'studentIdentity': 2, 'attendTime': hoursText},
      ],
      'provinceFlag': _cultural && _schoolId != '103' ? 0 : 1,
      'schoolId': _schoolId,
      'processId': _processId,
    };

    final Map<String, Object?> payload = _editing
        ? _mergeEditPayload(widget.editRaw, formPayload)
        : formPayload;

    setState(() {
      _submitting = true;
      _error = '';
    });
    try {
      final ApiResult result;
      if (_editing) {
        result = _cultural
            ? await _api.updateCulturalActivity(payload)
            : await _api.updateVolunteerActivity(payload);
      } else {
        result = _cultural
            ? await _api.createCulturalActivity(payload)
            : await _api.createVolunteerActivity(payload);
      }
      result.ensureSuccess();
      _submitted = true;
      if (!_editing && !_copying) unawaited(_formStore.clearDraft(_kind));
      if (!mounted) return;
      await showResultDialog(
        context,
        title: _editing ? '保存成功' : '创建成功',
        message: _editing
            ? '活动信息已更新'
            : _cultural
            ? '文体活动已创建'
            : '志愿活动已创建',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Mirrors the H5 client: start from the loaded detail so relation ids ride
  /// along, then overwrite the fields the form owns.
  Map<String, Object?> _mergeEditPayload(
    Map<String, Object?>? raw,
    Map<String, Object?> form,
  ) {
    if (raw == null) return form;
    final Map<String, Object?> merged = <String, Object?>{...raw, ...form};
    final Map<String, dynamic>? rawLimit = jsonMap(raw['activitiyLimitInfoVo']);
    if (rawLimit != null) {
      merged['activitiyLimitInfoBo'] = <String, Object?>{
        ...rawLimit,
        ...?jsonMap(form['activitiyLimitInfoBo']),
      };
    }
    return merged;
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

  /// Locks a field that cannot change once the activity passed its review.
  Widget _locked(Widget child) {
    if (!widget.limitedEdit) return child;
    return IgnorePointer(child: Opacity(opacity: 0.45, child: child));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final bool busy = _submitting || _uploadingCover || _uploadingAttachments;
    return PopScope(
      canPop: _submitted,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_handleBack());
      },
      child: AppSubpageScaffold(
        title: _editing ? (_cultural ? '编辑文体活动' : '编辑志愿活动') : _kind.pageTitle,
        actions: <Widget>[
          if (!_editing)
            AppBarIconButton(
              icon: const Icon(LucideIcons.bookmark),
              tooltip: '模板管理',
              onPressed: _openTemplates,
            ),
        ],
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
                    GlyphIcon(AppGlyphs.error, size: 15, color: colors.error),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _processError,
                        style: TextStyle(fontSize: 12, color: colors.error),
                      ),
                    ),
                    AppButton(
                      label: '重试',
                      tone: AppButtonTone.neutral,
                      height: 36,
                      onPressed: _loadProcess,
                    ),
                  ],
                ),
              ),
            AppSection(
              title: '基本信息',
              icon: const Icon(LucideIcons.fileText),
              items: <Widget>[
                _FieldTile(
                  title: '活动名称',
                  required: true,
                  child: TextField(
                    controller: _name,
                    enabled: !_submitting,
                    inputFormatters: <TextInputFormatter>[
                      LengthLimitingTextInputFormatter(50),
                    ],
                    decoration: const InputDecoration(hintText: '请输入活动名称'),
                  ),
                ),
                if (_cultural) ...<Widget>[
                  _locked(
                    _SelectorRow(
                      title: '主办单位',
                      required: true,
                      value: _dept?.deptName ?? '',
                      hint: _deptError.isNotEmpty ? '加载失败，点击重试' : '请选择主办单位',
                      loading: _loadingDepts,
                      leading: TeamAvatar(
                        avatarUrl: _dept?.avatar ?? '',
                        teamName: _dept?.deptName ?? '',
                        size: 28,
                      ),
                      onTap: _chooseDept,
                    ),
                  ),
                  _locked(
                    AppOptionsRow<int>(
                      title: '级别',
                      options: const <int>[1, 2, 3, 4],
                      value: _degree,
                      textBuilder: (int value) => switch (value) {
                        2 => '院系级',
                        3 => '专业',
                        4 => '班级',
                        _ => '校级',
                      },
                      onChanged: (int value) {
                        if (_submitting || widget.limitedEdit) return;
                        setState(() => _degree = value);
                      },
                    ),
                  ),
                  _locked(
                    _SelectorRow(
                      title: '活动管理员',
                      required: true,
                      value: _admin?.displayName ?? '',
                      hint: widget.adminMode ? '请选择活动管理员' : '当前账号',
                      showChevron: widget.adminMode,
                      onTap: widget.adminMode ? _chooseAdmin : null,
                    ),
                  ),
                ] else ...<Widget>[
                  _locked(
                    _SelectorRow(
                      title: '主办单位',
                      required: true,
                      value: _team?.teamName ?? '',
                      hint: _teamError.isNotEmpty ? '加载失败，点击重试' : '请选择主办单位',
                      loading: _loadingTeams,
                      leading: TeamAvatar(
                        avatarUrl: _team?.avatar ?? '',
                        teamName: _team?.teamName ?? '',
                        size: 28,
                      ),
                      onTap: _chooseTeam,
                    ),
                  ),
                  if (widget.adminMode)
                    _locked(
                      _SelectorRow(
                        title: '活动管理员',
                        required: true,
                        value: _admin?.displayName ?? '',
                        hint: '请选择活动管理员',
                        onTap: _chooseAdmin,
                      ),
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
                _locked(
                  _NumberRow(
                    title: _cultural ? '限制人数' : '召集人数',
                    required: true,
                    controller: _people,
                    enabled: !_submitting,
                    min: 1,
                    max: 99999,
                    hintText: '人数',
                  ),
                ),
                _locked(
                  _SelectorRow(
                    title: '报名时间',
                    required: true,
                    value: _rangeLabel(_registerRange),
                    hint: '请选择报名时间',
                    onTap: _pickRegisterRange,
                  ),
                ),
                _locked(
                  _SelectorRow(
                    title: '活动时间',
                    required: true,
                    value: _rangeLabel(_activityRange),
                    hint: '请选择活动时间',
                    onTap: _pickActivityRange,
                  ),
                ),
                if (_cultural)
                  _locked(
                    _NumberRow(
                      title: '学时设置',
                      required: true,
                      controller: _hours,
                      enabled: !_submitting,
                      min: 0.5,
                      max: 999,
                      step: 0.5,
                      decimals: 1,
                      width: 62,
                      hintText: '学时',
                    ),
                  )
                else
                  _locked(
                    _NumberRow(
                      title: '活动时长',
                      required: true,
                      controller: _serviceTime,
                      enabled: !_submitting,
                      min: 0.5,
                      max: 999,
                      step: 0.5,
                      decimals: 1,
                      width: 62,
                      hintText: '小时',
                    ),
                  ),
                _FieldTile(
                  title: '活动地点',
                  required: true,
                  child: TextField(
                    controller: _location,
                    enabled: !_submitting,
                    decoration: const InputDecoration(hintText: '请输入活动地点'),
                  ),
                ),
                _FieldTile(
                  title: '联系方式',
                  required: true,
                  child: TextField(
                    controller: _phone,
                    enabled: !_submitting,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(hintText: '请输入联系方式'),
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
                    decoration: const InputDecoration(hintText: '请输入活动简介'),
                  ),
                ),
                if (_cultural)
                  _locked(
                    _NumberRow(
                      title: '活动经费(元)',
                      controller: _fund,
                      enabled: !_submitting,
                      min: 10,
                      max: 99999999,
                      step: 10,
                      decimals: 2,
                      width: 92,
                      hintText: '金额',
                    ),
                  ),
              ],
            ),
            AppSection(
              title: '活动海报',
              icon: const GlyphIcon(AppGlyphs.photos),
              caption: '必填，最多 1 张',
              trailing: _applyingLogo
                  ? const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: ActivityIndicator(size: 16),
                    )
                  : AppButton(
                      label: _cultural ? '使用组织LOGO' : '使用团队LOGO',
                      tone: AppButtonTone.neutral,
                      height: 32,
                      onPressed:
                          (_submitting ||
                              _uploadingCover ||
                              !_hostLogoAvailable)
                          ? null
                          : _useHostLogo,
                    ),
              items: <Widget>[
                AppSectionRow(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _CoverField(
                      cover: _cover,
                      cultural: _cultural,
                      uploading: _uploadingCover,
                      onPick: _pickCover,
                      onRemove: _removeCover,
                    ),
                  ),
                ),
              ],
            ),
            AppSection(
              title: '附件',
              icon: const Icon(LucideIcons.paperclip),
              caption: '选填，最多 5 个（上传活动方案等）',
              items: <Widget>[
                AppSectionRow(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _AttachmentField(
                      attachments: _attachments,
                      uploading: _uploadingAttachments,
                      progress: _attachTotal > 0
                          ? '$_attachDone/$_attachTotal'
                          : '',
                      maxCount: _maxAttachments,
                      onPick: _pickAttachments,
                      onRemove: _removeAttachment,
                    ),
                  ),
                ),
              ],
            ),
            _locked(
              AppSection(
                title: '指导老师',
                icon: const Icon(LucideIcons.graduationCap),
                caption: _cultural ? '必填，最多 5 位' : '可选填，最多 5 位',
                trailing: IconButton(
                  tooltip: '添加指导老师',
                  onPressed: (_submitting || widget.limitedEdit)
                      ? null
                      : _addTeacher,
                  icon: GlyphIcon(
                    AppGlyphs.add,
                    color: colors.primary,
                    size: 20,
                  ),
                ),
                items: <Widget>[
                  if (_teachers.isEmpty)
                    AppSectionRow(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Text(
                          _cultural ? '请至少添加一位指导老师' : '暂未添加指导老师',
                          style: TextStyle(
                            fontSize: 13,
                            color: _cultural
                                ? colors.error
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  for (final _TeacherDraft teacher in _teachers)
                    _TeacherRow(
                      draft: teacher,
                      enabled: !_submitting && !widget.limitedEdit,
                      onRemove: widget.limitedEdit
                          ? () {}
                          : () => _removeTeacher(teacher),
                    ),
                ],
              ),
            ),
            if (_cultural)
              _locked(
                AppSection(
                  title: '报名信息',
                  icon: const Icon(LucideIcons.clipboardList),
                  items: <Widget>[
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
                        if (_submitting || widget.limitedEdit) return;
                        setState(() => _signUpType = value);
                      },
                    ),
                  ],
                ),
              ),
            _locked(
              AppSection(
                title: '考核方式',
                icon: const Icon(LucideIcons.clipboardCheck),
                items: <Widget>[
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
                        if (_submitting || widget.limitedEdit) return;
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
                      if (_submitting || widget.limitedEdit) return;
                      setState(() => _checkinFlag = value);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
        bottomBar: _SubmitBar(
          error: _error,
          busy: busy,
          submitting: _submitting,
          label: _editing ? '保存修改' : '提交',
          onSubmit: _submit,
        ),
      ),
    );
  }
}

class _TeacherDraft {
  _TeacherDraft(this.candidate, {String? instruct, String? label})
    : instruct = TextEditingController(
        text: instruct ?? candidate.instructTime,
      ),
      label = TextEditingController(text: label ?? '1');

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
    return AppSectionRow(
      child: Padding(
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
    this.leading,
    this.showChevron = true,
  });

  final String title;
  final String value;
  final String hint;
  final VoidCallback? onTap;
  final bool required;
  final bool loading;
  final Widget? leading;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool filled = value.isNotEmpty;
    return AppListRow(
      title: title,
      required: required,
      leading: leading,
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
          if (showChevron) ...<Widget>[
            const SizedBox(width: 4),
            GlyphIcon(
              Glyphs.chevronForward,
              size: 16,
              color: colors.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ],
      ),
      onTap: loading ? null : onTap,
    );
  }
}

class _NumberRow extends StatelessWidget {
  const _NumberRow({
    required this.title,
    required this.controller,
    required this.enabled,
    this.required = false,
    this.min = 0,
    this.max = 999999,
    this.step = 1,
    this.decimals = 0,
    this.width = 56,
    this.hintText = '0',
  });

  final String title;
  final TextEditingController controller;
  final bool enabled;
  final bool required;
  final double min;
  final double max;
  final double step;
  final int decimals;
  final double width;
  final String hintText;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppSectionRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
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
            const Spacer(),
            NumberStepper(
              controller: controller,
              enabled: enabled,
              min: min,
              max: max,
              step: step,
              decimals: decimals,
              width: width,
              hintText: hintText,
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverField extends StatelessWidget {
  const _CoverField({
    required this.cover,
    required this.cultural,
    required this.uploading,
    required this.onPick,
    required this.onRemove,
  });

  static const double _size = 96;

  final OSSFileInfo? cover;
  final bool cultural;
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
                    shape: BoxShape.circle,
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  child: uploading
                      ? const Center(child: ActivityIndicator(size: 20))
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
                            cultural
                                ? GlyphIcon(
                                    AppGlyphs.palette,
                                    size: 24,
                                    color: colors.onSurfaceVariant,
                                  )
                                : Icon(
                                    LucideIcons.heartHandshake,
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
                    child: GlyphIcon(
                      AppGlyphs.close,
                      size: 14,
                      color: const Color(0xFFFFFFFF),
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
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showAttachmentPreview(
                context,
                url: file.url,
                name: file.name,
              ),
              child: _isImageFile(file)
                  ? Container(
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.8),
                        ),
                      ),
                      child: AppNetworkImage(
                        url: file.url,
                        width: size,
                        height: size,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        memCacheWidth: 240,
                      ),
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
                child: GlyphIcon(
                  AppGlyphs.close,
                  size: 14,
                  color: const Color(0xFFFFFFFF),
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
                    LucideIcons.paperclip,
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
    required this.onRemove,
  });

  final _TeacherDraft draft;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppListRow(
      title: draft.candidate.displayName,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(width: 2),
          IconButton(
            tooltip: '移除',
            onPressed: enabled ? onRemove : null,
            icon: GlyphIcon(
              AppGlyphs.close,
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
    required this.label,
    required this.onSubmit,
  });

  final String error;
  final bool busy;
  final bool submitting;
  final String label;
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
                      GlyphIcon(AppGlyphs.error, size: 15, color: colors.error),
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
                child: AppButton(
                  label: label,
                  loading: submitting,
                  onPressed: busy ? null : onSubmit,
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
      return LucideIcons.fileText;
    case 'doc':
    case 'docx':
      return LucideIcons.fileText;
    case 'xls':
    case 'xlsx':
    case 'csv':
      return LucideIcons.table;
    case 'ppt':
    case 'pptx':
      return LucideIcons.presentation;
    case 'zip':
    case 'rar':
    case '7z':
      return LucideIcons.fileArchive;
    default:
      return LucideIcons.file;
  }
}
