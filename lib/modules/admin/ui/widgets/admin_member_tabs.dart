import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/toast_service.dart';
import '../../../../core/ui/widgets/app_states.dart';
import '../../../../core/ui/widgets/team_avatar.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../core/utils/json_read.dart';
import '../../data/admin_activity_api.dart';
import '../../data/admin_common_api.dart';
import '../../domain/admin_dicts.dart';
import '../../domain/admin_models.dart';
import 'admin_widgets.dart';

class AdminMembersTab extends ConsumerStatefulWidget {
  const AdminMembersTab({
    super.key,
    required this.volunteer,
    required this.activityId,
    required this.status,
    required this.historyFlag,
    required this.schoolId,
    required this.currentUserId,
    required this.schoolAdministrator,
    this.embedded = false,
  });

  final bool volunteer;
  final String activityId;
  final int status;
  final bool historyFlag;
  final String schoolId;
  final String currentUserId;
  final bool schoolAdministrator;
  final bool embedded;

  @override
  ConsumerState<AdminMembersTab> createState() => _AdminMembersTabState();
}

class _AdminMembersTabState extends ConsumerState<AdminMembersTab> {
  static const int _pageSize = 10;

  final ScrollController _personalScroll = ScrollController();
  final ScrollController _teamScroll = ScrollController();
  final TextEditingController _personalSearch = TextEditingController();
  final TextEditingController _teamSearch = TextEditingController();

  bool _teamMode = false;
  String _personalStatus = '';
  String _teamStatus = '';
  String _personalKeyword = '';
  String _teamKeyword = '';

  List<AdminMemberRow> _members = const <AdminMemberRow>[];
  List<AdminTeamApplicationRow> _teams = const <AdminTeamApplicationRow>[];
  int _pageNum = 1;
  int _total = 0;
  bool _noMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String _error = '';
  int _seq = 0;

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    _teamMode = widget.volunteer;
    _personalScroll.addListener(_onPersonalScroll);
    _teamScroll.addListener(_onTeamScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _personalScroll.dispose();
    _teamScroll.dispose();
    _personalSearch.dispose();
    _teamSearch.dispose();
    super.dispose();
  }

  void _onPersonalScroll() {
    if (_personalScroll.hasClients &&
        _personalScroll.position.extentAfter < 240) {
      _loadMore();
    }
  }

  void _onTeamScroll() {
    if (_teamScroll.hasClients && _teamScroll.position.extentAfter < 240) {
      _loadMore();
    }
  }

