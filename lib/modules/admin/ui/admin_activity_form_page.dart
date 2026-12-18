import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/widgets/app_states.dart';
import '../../../core/utils/json_read.dart';
import '../../activity/data/activity_edit_mapper.dart';
import '../../activity/domain/activity_models.dart';
import '../../activity/domain/create_activity_models.dart';
import '../../activity/ui/create_activity_page.dart';
import '../data/admin_activity_api.dart';
import '../data/admin_common_api.dart';
import '../domain/admin_models.dart';
import 'widgets/admin_widgets.dart';

/// Admin entry point for creating, editing and copying activities.
///
/// It intentionally delegates to [CreateActivityFormPage] so the admin form
/// has exactly the same fields, validation, draft rules and submit flow as the
/// regular user form. Only the initial data differs.
class AdminActivityFormPage extends ConsumerStatefulWidget {
  const AdminActivityFormPage({
    super.key,
    required this.kind,
    this.editActivityId,
    this.copyRaw,
    this.detailRaw,
  });

  final AdminActivityKind kind;
  final String? editActivityId;
  final Map<String, dynamic>? copyRaw;

  /// Already loaded detail payload, avoiding a second request on edit.
  final Map<String, dynamic>? detailRaw;

  @override
  ConsumerState<AdminActivityFormPage> createState() =>
      _AdminActivityFormPageState();
}

class _AdminActivityFormPageState extends ConsumerState<AdminActivityFormPage> {
  Map<String, dynamic>? _raw;
  bool _loading = false;
  String _error = '';

  bool get _editing => widget.editActivityId != null;

  @override
  void initState() {
    super.initState();
    _raw = widget.detailRaw;
    if (_editing && _raw == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetchDetail());
    }
  }

  Future<void> _fetchDetail() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final ApiResult response = await ref
          .read(adminActivityApiProvider)
          .detail(
            volunteer: widget.kind == AdminActivityKind.volunteer,
            activityId: widget.editActivityId!,
          );
      response.ensureSuccess();
      final Map<String, dynamic>? data = adminPayloadMap(response);
      if (!mounted) return;
      setState(() => _raw = data);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const AppSubpageScaffold(
        title: '加载活动',
        body: Center(child: ActivityIndicator()),
      );
    }
    if (_error.isNotEmpty) {
      return AppSubpageScaffold(
        title: '加载活动',
        body: Center(
          child: AppErrorState(message: _error, onRetry: _fetchDetail),
        ),
      );
    }
    final bool volunteer = widget.kind == AdminActivityKind.volunteer;
    final Map<String, dynamic>? raw = _editing
        ? _raw
        : (widget.copyRaw ?? _raw);
    ActivityEditForm? form;
    if (raw != null) {
      form = activityEditFormFromDetail(
        raw,
        tab: volunteer ? ActivityTab.volunteer : ActivityTab.sports,
        coverUrl: jsonText(raw['activityAvatarUrl']).isNotEmpty
            ? jsonText(raw['activityAvatarUrl'])
            : jsonText(raw['activityAvatarImg']),
      );
    }
    final String schoolId = adminSchoolId(ref);
    final AdminCommonApi commonApi = ref.read(adminCommonApiProvider);
    return CreateActivityFormPage(
      kind: volunteer
          ? ActivityCreateKind.volunteer
          : ActivityCreateKind.cultural,
      editActivityId: widget.editActivityId,
      initialSnapshot: form?.snapshot,
      initialProcessId: form?.processId ?? '',
      initialCover: form?.cover,
      initialAttachments: form?.attachments ?? const <OSSFileInfo>[],
      editRaw: _editing ? raw : null,
      limitedEdit: _editing && jsonInt(raw?['status']) != 1,
      adminMode: true,
      loadTeams: () async {
        final List<AdminTeamOption> teams = await commonApi.fetchTeams();
        return <ActivityTeamOption>[
          for (final AdminTeamOption team in teams)
            ActivityTeamOption(
              teamId: team.teamId,
              teamName: team.teamName,
              avatar: team.avatar,
            ),
        ];
      },
      loadDepts: () async {
        final List<AdminDeptOption> depts = await commonApi.fetchDepts(
          schoolId,
        );
        return <ActivityDeptOption>[
          for (final AdminDeptOption dept in depts)
            ActivityDeptOption(
              deptId: dept.deptId,
              deptName: dept.deptName,
              avatar: dept.avatar,
            ),
        ];
      },
      pickAdmin: (BuildContext pickerContext) async {
        final AdminUserOption? user = await showAdminUserPicker(
          pickerContext,
          title: '选择活动管理员',
          schoolId: schoolId,
        );
        if (user == null) return null;
        AdminUserOption profile = user;
        if (user.phone.isEmpty) {
          final AdminUserOption? detail = await commonApi.fetchUserDetail(
            user.userId,
          );
          if (detail != null) profile = detail;
        }
        return ActivityUserCandidate(
          userId: profile.userId,
          nickName: profile.nickName,
          userName: profile.userName,
          phone: profile.phone,
        );
      },
    );
  }
}
