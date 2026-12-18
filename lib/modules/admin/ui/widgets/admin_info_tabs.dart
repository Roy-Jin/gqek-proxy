import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/app_states.dart';
import '../../../../core/ui/widgets/attachment_preview.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../core/utils/json_read.dart';
import '../../../activity/domain/activity_models.dart';
import '../../data/admin_activity_api.dart';
import '../../data/admin_common_api.dart';
import '../../domain/admin_dicts.dart';
import '../../domain/admin_models.dart';

class AdminBasicInfoTab extends ConsumerStatefulWidget {
  const AdminBasicInfoTab({
    super.key,
    required this.raw,
    this.embedded = false,
  });

  final Map<String, dynamic> raw;
  final bool embedded;

  @override
  ConsumerState<AdminBasicInfoTab> createState() => _AdminBasicInfoTabState();
}

class _AdminBasicInfoTabState extends ConsumerState<AdminBasicInfoTab> {
  List<String> _attachmentNames = const <String>[];

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAttachments());
  }

  Future<void> _loadAttachments() async {
    final List<String> ids = jsonText(widget.raw['activityAttach'])
        .split(',')
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
    if (ids.isEmpty) return;
    try {
      final ApiResult response = await _api.listOssByIds(ids);
      if (response.code != 200) return;
      final List<String> names = adminList(response)
          .map((Map<String, dynamic> item) {
            final String name = jsonText(item['name']);
            return name.isNotEmpty
                ? name
                : jsonText(item['originalName']).isNotEmpty
                ? jsonText(item['originalName'])
                : jsonText(item['ossId']);
          })
          .where((String item) => item.isNotEmpty)
          .toList(growable: false);
      if (mounted) setState(() => _attachmentNames = names);
    } catch (_) {
      // Fall back to showing the raw attachment ids.
    }
  }

  String _joinList(Object? value) {
    if (value is List) {
      return value
          .map((Object? item) => jsonText(item))
          .where((String item) => item.isNotEmpty)
          .join('、');
    }
    return jsonText(value);
  }

  String _dictLabel(
    List<AdminDictItem> items,
    String value, {
    String? fallback,
  }) {
    if (value.trim().isEmpty) return '';
    return adminDictLabel(items, value, fallback);
  }

  List<({String label, String value})> _fields({
    required List<AdminDictItem> signUpAuditDict,
    required List<AdminDictItem> limitSexDict,
    required List<AdminDictItem> taskFlagDict,
    required List<AdminDictItem> checkinFlagDict,
    required List<AdminDictItem> checkinTypeDict,
    required List<AdminDictItem> gradeDict,
  }) {
    final Map<String, dynamic> raw = widget.raw;
    final Map<String, dynamic>? limit = jsonMap(raw['activitiyLimitInfoVo']);
    final List<String> undertakings =
        jsonMapList(raw['activitiyInfoUndertakeLists'])
            .map((Map<String, dynamic> item) => jsonText(item['undertakeName']))
            .where((String item) => item.isNotEmpty)
            .toList(growable: false);
    final List<String> teachers =
        jsonMapList(
              raw['activitiyTeacherVoList'] ?? raw['activitiyTeacherBoList'],
            )
            .map((Map<String, dynamic> item) {
              final String name = jsonText(item['teacherName']);
              final String time = jsonText(item['instructTime']);
              final String label = jsonText(item['instructLabel']);
              if (name.isEmpty) return '';
              return <String>[
                name,
                if (time.isNotEmpty) '$time 学时',
                if (label.isNotEmpty) label,
              ].join(' · ');
            })
            .where((String item) => item.isNotEmpty)
            .toList(growable: false);
    final String host = jsonText(raw['provinceFlag']) == '1'
        ? '省团委'
        : jsonText(raw['maintainerName']);
    final String undertake = jsonText(raw['provinceFlag']) == '1'
        ? '省团委'
        : undertakings.isNotEmpty
        ? undertakings.join('、')
        : jsonText(raw['undertakeName']);
    final String checkinFlag = jsonText(raw['checkinFlag']);
    final String checkinType = jsonText(raw['checkinType']);
    final bool volunteer = jsonText(raw['activityType']) == '2';
    final List<String> attachmentNames = _attachmentNames.isNotEmpty
        ? _attachmentNames
        : jsonText(raw['activityAttach'])
              .split(',')
              .map((String item) => item.trim())
              .where((String item) => item.isNotEmpty)
              .toList(growable: false);
    String gradeLabel(Object? value) {
      if (value is List) {
        return value
            .map((Object? item) {
              final String text = jsonText(item);
              return _dictLabel(gradeDict, text, fallback: text);
            })
            .where((String item) => item.isNotEmpty)
            .join('、');
      }
      final String text = jsonText(value);
      if (text.isEmpty) return '';
      return text
          .split(',')
          .map(
            (String item) =>
                _dictLabel(gradeDict, item.trim(), fallback: item.trim()),
          )
          .join('、');
    }

    return <({String label, String value})>[
          (label: '活动类型', value: volunteer ? '志愿活动' : '文体活动'),
          (
            label: '活动状态',
            value: ActivityStatus.labelOf(
              jsonText(raw['status']).isEmpty
                  ? 0
                  : int.tryParse(jsonText(raw['status'])) ?? 0,
            ),
          ),
          (label: '创建人', value: jsonText(raw['createByName'])),
          (label: '创建时间', value: jsonText(raw['createTime'])),
          (label: '活动分类', value: jsonText(raw['activityClassifyName'])),
          (label: '所属流程', value: jsonText(raw['processName'])),
          if (host.isNotEmpty) (label: '主办单位', value: host),
          if (undertake.isNotEmpty) (label: '承办单位', value: undertake),
          (label: '活动地点', value: jsonText(raw['activityLocation'])),
          (
            label: '活动时间',
            value:
                '${jsonText(raw['activityStartTime'])} ~ ${jsonText(raw['activityEndTime'])}',
          ),
          (
            label: '报名时间',
            value:
                '${jsonText(raw['registerStartTime'])} ~ ${jsonText(raw['registerEndTime'])}',
          ),
          (
            label: volunteer ? '活动时长' : '学时',
            value: volunteer
                ? jsonText(raw['serviceTime'])
                : jsonText(raw['attendTime']),
          ),
          (label: '活动管理员', value: jsonText(raw['studentName'])),
          (label: '管理员电话', value: jsonText(raw['studentPhone'])),
          if (volunteer && jsonText(raw['leaderName']).isNotEmpty)
            (label: '队长', value: jsonText(raw['leaderName'])),
          (label: '已参与人数', value: jsonText(raw['memberNum'])),
          (label: '限制人数', value: jsonText(limit?['limitPeople'])),
          (
            label: '报名是否审核',
            value: _dictLabel(
              signUpAuditDict,
              jsonText(limit?['signUpAudit']),
              fallback: jsonText(limit?['signUpAudit']) == '0' ? '否' : '是',
            ),
          ),
          if (gradeLabel(limit?['limitGrade']).isNotEmpty)
            (label: '限制年级', value: gradeLabel(limit?['limitGrade'])),
          if (_joinList(limit?['limitSchool']).isNotEmpty)
            (label: '限制学校', value: _joinList(limit?['limitSchool'])),
          if (_joinList(limit?['limitDepartment']).isNotEmpty)
            (label: '限制院系', value: _joinList(limit?['limitDepartment'])),
          if (_joinList(limit?['limitOrganization']).isNotEmpty)
            (label: '限制组织', value: _joinList(limit?['limitOrganization'])),
          if (jsonText(limit?['limitSex']).isNotEmpty)
            (
              label: '限制性别',
              value: _dictLabel(limitSexDict, jsonText(limit?['limitSex'])),
            ),
          if (jsonText(limit?['limitIntegrity']).isNotEmpty)
            (label: '诚信值要求', value: jsonText(limit?['limitIntegrity'])),
          if (teachers.isNotEmpty) (label: '指导老师', value: teachers.join('；')),
          if (jsonText(raw['taskFlag']).isNotEmpty)
            (
              label: '考核方式',
              value: _dictLabel(taskFlagDict, jsonText(raw['taskFlag'])),
            ),
          if (checkinFlag.isNotEmpty)
            (label: '是否需要签到', value: _dictLabel(checkinFlagDict, checkinFlag)),
          if (checkinFlag != '0' && checkinType.isNotEmpty)
            (label: '签到方式', value: _dictLabel(checkinTypeDict, checkinType)),
          if (jsonText(raw['signAdd']).isNotEmpty)
            (label: '打卡地点', value: jsonText(raw['signAdd'])),
          if (jsonText(raw['signRadius']).isNotEmpty)
            (label: '打卡范围', value: jsonText(raw['signRadius'])),
          if (jsonText(raw['signLatitude']).isNotEmpty)
            (
              label: '打卡坐标',
              value:
                  '${jsonText(raw['signLatitude'])}, ${jsonText(raw['signLongitude'])}',
            ),
          (label: '活动简介', value: jsonText(raw['activityMsg'])),
          if (attachmentNames.isNotEmpty)
            (label: '活动附件', value: attachmentNames.join('、')),
          if (jsonText(raw['qrId']).isNotEmpty)
            (label: '二维码 ID', value: jsonText(raw['qrId'])),
        ]
        .where(
          (({String label, String value}) item) => item.value.trim().isNotEmpty,
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminDictItem> signUpAuditDict = AdminDicts.signUpAudit;
    final List<AdminDictItem> limitSexDict = AdminDicts.limitSex;
    final List<AdminDictItem> taskFlagDict = AdminDicts.taskFlag;
    final List<AdminDictItem> checkinFlagDict = AdminDicts.checkinFlag;
    final List<AdminDictItem> checkinTypeDict = AdminDicts.checkinType;
    final List<AdminDictItem> gradeDict =
        ref.watch(adminDictProvider('grade_type')).value ??
        const <AdminDictItem>[];
    final List<({String label, String value})> fields = _fields(
      signUpAuditDict: signUpAuditDict,
      limitSexDict: limitSexDict,
      taskFlagDict: taskFlagDict,
      checkinFlagDict: checkinFlagDict,
      checkinTypeDict: checkinTypeDict,
      gradeDict: gradeDict,
    );
    return ListView(
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 8, 16, widget.embedded ? 4 : 28),
      children: <Widget>[
        AppSection(
          title: widget.embedded ? null : '基本信息',
          icon: widget.embedded
              ? null
              : const GlyphIcon(AppGlyphs.info, size: 16),
          items: <Widget>[
            for (final ({String label, String value}) field in fields)
              AppListRow(
                title: field.label,
                subtitle: field.value,
                alwaysShowSubtitle: true,
              ),
          ],
        ),
      ],
    );
  }
}