  Future<void> _reload({bool silent = false}) async {
    final int seq = ++_seq;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final ApiResult response;
      if (_teamMode) {
        response = await _api.listTeamMembers(
          activityId: widget.activityId,
          pageNum: 1,
          pageSize: _pageSize,
          status: _teamStatus,
          studentName: _teamKeyword,
        );
      } else {
        response = await _api.listMembers(
          activityId: widget.activityId,
          pageNum: 1,
          pageSize: _pageSize,
          status: _personalStatus,
          studentName: _personalKeyword,
        );
      }
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      setState(() {
        if (_teamMode) {
          _teams = adminList(
            response,
          ).map(AdminTeamApplicationRow.fromJson).toList(growable: false);
          _members = const <AdminMemberRow>[];
        } else {
          _members = adminList(
            response,
          ).map(AdminMemberRow.fromJson).toList(growable: false);
          _teams = const <AdminTeamApplicationRow>[];
        }
        _total = adminTotal(response);
        _pageNum = 1;
        _noMore = (_teamMode ? _teams.length : _members.length) < _pageSize;
        _error = '';
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      if (_error.isEmpty && !silent) {
        setState(() => _error = errorMessage(error));
      } else {
        ToastService.error(errorMessage(error));
      }
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _noMore) return;
    final int seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final int nextPage = _pageNum + 1;
      final ApiResult response;
      if (_teamMode) {
        response = await _api.listTeamMembers(
          activityId: widget.activityId,
          pageNum: nextPage,
          pageSize: _pageSize,
          status: _teamStatus,
          studentName: _teamKeyword,
        );
      } else {
        response = await _api.listMembers(
          activityId: widget.activityId,
          pageNum: nextPage,
          pageSize: _pageSize,
          status: _personalStatus,
          studentName: _personalKeyword,
        );
      }
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      setState(() {
        if (_teamMode) {
          final List<AdminTeamApplicationRow> more = adminList(
            response,
          ).map(AdminTeamApplicationRow.fromJson).toList(growable: false);
          _teams = <AdminTeamApplicationRow>[..._teams, ...more];
          _noMore = more.length < _pageSize;
        } else {
          final List<AdminMemberRow> more = adminList(
            response,
          ).map(AdminMemberRow.fromJson).toList(growable: false);
          _members = <AdminMemberRow>[..._members, ...more];
          _noMore = more.length < _pageSize;
        }
        _pageNum = nextPage;
      });
    } catch (error) {
      if (mounted) ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _filterStatus({required bool team}) async {
    List<AdminDictItem> dict = const <AdminDictItem>[];
    try {
      dict = await ref.read(adminDictProvider('activity_sign_status').future);
    } catch (_) {
      // The status picker stays empty when the dictionary fails.
    }
    if (!mounted) return;
    final List<AdminDictItem> items = <AdminDictItem>[
      const AdminDictItem(value: '', label: '全部'),
      ...(team
          ? dict
          : dict
                .where((AdminDictItem item) => item.value != '1')
                .toList(growable: false)),
    ];
    final AdminDictItem? picked = await showAdminChoice<AdminDictItem>(
      context,
      title: '筛选报名状态',
      items: items,
      labelOf: (AdminDictItem item) => item.label,
      selected: items.firstWhere(
        (AdminDictItem item) =>
            item.value == (team ? _teamStatus : _personalStatus),
        orElse: () => items.first,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (team) {
        _teamStatus = picked.value;
      } else {
        _personalStatus = picked.value;
      }
    });
    _reload();
  }

  Future<void> _addMember() async {
    final AdminUserOption? user = await showAdminUserPicker(
      context,
      title: '补录人员',
      userType: '1',
      schoolId: widget.schoolId,
    );
    if (user == null || !mounted) return;
    final String? score = await showAdminInputDialog(
      context,
      title: '补录人员',
      message: '${user.displayName}，可填写附加学时（可留空）',
      hint: '附加学时',
      confirmText: '确认补录',
    );
    if (score == null || !mounted) return;
    try {
      final ApiResult result = await _api.addMember(
        activityId: widget.activityId,
        userId: user.userId,
        addScore: score,
      );
      result.ensureSuccess();
      ToastService.success('补录成功');
      await _reload(silent: true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  void _submitSearch() {
    if (_teamMode) {
      _teamKeyword = _teamSearch.text.trim();
    } else {
      _personalKeyword = _personalSearch.text.trim();
    }
    _reload();
  }

  Future<void> _deleteAllHistory() async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '清空成员',
      message: '确定删除本活动全部历史成员吗？已确认的学时会一并扣除，操作不可恢复。',
      confirmText: '全部删除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final ApiResult result = await _api.deleteAllMembersAndDeduct(
        widget.activityId,
      );
      result.ensureSuccess();
      ToastService.success('已清空成员');
      await _reload(silent: true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _deleteTeamMember(
    AdminTeamApplicationRow team,
    AdminTeamMemberRow member,
  ) async {
    final String studentId = member.studentId.isNotEmpty
        ? member.studentId
        : member.memberUserId;
    if (studentId.isEmpty) return;
    try {
      final ApiResult result = await _api.deleteTeamStudents(
        teamId: team.teamId,
        activityId: widget.activityId,
        studentIds: <String>[studentId],
      );
      result.ensureSuccess();
      ToastService.success('已移除团队成员');
      await _reload(silent: true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _openMemberActions(AdminMemberRow row) async {
    final bool canDelete = widget.historyFlag && widget.status == 10
        ? true
        : row.status < 10 && row.studentIdentity != 1;
    final String? picked = await showAdminActionSheet(
      context,
      title: row.displayName.isEmpty ? '成员操作' : row.displayName,
      actions: <AdminAction>[
        const AdminAction(
          label: '查看成员信息',
          value: 'info',
          icon: GlyphIcon(AppGlyphs.profiles, size: 18),
        ),
        if (widget.historyFlag && widget.status == 10)
          const AdminAction(
            label: '修改学时',
            value: 'score',
            icon: GlyphIcon(AppGlyphs.edit, size: 18),
          ),
        if (canDelete)
          const AdminAction(
            label: '删除成员',
            value: 'delete',
            icon: GlyphIcon(AppGlyphs.delete, size: 18),
            danger: true,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'info') {
      await showAppSheet<void>(
        context,
        builder: (BuildContext sheetContext) => AppSheetBody(
          title: row.displayName,
          children: <Widget>[
            AppSection(
              items: <Widget>[
                AdminValueRow(title: '学号', value: row.studentNo),
                AdminValueRow(title: '学院', value: row.collegeName),
                AdminValueRow(title: '状态', value: '${row.status}'),
                AdminValueRow(title: '数据来源', value: row.dataSource),
                AdminValueRow(title: '学时', value: row.schoolScore),
                AdminValueRow(title: '成员 ID', value: row.memberId),
              ],
            ),
          ],
        ),
      );
    } else if (picked == 'score') {
      final String? score = await showAdminInputDialog(
        context,
        title: '修改学时',
        initial: row.schoolScore,
        hint: '学时',
        confirmText: '保存',
      );
      if (score == null || !mounted) return;
      try {
        final ApiResult result = await _api.updateMemberCredits(
          activityId: widget.activityId,
          userId: row.studentId,
          schoolScore: score,
        );
        result.ensureSuccess();
        ToastService.success('学时已更新');
        await _reload(silent: true);
      } catch (error) {
        ToastService.error(errorMessage(error));
      }
    } else if (picked == 'delete') {
      await _deleteMember(row);
    }
  }

  Future<void> _deleteMember(AdminMemberRow row) async {
    try {
      if (widget.historyFlag && widget.status == 10) {
        final bool confirmed = await showAppConfirm(
          context,
          title: '删除成员',
          message: '确定删除 ${row.displayName} 吗？已确认的学时会一并扣除。',
          confirmText: '删除',
          danger: true,
        );
        if (!confirmed || !mounted) return;
        final ApiResult result = await _api.deleteMembersAndDeduct(
          activityId: widget.activityId,
          memberIds: <String>[row.memberId],
        );
        result.ensureSuccess();
      } else {
        final String? amount = await showAdminInputDialog(
          context,
          title: '删除成员',
          message: '确定删除 ${row.displayName} 吗？可填写扣除的诚信值（可留空）',
          hint: '扣除诚信值',
          confirmText: '删除',
        );
        if (amount == null || !mounted) return;
        final ApiResult result = await _api.deleteMember(
          studentId: row.studentId,
          activityId: widget.activityId,
          amount: amount,
        );
        result.ensureSuccess();
      }
      ToastService.success('成员已删除');
      await _reload(silent: true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _openTeamActions(AdminTeamApplicationRow row) async {
    final String? picked = await showAdminActionSheet(
      context,
      title: row.teamName.isEmpty ? '团队操作' : row.teamName,
      actions: const <AdminAction>[
        AdminAction(
          label: '查看团队成员',
          value: 'members',
          icon: GlyphIcon(AppGlyphs.profiles, size: 18),
        ),
        AdminAction(
          label: '删除团队报名',
          value: 'delete',
          icon: GlyphIcon(AppGlyphs.delete, size: 18),
          danger: true,
        ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'members') {
      await _showTeamMembers(row);
    } else if (picked == 'delete') {
      final bool confirmed = await showAppConfirm(
        context,
        title: '删除团队报名',
        message: '确定删除「${row.teamName}」的报名吗？',
        confirmText: '删除',
        danger: true,
      );
      if (!confirmed || !mounted) return;
      try {
        final ApiResult result = await _api.deleteTeamApplication(
          activityId: widget.activityId,
          teamId: row.teamId,
        );
        result.ensureSuccess();
        ToastService.success('已删除团队报名');
        await _reload(silent: true);
      } catch (error) {
        ToastService.error(errorMessage(error));
      }
    }
  }

  Future<void> _showTeamMembers(AdminTeamApplicationRow row) async {
    final List<AdminTeamMemberRow> members;
    try {
      final ApiResult result = await _api.listTeamMemberDetail(
        teamId: row.teamId,
        activityId: widget.activityId,
      );
      result.ensureSuccess();
      members = adminList(result).map(AdminTeamMemberRow.fromJson).toList();
    } catch (error) {
      ToastService.error(errorMessage(error));
      return;
    }
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      builder: (BuildContext sheetContext) => AppSheetBody(
        title: row.teamName.isEmpty ? '团队成员' : row.teamName,
        description: '共 ${members.length} 人',
        children: <Widget>[
          AppSection(
            items: <Widget>[
              for (final AdminTeamMemberRow member in members)
                AppListRow(
                  title: member.memberUserName.isEmpty
                      ? member.memberUserId
                      : member.memberUserName,
                  subtitle:
                      '${member.memberName}${member.phone.isEmpty ? '' : ' · ${member.phone}'}',
                  alwaysShowSubtitle: true,
                  leading: TeamAvatar(
                    avatarUrl: '',
                    teamName: member.memberUserName,
                    size: 36,
                  ),
                  trailing: member.memberFlag == 1
                      ? AppPill(
                          label: '队长',
                          background: ColorScheme.of(
                            sheetContext,
                          ).primaryContainer,
                          foreground: ColorScheme.of(
                            sheetContext,
                          ).onPrimaryContainer,
                        )
                      : IconButton(
                          tooltip: '移除成员',
                          icon: const GlyphIcon(AppGlyphs.delete, size: 18),
                          onPressed: () async {
                            final bool confirmed = await showAppConfirm(
                              sheetContext,
                              title: '移除团队成员',
                              message:
                                  '确定将 ${member.memberUserName.isEmpty ? member.memberName : member.memberUserName} 移出团队吗？',
                              confirmText: '移除',
                              danger: true,
                            );
                            if (!confirmed || !mounted) return;
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                            await _deleteTeamMember(row, member);
                          },
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _signStatusLabel(List<AdminDictItem> dict, String value) {
    return adminDictLabel(dict, value);
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminDictItem> statusDict =
        ref.watch(adminDictProvider('activity_sign_status')).value ??
        const <AdminDictItem>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.embedded
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: <Widget>[
        if (!widget.volunteer)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SegmentedControl<bool>(
              segments: const <(bool, String)>[(false, '个人报名'), (true, '团队报名')],
              value: _teamMode,
              onChanged: (bool value) {
                if (value == _teamMode) return;
                setState(() {
                  _teamMode = value;
                  _loading = true;
                });
                _reload();
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SearchField(
                  controller: _teamMode ? _teamSearch : _personalSearch,
                  hintText: _teamMode ? '搜索团队名称' : '搜索学生姓名',
                  fill: ColorScheme.of(context).surfaceContainerHigh,
                  height: 40,
                  onSubmitted: _submitSearch,
                ),
              ),
              IconButton(
                tooltip: '筛选状态',
                onPressed: () => _filterStatus(team: _teamMode),
                icon: const GlyphIcon(AppGlyphs.filter, size: 20),
              ),
              if (!_teamMode)
                IconButton(
                  tooltip: '补录人员',
                  onPressed: _addMember,
                  icon: const GlyphIcon(AppGlyphs.add, size: 22),
                ),
              if (widget.historyFlag && widget.status == 10)
                IconButton(
                  tooltip: '清空成员',
                  onPressed: _deleteAllHistory,
                  icon: const GlyphIcon(AppGlyphs.delete, size: 20),
                ),
            ],
          ),
        ),
        Flexible(child: _buildBody(statusDict)),
      ],
    );
  }

  Widget _buildBody(List<AdminDictItem> statusDict) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (_error.isNotEmpty) {
      final Widget error = AppErrorState(message: _error, onRetry: _reload);
      return widget.embedded ? error : SingleChildScrollView(child: error);
    }
    if (_teamMode) {
      if (_teams.isEmpty) {
        return const AppStateView(
          icon: GlyphIcon(AppGlyphs.profiles, size: 30),
          title: '暂无团队报名',
        );
      }
      return ListView.separated(
        controller: _teamScroll,
        shrinkWrap: widget.embedded,
        physics:
            widget.embedded ? const ClampingScrollPhysics() : null,
        padding: EdgeInsets.fromLTRB(16, 6, 16, widget.embedded ? 4 : 24),
        itemCount: _teams.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (BuildContext context, int index) {
          if (index == _teams.length) return _footer();
          final AdminTeamApplicationRow row = _teams[index];
          return AppCard(
            padding: const EdgeInsets.all(14),
            onTap: () => _openTeamActions(row),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        row.teamName.isEmpty ? '未命名团队' : row.teamName,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AppPill(
                      label: _signStatusLabel(statusDict, '${row.status}'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '队长：${row.teamCreationName} · 学号：${row.teamUserNo} · 人数：${row.teamNum}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ColorScheme.of(context).onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
    if (_members.isEmpty) {
      return const AppStateView(
        icon: GlyphIcon(AppGlyphs.profiles, size: 30),
        title: '暂无报名成员',
      );
    }
    return ListView.separated(
      controller: _personalScroll,
      shrinkWrap: widget.embedded,
      physics:
          widget.embedded ? const ClampingScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 6, 16, widget.embedded ? 4 : 24),
      itemCount: _members.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (BuildContext context, int index) {
        if (index == _members.length) return _footer();
        final AdminMemberRow row = _members[index];
        return AppCard(
          padding: const EdgeInsets.all(14),
          onTap: () => _openMemberActions(row),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            row.displayName.isEmpty ? '未命名成员' : row.displayName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AppPill(
                          label: _signStatusLabel(statusDict, '${row.status}'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${row.studentNo}${row.collegeName.isEmpty ? '' : ' · ${row.collegeName}'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: ColorScheme.of(context).onSurfaceVariant,
                      ),
                    ),
                    if (widget.historyFlag || row.schoolScore.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '学时：${row.schoolScore.isEmpty ? '—' : row.schoolScore}${row.dataSource.isEmpty ? '' : ' · 来源：${row.dataSource}'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: ColorScheme.of(context).onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (_noMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: Text(
            '共 $_total 条 · 没有更多了',
            style: TextStyle(
              fontSize: 12,
              color: ColorScheme.of(context).onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class AdminPerformanceTab extends ConsumerStatefulWidget {
  const AdminPerformanceTab({
    super.key,
    required this.activityId,
    required this.schoolId,
    required this.activityStatus,
    required this.scoreFlag,
    required this.historyFlag,
    required this.onChanged,
    this.embedded = false,
  });

  final String activityId;
  final String schoolId;
  final int activityStatus;
  final String scoreFlag;
  final bool historyFlag;
  final Future<void> Function() onChanged;
  final bool embedded;

  @override
  ConsumerState<AdminPerformanceTab> createState() =>
      _AdminPerformanceTabState();
}

class _AdminPerformanceTabState extends ConsumerState<AdminPerformanceTab> {
  static const int _pageSize = 10;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  List<AdminMemberRow> _rows = const <AdminMemberRow>[];
  int _pageNum = 1;
  int _total = 0;
  bool _noMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String _error = '';
  String _signFlag = '';
  String _studentIdentity = '';
  String _jobFlag = '';
  String _userName = '';
  bool _selecting = false;
  final Set<String> _selectedStudentIds = <String>{};
  int _seq = 0;
  String _fullTimeSum = '';
  String _absenceSum = '';

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 240) {
        _loadMore();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadSignInfo() async {
    try {
      final ApiResult result = await _api.signInfo(widget.activityId);
      if (result.code != 200) return;
      final Map<String, dynamic>? data = adminPayloadMap(result);
      if (!mounted || data == null) return;
      setState(() {
        _fullTimeSum = jsonText(data['fullTimeSum']);
        _absenceSum = jsonText(data['absenceSum']);
      });
    } catch (_) {
      // Summary stays hidden when the endpoint fails.
    }
  }

  Future<void> _reload() async {
    final int seq = ++_seq;
    setState(() {
      _loading = true;
      _error = '';
    });
    unawaited(_loadSignInfo());
    try {
      final ApiResult response = await _api.performanceList(
        activityId: widget.activityId,
        schoolId: widget.schoolId,
        pageNum: 1,
        pageSize: _pageSize,
        signFlag: _signFlag,
        studentIdentity: _studentIdentity,
        jobFlag: _jobFlag,
        userName: _userName,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      final List<AdminMemberRow> rows = adminList(
        response,
      ).map(AdminMemberRow.fromJson).toList(growable: false);
      setState(() {
        _rows = rows;
        _total = adminTotal(response);
        _pageNum = 1;
        _noMore = rows.length < _pageSize;
        _error = '';
        if (_selecting) _selectedStudentIds.clear();
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _noMore) return;
    final int seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final int nextPage = _pageNum + 1;
      final ApiResult response = await _api.performanceList(
        activityId: widget.activityId,
        schoolId: widget.schoolId,
        pageNum: nextPage,
        pageSize: _pageSize,
        signFlag: _signFlag,
        studentIdentity: _studentIdentity,
        jobFlag: _jobFlag,
        userName: _userName,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      final List<AdminMemberRow> more = adminList(
        response,
      ).map(AdminMemberRow.fromJson).toList(growable: false);
      setState(() {
        _rows = <AdminMemberRow>[..._rows, ...more];
        _pageNum = nextPage;
        _noMore = more.length < _pageSize;
      });
    } catch (error) {
      if (mounted) ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _openFilters() async {
    final String? picked = await showAdminActionSheet(
      context,
      title: '筛选成绩列表',
      actions: const <AdminAction>[
        AdminAction(
          label: '签到状态',
          value: 'sign',
          icon: GlyphIcon(AppGlyphs.clock, size: 18),
        ),
        AdminAction(
          label: '成员身份',
          value: 'identity',
          icon: GlyphIcon(AppGlyphs.profiles, size: 18),
        ),
        AdminAction(
          label: '作业状态',
          value: 'job',
          icon: GlyphIcon(AppGlyphs.compose, size: 18),
        ),
        AdminAction(
          label: '清除筛选',
          value: 'clear',
          icon: GlyphIcon(AppGlyphs.filter, size: 18),
        ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'clear') {
      setState(() {
        _signFlag = '';
        _studentIdentity = '';
        _jobFlag = '';
        _userName = '';
        _search.clear();
      });
      _reload();
      return;
    }
    String dictType = '';
    if (picked == 'sign') {
      dictType = 'checkin_record_type';
    } else if (picked == 'identity') {
      dictType = 'activity_member_identity';
    } else if (picked == 'job') {
      dictType = 'task_flag';
    }
    List<AdminDictItem> dict =
        AdminDicts.fixedOf(dictType) ?? const <AdminDictItem>[];
    if (dict.isEmpty) {
      try {
        dict = await ref.read(adminDictProvider(dictType).future);
      } catch (_) {
        // Keep the picker empty when the dictionary fails.
      }
    }
    if (!mounted) return;
    final List<AdminDictItem> filterItems = <AdminDictItem>[
      const AdminDictItem(value: '', label: '全部'),
      ...dict,
    ];
    final String currentValue = picked == 'sign'
        ? _signFlag
        : picked == 'identity'
        ? _studentIdentity
        : _jobFlag;
    final AdminDictItem? item = await showAdminChoice<AdminDictItem>(
      context,
      title: '选择筛选值',
      items: filterItems,
      labelOf: (AdminDictItem entry) => entry.label,
      selected: filterItems.firstWhere(
        (AdminDictItem entry) => entry.value == currentValue,
        orElse: () => filterItems.first,
      ),
    );
    if (item == null || !mounted) return;
    setState(() {
      if (picked == 'sign') _signFlag = item.value;
      if (picked == 'identity') _studentIdentity = item.value;
      if (picked == 'job') _jobFlag = item.value;
    });
    _reload();
  }

  Future<void> _confirmCreditHours() async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '确认学时',
      message: '确定确认本活动所有成员的学时吗？确认后将不能再修改。',
      confirmText: '确认',
    );
    if (!confirmed || !mounted) return;
    try {
      final ApiResult result = await _api.confirmCreditHours(widget.activityId);
      result.ensureSuccess();
      ToastService.success('学时已确认');
      await widget.onChanged();
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  void _submitSearch() {
    _userName = _search.text.trim();
    _reload();
  }

  void _toggleStudent(AdminMemberRow row) {
    if (row.studentId.isEmpty) return;
    setState(() {
      if (!_selectedStudentIds.remove(row.studentId)) {
        _selectedStudentIds.add(row.studentId);
      }
    });
  }

  bool get _allSelected =>
      _rows.isNotEmpty &&
      _rows.every(
        (AdminMemberRow row) =>
            row.studentId.isEmpty ||
            _selectedStudentIds.contains(row.studentId),
      );

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selectedStudentIds.clear();
      } else {
        _selectedStudentIds
          ..clear()
          ..addAll(
            _rows
                .map((AdminMemberRow row) => row.studentId)
                .where((String id) => id.isNotEmpty),
          );
      }
    });
  }

  Future<void> _batchUpdateScore() async {
    if (_selectedStudentIds.isEmpty) return;
    final String? score = await showAdminInputDialog(
      context,
      title: '批量修改学时',
      message: '将为选中的 ${_selectedStudentIds.length} 位成员设置学时',
      hint: '学时',
      confirmText: '保存',
    );
    if (score == null || !mounted) return;
    try {
      final ApiResult result = await _api.updateClassHour(
        activityId: widget.activityId,
        studentIds: _selectedStudentIds.toList(growable: false),
        score: score.trim(),
      );
      result.ensureSuccess();
      if (!mounted) return;
      ToastService.success('学时已更新');
      setState(() {
        _selectedStudentIds.clear();
        _selecting = false;
      });
      await _reload();
      await widget.onChanged();
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _showSignList(AdminMemberRow row) async {
    try {
      final ApiResult result = await _api.signList(
        studentId: row.studentId,
        activityId: widget.activityId,
      );
      result.ensureSuccess();
      final List<Map<String, dynamic>> rows = adminList(result);
      if (!mounted) return;
      await showAppSheet<void>(
        context,
        builder: (BuildContext sheetContext) => AppSheetBody(
          title: '${row.studentName} 的考勤',
          children: <Widget>[
            AppSection(
              items: <Widget>[
                if (rows.isEmpty)
                  const AdminValueRow(title: '考勤记录', value: '暂无记录')
                else
                  for (final Map<String, dynamic> item in rows)
                    AdminValueRow(
                      title: jsonText(item['signTime']),
                      value:
                          '方式 ${jsonText(item['signMode'])} · 类型 ${jsonText(item['signType'])} · 状态 ${jsonText(item['signFlag'])}',
                    ),
              ],
            ),
          ],
        ),
      );
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _showTaskList(AdminMemberRow row) async {
    try {
      final ApiResult result = await _api.taskList(
        studentId: row.studentId,
        activityId: widget.activityId,
      );
      result.ensureSuccess();
      final List<Map<String, dynamic>> rows = adminList(result);
      if (!mounted) return;
      await showAppSheet<void>(
        context,
        builder: (BuildContext sheetContext) => AppSheetBody(
          title: '${row.studentName} 的作业',
          children: <Widget>[
            AppSection(
              items: <Widget>[
                if (rows.isEmpty)
                  const AdminValueRow(title: '作业内容', value: '暂无作业')
                else
                  for (final Map<String, dynamic> item in rows) ...<Widget>[
                    AdminValueRow(
                      title: '作业内容',
                      value: jsonText(item['taskContent']),
                    ),
                    AdminValueRow(
                      title: '作业附件',
                      value: jsonText(item['taskAttchment']),
                    ),
                  ],
              ],
            ),
          ],
        ),
      );
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _openRowActions(AdminMemberRow row) async {
    final String? picked = await showAdminActionSheet(
      context,
      title: row.displayName.isEmpty ? '成员成绩' : row.displayName,
      actions: <AdminAction>[
        const AdminAction(
          label: '查看考勤',
          value: 'sign',
          icon: GlyphIcon(AppGlyphs.clock, size: 18),
        ),
        const AdminAction(
          label: '查看作业',
          value: 'task',
          icon: GlyphIcon(AppGlyphs.compose, size: 18),
        ),
        const AdminAction(
          label: '修改学时',
          value: 'score',
          icon: GlyphIcon(AppGlyphs.edit, size: 18),
        ),
        const AdminAction(
          label: '删除成员',
          value: 'delete',
          icon: GlyphIcon(AppGlyphs.delete, size: 18),
          danger: true,
        ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'sign') {
      await _showSignList(row);
    } else if (picked == 'task') {
      await _showTaskList(row);
    } else if (picked == 'score') {
      String initial = row.schoolScore;
      if (row.memberId.isNotEmpty) {
        try {
          final ApiResult detail = await _api.memberDetail(row.memberId);
          if (detail.code == 200) {
            final Map<String, dynamic>? map = adminPayloadMap(detail);
            initial = jsonText(map?['schoolScore']).isNotEmpty
                ? jsonText(map?['schoolScore'])
                : initial;
          }
        } catch (_) {
          // Keep the listed value when the detail lookup fails.
        }
      }
      if (!mounted) return;
      final String? score = await showAdminInputDialog(
        context,
        title: '修改学时',
        initial: initial,
        hint: '学时',
        confirmText: '保存',
      );
      if (score == null || !mounted) return;
      try {
        final ApiResult result = await _api.updateClassHour(
          activityId: widget.activityId,
          studentIds: <String>[row.studentId],
          score: score,
        );
        result.ensureSuccess();
        ToastService.success('学时已更新');
        await _reload();
      } catch (error) {
        ToastService.error(errorMessage(error));
      }
    } else if (picked == 'delete') {
      await _deleteRow(row);
    }
  }

  Future<void> _deleteRow(AdminMemberRow row) async {
    try {
      if (widget.scoreFlag == '1') {
        final bool confirmed = await showAppConfirm(
          context,
          title: '删除成员',
          message: '该活动学时已确认，删除 ${row.displayName} 会同时扣除学时，确定继续吗？',
          confirmText: '删除',
          danger: true,
        );
        if (!confirmed || !mounted) return;
        final ApiResult result = await _api.deleteMembersAndDeduct(
          activityId: widget.activityId,
          memberIds: <String>[row.memberId],
        );
        result.ensureSuccess();
      } else {
        final String? amount = await showAdminInputDialog(
          context,
          title: '删除成员',
          message: '确定删除 ${row.displayName} 吗？可填写扣除的诚信值（可留空）',
          hint: '扣除诚信值',
          confirmText: '删除',
        );
        if (amount == null || !mounted) return;
        final ApiResult result = await _api.deleteMember(
          studentId: row.studentId,
          activityId: widget.activityId,
          amount: amount,
        );
        result.ensureSuccess();
      }
      ToastService.success('成员已删除');
      await _reload();
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool canConfirm =
        widget.activityStatus == 10 &&
        _rows.isNotEmpty &&
        widget.scoreFlag != '1' &&
        !widget.historyFlag;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.embedded
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SearchField(
                  controller: _search,
                  hintText: '搜索学生姓名',
                  fill: colors.surfaceContainerHigh,
                  height: 40,
                  onSubmitted: _submitSearch,
                ),
              ),
              IconButton(
                tooltip: '筛选',
                onPressed: _openFilters,
                icon: const GlyphIcon(AppGlyphs.filter, size: 20),
              ),
              IconButton(
                tooltip: _selecting ? '退出批量改学时' : '批量修改学时',
                onPressed: () => setState(() {
                  _selecting = !_selecting;
                  _selectedStudentIds.clear();
                }),
                icon: GlyphIcon(
                  _selecting ? AppGlyphs.close : AppGlyphs.edit,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
        if (_fullTimeSum.isNotEmpty || _absenceSum.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: <Widget>[
                AppPill(
                  label: '全勤 $_fullTimeSum 次',
                  background: colors.primaryContainer,
                  foreground: colors.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                AppPill(
                  label: '缺勤 $_absenceSum 次',
                  background: colors.errorContainer,
                  foreground: colors.onErrorContainer,
                ),
              ],
            ),
          ),
        if (canConfirm)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: AppButton(
                label: '确认学时',
                height: 40,
                onPressed: _confirmCreditHours,
              ),
            ),
          ),
        Flexible(child: _buildBody()),
        if (_selecting)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Row(
              children: <Widget>[
                PressSurface(
                  fill: const Color(0x00000000),
                  shape: AppShape.all(AppRadii.pill),
                  padding: const EdgeInsets.only(left: 2, right: 8),
                  onPressed: _toggleAll,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Checkbox(
                        value: _allSelected,
                        onChanged: (bool? _) => _toggleAll(),
                      ),
                      Text(
                        '全选',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (_selectedStudentIds.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AppPill(label: '${_selectedStudentIds.length} 项'),
                  ),
                AppButton(
                  label: '改学时',
                  height: 38,
                  onPressed: _selectedStudentIds.isEmpty
                      ? null
                      : _batchUpdateScore,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (_error.isNotEmpty) {
      final Widget error = AppErrorState(message: _error, onRetry: _reload);
      return widget.embedded ? error : SingleChildScrollView(child: error);
    }
    if (_rows.isEmpty) {
      return const AppStateView(
        icon: GlyphIcon(AppGlyphs.certificate, size: 30),
        title: '暂无成绩数据',
      );
    }
    return ListView.separated(
      controller: _scroll,
      shrinkWrap: widget.embedded,
      physics:
          widget.embedded ? const ClampingScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 6, 16, widget.embedded ? 4 : 24),
      itemCount: _rows.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (BuildContext context, int index) {
        if (index == _rows.length) {
          if (_loadingMore) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: ActivityIndicator()),
            );
          }
          if (_noMore) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '共 $_total 条 · 没有更多了',
                  style: TextStyle(
                    fontSize: 12,
                    color: ColorScheme.of(context).onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        final AdminMemberRow row = _rows[index];
        final bool selected = _selectedStudentIds.contains(row.studentId);
        return AppCard(
          padding: EdgeInsets.fromLTRB(14, 14, _selecting ? 6 : 14, 14),
          color: selected ? ColorScheme.of(context).primaryContainer : null,
          onTap: () {
            if (_selecting) {
              _toggleStudent(row);
            } else {
              _openRowActions(row);
            }
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            row.displayName.isEmpty ? '未命名成员' : row.displayName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (row.schoolScore.isNotEmpty)
                          AppPill(
                            label: '学时 ${row.schoolScore}',
                            background: ColorScheme.of(
                              context,
                            ).primaryContainer,
                            foreground: ColorScheme.of(
                              context,
                            ).onPrimaryContainer,
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${row.studentNo}${row.collegeName.isEmpty ? '' : ' · ${row.collegeName}'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: ColorScheme.of(context).onSurfaceVariant,
                      ),
                    ),
                    if (row.attendTime.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '参与时间：${row.attendTime}',
                          style: TextStyle(
                            fontSize: 12,
                            color: ColorScheme.of(context).onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_selecting)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Checkbox(
                    value: selected,
                    onChanged: (bool? _) => _toggleStudent(row),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class AdminDeletedMembersTab extends ConsumerStatefulWidget {
  const AdminDeletedMembersTab({
    super.key,
    required this.activityId,
    required this.activityStatus,
    this.embedded = false,
  });

  final String activityId;
  final int activityStatus;
  final bool embedded;

  @override
  ConsumerState<AdminDeletedMembersTab> createState() =>
      _AdminDeletedMembersTabState();
}

class _AdminDeletedMembersTabState
    extends ConsumerState<AdminDeletedMembersTab> {
  static const int _pageSize = 10;

  final ScrollController _scroll = ScrollController();
  List<Map<String, dynamic>> _rows = const <Map<String, dynamic>>[];
  int _pageNum = 1;
  int _total = 0;
  bool _noMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String _error = '';
  int _seq = 0;

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 240) {
        _loadMore();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final int seq = ++_seq;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final ApiResult response = await _api.listDeletedMembers(
        activityId: widget.activityId,
        pageNum: 1,
        pageSize: _pageSize,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      setState(() {
        _rows = adminList(response);
        _total = adminTotal(response);
        _pageNum = 1;
        _noMore = _rows.length < _pageSize;
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _noMore) return;
    final int seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final int nextPage = _pageNum + 1;
      final ApiResult response = await _api.listDeletedMembers(
        activityId: widget.activityId,
        pageNum: nextPage,
        pageSize: _pageSize,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      final List<Map<String, dynamic>> more = adminList(response);
      setState(() {
        _rows = <Map<String, dynamic>>[..._rows, ...more];
        _pageNum = nextPage;
        _noMore = more.length < _pageSize;
      });
    } catch (error) {
      if (mounted) ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _recover(Map<String, dynamic> row) async {
    final String studentId = jsonText(row['studentId']);
    if (studentId.isEmpty) return;
    try {
      final ApiResult result = await _api.recoverMember(
        activityId: widget.activityId,
        studentId: studentId,
      );
      result.ensureSuccess();
      ToastService.success('成员已恢复');
      await _reload();
    } catch (error) {
      ToastService.error(errorMessage(error));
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
      final Widget error = AppErrorState(message: _error, onRetry: _reload);
      return widget.embedded ? error : SingleChildScrollView(child: error);
    }
    if (_rows.isEmpty) {
      return const AppStateView(
        icon: GlyphIcon(AppGlyphs.delete, size: 30),
        title: '暂无已删除成员',
      );
    }
    return ListView.separated(
      controller: _scroll,
      shrinkWrap: widget.embedded,
      physics:
          widget.embedded ? const ClampingScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(16, 10, 16, widget.embedded ? 4 : 24),
      itemCount: _rows.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (BuildContext context, int index) {
        if (index == _rows.length) {
          if (_loadingMore) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: ActivityIndicator()),
            );
          }
          if (_noMore) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '共 $_total 条 · 没有更多了',
                  style: TextStyle(
                    fontSize: 12,
                    color: ColorScheme.of(context).onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        final Map<String, dynamic> row = _rows[index];
        final String name = jsonText(row['studentName']).isNotEmpty
            ? jsonText(row['studentName'])
            : jsonText(row['name']);
        return AppCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name.isEmpty ? '未命名成员' : name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '删除时间：${jsonText(row['deleteTime']).isEmpty ? '—' : jsonText(row['deleteTime'])}',
                      style: TextStyle(
                        fontSize: 12,
                        color: ColorScheme.of(context).onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.activityStatus < 10)
                TonalButton(label: '恢复', onPressed: () => _recover(row)),
            ],
          ),
        );
      },
    );
  }
}