/// 审核轨迹：独立入口，按历史/普通活动分别拉取对应节点的审核记录。
class AdminTrajectoryTab extends ConsumerStatefulWidget {
  const AdminTrajectoryTab({
    super.key,
    required this.raw,
    required this.historyFlag,
    this.embedded = false,
  });

  final Map<String, dynamic> raw;
  final bool historyFlag;
  final bool embedded;

  @override
  ConsumerState<AdminTrajectoryTab> createState() => _AdminTrajectoryTabState();
}

class _AdminTrajectoryTabState extends ConsumerState<AdminTrajectoryTab> {
  List<AdminTrajectoryRow> _trajectories = const <AdminTrajectoryRow>[];
  bool _loading = true;

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final String activityId = jsonText(widget.raw['activityId']);
    final List<AdminTrajectoryRow> result = <AdminTrajectoryRow>[];
    try {
      final List<({String id, int type})> requests =
          <({String id, int type})>[];
      if (widget.historyFlag) {
        final String examineId = jsonText(widget.raw['toExamineId']);
        if (examineId.isNotEmpty) {
          requests.add((id: examineId, type: 19));
        }
      } else if (activityId.isNotEmpty) {
        requests.add((id: activityId, type: 0));
        requests.add((id: activityId, type: 8));
      }
      for (final ({String id, int type}) request in requests) {
        try {
          final ApiResult response = await _api.processTrajectory(
            activityId: request.id,
            type: request.type,
          );
          if (response.code != 200) continue;
          final Map<String, dynamic>? payload = adminPayloadMap(response);
          final Object? list = payload?['businessAuditTrajectoryList'];
          if (list is List) {
            result.addAll(jsonMapList(list).map(AdminTrajectoryRow.fromJson));
          } else {
            result.addAll(adminList(response).map(AdminTrajectoryRow.fromJson));
          }
        } catch (_) {
          // Skip a failed type and keep the other trajectory.
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _trajectories = result;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminDictItem> nodeStatus =
        ref.watch(adminDictProvider('node_status')).value ??
        const <AdminDictItem>[];
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (_trajectories.isEmpty) {
      return const AppStateView(
        icon: GlyphIcon(AppGlyphs.clock, size: 30),
        title: '暂无审核轨迹',
      );
    }
    return ListView(
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 8, 16, widget.embedded ? 4 : 28),
      children: <Widget>[
        AppSection(
          title: widget.embedded ? null : '审核轨迹',
          icon: widget.embedded
              ? null
              : const GlyphIcon(AppGlyphs.clock, size: 16),
          items: <Widget>[
            for (final AdminTrajectoryRow row in _trajectories)
              AppListRow(
                title:
                    '${adminDictLabel(nodeStatus, row.auditResult)}'
                    '${row.auditUserNameList.isEmpty ? '' : ' · ${row.auditUserNameList.join('、')}'}',
                subtitle: <String>[
                  if (row.auditTime.isNotEmpty) row.auditTime,
                  if (row.auditOption.isNotEmpty) row.auditOption,
                ].join('\n'),
                alwaysShowSubtitle:
                    row.auditTime.isNotEmpty || row.auditOption.isNotEmpty,
                leading: AppIconBadge(
                  icon: GlyphIcon(
                    row.auditResult == '1' ? AppGlyphs.check : AppGlyphs.clock,
                    size: 18,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class AdminFinishReportTab extends ConsumerStatefulWidget {
  const AdminFinishReportTab({
    super.key,
    required this.activityId,
    this.embedded = false,
  });

  final String activityId;
  final bool embedded;

  @override
  ConsumerState<AdminFinishReportTab> createState() =>
      _AdminFinishReportTabState();
}

class _AdminFinishReportTabState extends ConsumerState<AdminFinishReportTab> {
  Map<String, dynamic>? _report;
  List<Map<String, dynamic>> _ossFiles = const <Map<String, dynamic>>[];
  bool _loading = true;
  String _error = '';

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final ApiResult response = await _api.finishReport(widget.activityId);
      response.ensureSuccess();
      final Map<String, dynamic>? data = adminPayloadMap(response);
      List<Map<String, dynamic>> files = const <Map<String, dynamic>>[];
      final String attachment = jsonText(data?['reportAttchment']);
      if (attachment.isNotEmpty) {
        try {
          final List<String> ids = attachment
              .split(',')
              .map((String item) => item.trim())
              .where((String item) => item.isNotEmpty)
              .toList(growable: false);
          final ApiResult ossResult = await _api.listOssByIds(ids);
          if (ossResult.code == 200) {
            files = adminList(ossResult);
          }
        } catch (_) {
          // Fall back to showing the raw attachment ids.
        }
      }
      if (!mounted) return;
      setState(() {
        _report = data;
        _ossFiles = files;
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (_error.isNotEmpty) {
      final Widget error = AppErrorState(message: _error, onRetry: _load);
      return widget.embedded ? error : SingleChildScrollView(child: error);
    }
    final Map<String, dynamic>? report = _report;
    if (report == null || report.isEmpty) {
      return const AppStateView(
        icon: GlyphIcon(AppGlyphs.requests, size: 30),
        title: '暂无完结报告',
      );
    }
    final String attachment = jsonText(report['reportAttchment']);
    return ListView(
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 8, 16, widget.embedded ? 4 : 28),
      children: <Widget>[
        AppSection(
          title: '完结报告',
          icon: const GlyphIcon(AppGlyphs.requests, size: 16),
          items: <Widget>[
            AppListRow(
              title: '活动经费',
              subtitle: jsonText(report['fund']).isEmpty
                  ? '—'
                  : '${jsonText(report['fund'])} 元',
              alwaysShowSubtitle: true,
            ),
            AppListRow(
              title: '报告内容',
              subtitle: jsonText(report['reportContent']).isEmpty
                  ? '—'
                  : jsonText(report['reportContent']),
              alwaysShowSubtitle: true,
            ),
            AppListRow(
              title: '提交时间',
              subtitle: jsonText(report['createTime']).isEmpty
                  ? '—'
                  : jsonText(report['createTime']),
              alwaysShowSubtitle: true,
            ),
          ],
        ),
        if (_ossFiles.isNotEmpty)
          AppSection(
            title: '报告附件',
            icon: const GlyphIcon(AppGlyphs.importFile, size: 16),
            items: <Widget>[
              for (final Map<String, dynamic> file in _ossFiles)
                _attachmentRow(file),
            ],
          )
        else if (attachment.isNotEmpty)
          AppSection(
            title: '报告附件',
            icon: const GlyphIcon(AppGlyphs.importFile, size: 16),
            items: <Widget>[
              AppListRow(
                title: '附件 ID',
                subtitle: attachment,
                alwaysShowSubtitle: true,
              ),
            ],
          ),
      ],
    );
  }

  Widget _attachmentRow(Map<String, dynamic> file) {
    final String name = jsonText(file['name']);
    final String url = jsonText(file['url']);
    return AppListRow(
      title: name.isEmpty ? '附件' : name,
      subtitle: url,
      alwaysShowSubtitle: true,
      leading: const AppIconBadge(icon: GlyphIcon(AppGlyphs.importFile)),
      trailing: const GlyphIcon(AppGlyphs.eye, size: 18),
      onTap: url.isEmpty
          ? null
          : () => showAttachmentPreview(context, url: url, name: name),
    );
  }
}
