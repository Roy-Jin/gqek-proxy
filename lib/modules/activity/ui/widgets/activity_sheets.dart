import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/prism_widgets.dart';
import '../../../../core/ui/widgets/app_states.dart';
import '../../../../core/ui/toast_service.dart';
import '../../../../core/ui/widgets/app_dialogs.dart';
import '../../../../core/utils/error_message.dart';
import '../../../auth/state/session_controller.dart';
import '../../data/activity_api.dart';
import '../../domain/activity_models.dart';

Future<void> showCountersignSheet(
  BuildContext context, {
  required String activityId,
}) {
  return _openSheet<void>(context, _CountersignSheet(activityId: activityId));
}

Future<void> showMemberManageSheet(
  BuildContext context, {
  required String activityId,
  required bool manageable,
  required String adminName,
  required String adminPhone,
  required Future<void> Function() onChanged,
}) {
  return _openSheet<void>(
    context,
    _MemberManageSheet(
      activityId: activityId,
      manageable: manageable,
      adminName: adminName,
      adminPhone: adminPhone,
      onChanged: onChanged,
    ),
  );
}

Future<void> showSignupAuditSheet(
  BuildContext context, {
  required String activityId,
  required String activityName,
  required Future<void> Function() onChanged,
}) {
  return _openSheet<void>(
    context,
    _SignupAuditSheet(
      activityId: activityId,
      activityName: activityName,
      onChanged: onChanged,
    ),
  );
}

Future<T?> _openSheet<T>(BuildContext context, Widget child) {
  // prism_ui's sheet already owns the surface, the 38pt corner and the drag
  // physics; the shell only pins the height these lists need.
  final double height = MediaQuery.sizeOf(context).height * 0.92;
  return showSheet<T>(
    context: context,
    builder: (BuildContext ctx) => SizedBox(height: height, child: child),
  );
}

/// A destructive filled button: tinted glass when glass is on, a flat fill otherwise.
ButtonStyle _dangerFilledStyle(BuildContext context, ColorScheme colors) {
  if (!LiquidGlassScope.of(context)) {
    return ButtonStyle.from(
      backgroundColor: colors.errorContainer,
      foregroundColor: colors.onErrorContainer,
      disabledBackgroundColor: colors.surfaceContainerHighest,
      disabledForegroundColor: colors.onSurfaceVariant,
    );
  }
  return ButtonStyle.from(
    backgroundColor: Colors.transparent,
    foregroundColor: colors.onErrorContainer,
    disabledBackgroundColor: Colors.transparent,
    disabledForegroundColor: colors.onSurfaceVariant,
    backgroundBuilder: LiquidGlass.buttonBackground(
      (Set<WidgetState> states) => states.contains(WidgetState.disabled)
          ? LiquidGlassStyle.regular(colors)
          : LiquidGlassStyle.tinted(colors, colors.errorContainer),
    ),
  );
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title, this.actions = const <Widget>[]});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colors.onSurfaceVariant.withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: colors.onSurface,
                  ),
                ),
              ),
              ...actions,
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).pop(),
                icon: const GlyphIcon(AppGlyphs.close, size: 19),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SearchField(
      controller: controller,
      hintText: hint,
      fill: colors.surfaceContainerHigh,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
  }
}

class _AvatarBadge extends StatelessWidget {
  const _AvatarBadge({required this.name, this.selected = false});

  final String name;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String trimmed = name.trim();
    final String initial = trimmed.isEmpty ? '—' : trimmed.substring(0, 1);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected
            ? colors.surface.withValues(alpha: 0.72)
            : colors.primaryContainer,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: colors.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _SheetActionBar extends StatelessWidget {
  const _SheetActionBar({required this.child});

  final Widget child;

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
          child: child,
        ),
      ),
    );
  }
}

class _SheetErrorLine extends StatelessWidget {
  const _SheetErrorLine({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Row(
        children: <Widget>[
          GlyphIcon(AppGlyphs.error, size: 15, color: colors.error),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: colors.error),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetCard extends StatelessWidget {
  const _SheetCard({
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = AppRadii.card,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: padding,
      radius: radius,
      color: color,
      glass: false,
      onTap: onTap,
      child: child,
    );
  }
}

/* ==================== 成员补签 ==================== */

class _CountersignSheet extends ConsumerStatefulWidget {
  const _CountersignSheet({required this.activityId});

  final String activityId;

  @override
  ConsumerState<_CountersignSheet> createState() => _CountersignSheetState();
}

class _CountersignSheetState extends ConsumerState<_CountersignSheet> {
  static const List<({String value, String label})> _filters =
      <({String value, String label})>[
        (value: '', label: '未筛选'),
        (value: 'completed', label: '已完成'),
        (value: 'no-sign-in', label: '未签到'),
        (value: 'no-sign-out', label: '未签退'),
        (value: 'unchecked', label: '未打卡'),
      ];

  final TextEditingController _keyword = TextEditingController();
  List<MemberInfo> _members = const <MemberInfo>[];
  Set<String> _selected = <String>{};
  String _filter = '';
  bool _loading = true;
  String _counterSigningType = '';
  bool get _counterSigning => _counterSigningType.isNotEmpty;
  String _error = '';

  ActivityApi get _api => ref.read(activityApiProvider);

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  List<MemberInfo> get _display {
    final String query = _keyword.text.trim();
    Iterable<MemberInfo> list = _members.where(
      (MemberInfo member) => member.matches(query),
    );
    switch (_filter) {
      case 'completed':
        list = list.where(
          (MemberInfo member) => member.signNum > 0 && member.signOutNum > 0,
        );
      case 'no-sign-in':
        list = list.where((MemberInfo member) => member.signNum == 0);
      case 'no-sign-out':
        list = list.where((MemberInfo member) => member.signOutNum == 0);
      case 'unchecked':
        list = list.where(
          (MemberInfo member) => member.signNum == 0 && member.signOutNum == 0,
        );
    }
    return list.toList(growable: false);
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = '';
      _selected = <String>{};
    });
    try {
      final ApiResult result = await _api.listMembers(widget.activityId);
      result.ensureSuccess();
      final List<MemberInfo> members = result.rows
          .map(MemberInfo.fromJson)
          .toList(growable: false);
      if (!mounted) return;
      setState(() => _members = members);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(String id) {
    setState(() {
      final Set<String> next = Set<String>.of(_selected);
      if (!next.remove(id)) next.add(id);
      _selected = next;
    });
  }

  Future<void> _doCountersign(String signType) async {
    if (_selected.isEmpty || _counterSigning) return;
    final int count = _selected.length;
    final String action = signType == '0' ? '补签到' : '补签退';
    setState(() => _counterSigningType = signType);
    try {
      final ApiResult result = await _api.countersign(
        activityId: widget.activityId,
        signType: signType,
        studentIds: _selected.toList(growable: false),
      );
      result.ensureSuccess();
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '$action成功',
        message: '已为 $count 名成员$action',
      );
    } catch (error) {
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '$action失败',
        message: errorMessage(error),
        tone: DialogTone.error,
      );
    } finally {
      _fetch();
      if (mounted) setState(() => _counterSigningType = '');
    }
  }

  Widget _signStatusChip(ColorScheme colors, MemberInfo member) {
    if (member.signNum > 0 && member.signOutNum > 0) {
      return StatusChip(
        label: '已签退',
        background: colors.successFill,
        foreground: colors.onSuccessFill,
        icon: const GlyphIcon(AppGlyphs.checkCircle),
      );
    }
    if (member.signNum > 0) {
      return StatusChip(
        label: '未签退',
        background: colors.warningFill,
        foreground: colors.onWarningFill,
        icon: const Icon(LucideIcons.timer),
      );
    }
    return StatusChip(
      label: '未签到',
      background: colors.surfaceContainerHighest,
      foreground: colors.onSurfaceVariant,
      icon: const GlyphIcon(AppGlyphs.clock),
    );
  }

  String _memberMeta(MemberInfo member) {
    final List<String> parts = <String>[
      if (member.userName.isNotEmpty) member.userName,
      if (member.classLine.isNotEmpty) member.classLine,
    ];
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<MemberInfo> display = _display;
    final bool allSelected =
        display.isNotEmpty &&
        display.every(
          (MemberInfo member) => _selected.contains(member.studentId),
        );

    return Column(
      children: <Widget>[
        const _SheetHeader(title: '成员补签'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: <Widget>[
              _SearchField(
                controller: _keyword,
                hint: '搜索姓名/学号/学院/班级',
                onChanged: (_) => setState(() => _selected = <String>{}),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final ({String value, String label}) item
                        in _filters) ...[
                      Chip(
                        label: item.label,
                        selected: _filter == item.value,
                        onPressed: () => setState(() {
                          _filter = item.value;
                          _selected = <String>{};
                        }),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading && _members.isEmpty
              ? const AppLoading()
              : display.isEmpty
              ? AppEmpty(
                  title: _filter.isNotEmpty || _keyword.text.trim().isNotEmpty
                      ? '没有符合条件的成员'
                      : '暂无成员数据',
                  icon: const Icon(LucideIcons.userCheck),
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: display.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final MemberInfo member = display[index];
                    final bool checked = _selected.contains(member.studentId);
                    final Color titleColor = checked
                        ? colors.onPrimaryContainer
                        : colors.onSurface;
                    final Color subtitleColor = checked
                        ? colors.onPrimaryContainer.withValues(alpha: 0.75)
                        : colors.onSurfaceVariant;
                    return _SheetCard(
                      radius: 16,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      color: checked
                          ? colors.primaryContainer
                          : colors.surfaceContainerHigh,
                      onTap: () => _toggle(member.studentId),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _AvatarBadge(
                            name: member.studentName,
                            selected: checked,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        member.studentName.isEmpty
                                            ? '—'
                                            : member.studentName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: titleColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _signStatusChip(colors, member),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _memberMeta(member),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subtitleColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '签到 ${member.signNum} 次 · '
                                  '签退 ${member.signOutNum} 次',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subtitleColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (_error.isNotEmpty) _SheetErrorLine(message: _error),
        if (display.isNotEmpty)
          _SheetActionBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Checkbox(
                      value: allSelected,
                      onChanged: (_) => setState(() {
                        _selected = allSelected
                            ? <String>{}
                            : display
                                  .map((MemberInfo member) => member.studentId)
                                  .toSet();
                      }),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '全选',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '已选 ${_selected.length} / ${display.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed: _selected.isEmpty || _counterSigning
                            ? null
                            : () => _doCountersign('0'),
                        child: _counterSigningType == '0'
                            ? const ActivityIndicator(size: 16)
                            : const Text('补签到'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: _dangerFilledStyle(context, colors),
                        onPressed: _selected.isEmpty || _counterSigning
                            ? null
                            : () => _doCountersign('1'),
                        child: _counterSigningType == '1'
                            ? const ActivityIndicator(size: 16)
                            : const Text('补签退'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/* ==================== 成员管理 ==================== */

enum _ManageMode { list, add }

class _MemberManageSheet extends ConsumerStatefulWidget {
  const _MemberManageSheet({
    required this.activityId,
    required this.manageable,
    required this.adminName,
    required this.adminPhone,
    required this.onChanged,
  });

  final String activityId;
  final bool manageable;
  final String adminName;
  final String adminPhone;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<_MemberManageSheet> createState() => _MemberManageSheetState();
}

class _MemberManageSheetState extends ConsumerState<_MemberManageSheet> {
  final TextEditingController _keyword = TextEditingController();
  final TextEditingController _searchKeyword = TextEditingController();

  _ManageMode _mode = _ManageMode.list;
  List<MemberInfo> _members = const <MemberInfo>[];
  List<StudentUser> _searchResults = const <StudentUser>[];
  Set<String> _selected = <String>{};
  bool _loading = true;
  bool _searching = false;
  bool _searched = false;
  bool _adding = false;
  String _error = '';

  ActivityApi get _api => ref.read(activityApiProvider);

  @override
  void initState() {
    super.initState();
    _fetchMembers();
  }

  @override
  void dispose() {
    _keyword.dispose();
    _searchKeyword.dispose();
    super.dispose();
  }

  List<MemberInfo> get _filteredMembers {
    final String query = _keyword.text.trim();
    return _members
        .where((MemberInfo member) => member.matches(query))
        .toList(growable: false);
  }

  List<StudentUser> get _addableUsers {
    final Set<String> existing = _members
        .map((MemberInfo member) => member.studentId)
        .toSet();
    return _searchResults
        .where((StudentUser user) => !existing.contains(user.userId))
        .toList(growable: false);
  }

  bool _isAdmin(MemberInfo member) {
    if (member.studentIdentity == 1) return true;
    final String adminName = widget.adminName.trim();
    final String adminPhone = widget.adminPhone.trim();
    final String memberPhone = member.phone.trim();
    if (adminPhone.isNotEmpty && memberPhone.isNotEmpty) {
      return adminPhone == memberPhone;
    }
    return adminName.isNotEmpty && member.studentName.trim() == adminName;
  }

  /// The activity admin and its assistants must stay in the activity.
  bool _isProtected(MemberInfo member) =>
      _isAdmin(member) || member.studentIdentity == 2;

  Future<void> _fetchMembers() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final ApiResult result = await _api.listMembers(widget.activityId);
      result.ensureSuccess();
      final List<MemberInfo> members = result.rows
          .map(MemberInfo.fromJson)
          .toList(growable: false);
      if (!mounted) return;
      setState(() => _members = members);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startAdd() {
    setState(() {
      _mode = _ManageMode.add;
      _searchKeyword.clear();
      _searchResults = const <StudentUser>[];
      _searched = false;
      _selected = <String>{};
      _error = '';
    });
  }

  void _backToList() {
    setState(() {
      _mode = _ManageMode.list;
      _error = '';
    });
  }

  Future<void> _searchUsers() async {
    final String query = _searchKeyword.text.trim();
    if (query.isEmpty) {
      ToastService.error('请输入姓名或学号');
      return;
    }
    final SessionState session = ref.read(sessionProvider);
    final String schoolId = session.user?.schoolId.isNotEmpty == true
        ? session.user!.schoolId
        : AppConfig.defaultSchoolId.toString();
    setState(() {
      _searching = true;
      _searched = true;
    });
    try {
      final ApiResult result = await _api.searchStudents(
        schoolId: schoolId,
        nameOrNo: query,
      );
      result.ensureSuccess();
      final List<StudentUser> users =
          (result.payload is List ? result.payload as List : const <Object>[])
              .whereType<Map>()
              .map(
                (Map item) =>
                    StudentUser.fromJson(item.cast<String, dynamic>()),
              )
              .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _searchResults = users;
        _selected = <String>{};
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _searchResults = const <StudentUser>[]);
      ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _doAdd() async {
    if (_selected.isEmpty || _adding) return;
    final List<StudentUser> users = _addableUsers
        .where((StudentUser user) => _selected.contains(user.userId))
        .toList(growable: false);
    if (users.isEmpty) return;
    setState(() => _adding = true);
    try {
      final ApiResult result = await _api.insertMembers(
        activityId: widget.activityId,
        list: <Map<String, Object?>>[
          for (final StudentUser user in users)
            <String, Object?>{
              'nickName': user.nickName.isNotEmpty
                  ? user.nickName
                  : user.userName,
              'userId': user.userId,
            },
        ],
      );
      result.ensureSuccess();
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '添加成功',
        message: '已添加 ${users.length} 名成员',
      );
      _backToList();
      widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '添加失败',
        message: errorMessage(error),
        tone: DialogTone.error,
      );
    } finally {
      _fetchMembers();
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _askRemove(MemberInfo member) async {
    if (_isAdmin(member)) {
      ToastService.error('不可以移除活动管理员');
      return;
    }
    if (member.studentIdentity == 2) {
      ToastService.error('不可以移除协管员');
      return;
    }
    final bool confirmed = await showConfirmDialog(
      context,
      title: '移除成员',
      message:
          '确定将「${member.studentName.isEmpty ? '该成员' : member.studentName}」'
          '移出活动吗？',
      confirmText: '确认移除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final ApiResult result = await _api.deleteMember(
        activityId: widget.activityId,
        userId: member.studentId,
      );
      result.ensureSuccess();
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '移除成功',
        message:
            '已将「${member.studentName.isEmpty ? '该成员' : member.studentName}」'
            '移出活动',
      );
      widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '移除失败',
        message: errorMessage(error),
        tone: DialogTone.error,
      );
    } finally {
      _fetchMembers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      children: <Widget>[
        _SheetHeader(
          title: _mode == _ManageMode.add ? '添加成员' : '成员管理',
          actions: <Widget>[
            if (widget.manageable && _mode == _ManageMode.list)
              IconButton(
                tooltip: '添加成员',
                onPressed: _startAdd,
                icon: const Icon(LucideIcons.userPlus, size: 19),
              ),
            if (_mode == _ManageMode.add)
              IconButton(
                tooltip: '返回列表',
                onPressed: _backToList,
                icon: const Icon(LucideIcons.list, size: 19),
              ),
          ],
        ),
        if (_mode == _ManageMode.list)
          ..._buildListMode(colors)
        else
          ..._buildAddMode(colors),
      ],
    );
  }

  List<Widget> _buildListMode(ColorScheme colors) {
    final List<MemberInfo> members = _filteredMembers;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: _SearchField(
          controller: _keyword,
          hint: '搜索姓名/学号/学院/班级',
          onChanged: (_) => setState(() {}),
        ),
      ),
      Expanded(
        child: _loading && _members.isEmpty
            ? const AppLoading()
            : members.isEmpty
            ? AppEmpty(
                title: _keyword.text.trim().isNotEmpty ? '没有符合条件的成员' : '暂无成员数据',
                icon: const Icon(LucideIcons.users),
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: members.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int index) {
                  final MemberInfo member = members[index];
                  final bool admin = _isAdmin(member);
                  return _SheetCard(
                    radius: 16,
                    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                    color: colors.surfaceContainerHigh,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _AvatarBadge(name: member.studentName),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Flexible(
                                    child: Text(
                                      member.studentName.isEmpty
                                          ? '—'
                                          : member.studentName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ),
                                  if (admin) ...<Widget>[
                                    const SizedBox(width: 8),
                                    StatusChip(
                                      label: '管理员',
                                      background: colors.primaryContainer,
                                      foreground: colors.onPrimaryContainer,
                                      icon: const Icon(LucideIcons.shield),
                                    ),
                                  ],
                                  if (member.studentIdentity == 2) ...<Widget>[
                                    const SizedBox(width: 8),
                                    StatusChip(
                                      label: '协管员',
                                      background: colors.secondaryContainer,
                                      foreground: colors.onSecondaryContainer,
                                      icon: const Icon(LucideIcons.headset),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                member.userName.isEmpty ? '—' : member.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                member.classLine.isEmpty
                                    ? '—'
                                    : member.classLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.manageable && !_isProtected(member))
                          IconButton(
                            tooltip: '移除成员',
                            onPressed: () => _askRemove(member),
                            icon: GlyphIcon(
                              AppGlyphs.delete,
                              size: 19,
                              color: colors.error,
                            ),
                          )
                        else
                          const SizedBox(width: 12),
                      ],
                    ),
                  );
                },
              ),
      ),
      if (_error.isNotEmpty) _SheetErrorLine(message: _error),
    ];
  }

  List<Widget> _buildAddMode(ColorScheme colors) {
    final List<StudentUser> addable = _addableUsers;
    final bool allSelected =
        addable.isNotEmpty &&
        addable.every((StudentUser user) => _selected.contains(user.userId));
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SizedBox(
          height: 46,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _SearchField(
                  controller: _searchKeyword,
                  hint: '输入姓名或学号',
                  onSubmitted: _searchUsers,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: ButtonStyle.from(minimumSize: const Size(76, 46)),
                onPressed: _searching ? null : _searchUsers,
                child: const Text('搜索'),
              ),
            ],
          ),
        ),
      ),
      Expanded(
        child: _searching
            ? const Center(child: ActivityIndicator(size: 24))
            : addable.isEmpty
            ? AppEmpty(
                title: _searched ? '没有找到可添加的学生' : '输入姓名或学号后搜索',
                icon: const Icon(LucideIcons.userSearch),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: addable.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int index) {
                  final StudentUser user = addable[index];
                  final bool checked = _selected.contains(user.userId);
                  final Color titleColor = checked
                      ? colors.onPrimaryContainer
                      : colors.onSurface;
                  final Color subtitleColor = checked
                      ? colors.onPrimaryContainer.withValues(alpha: 0.75)
                      : colors.onSurfaceVariant;
                  final String subtitle = <String>[
                    if (user.collegeName.isNotEmpty) user.collegeName,
                    if (user.className.isNotEmpty) user.className,
                  ].join(' · ');
                  return _SheetCard(
                    radius: 16,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    color: checked
                        ? colors.primaryContainer
                        : colors.surfaceContainerHigh,
                    onTap: () => setState(() {
                      final Set<String> next = Set<String>.of(_selected);
                      if (!next.remove(user.userId)) next.add(user.userId);
                      _selected = next;
                    }),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _AvatarBadge(name: user.displayName, selected: checked),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      user.displayName.isEmpty
                                          ? '—'
                                          : user.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: titleColor,
                                      ),
                                    ),
                                  ),
                                  if (checked)
                                    GlyphIcon(
                                      AppGlyphs.checkCircle,
                                      size: 18,
                                      color: colors.onPrimaryContainer,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                user.userName.isEmpty ? '—' : user.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: subtitleColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle.isEmpty ? '—' : subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      if (_error.isNotEmpty) _SheetErrorLine(message: _error),
      if (addable.isNotEmpty)
        _SheetActionBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Checkbox(
                    value: allSelected,
                    onChanged: (_) => setState(() {
                      _selected = allSelected
                          ? <String>{}
                          : addable
                                .map((StudentUser user) => user.userId)
                                .toSet();
                    }),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '全选',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '已选 ${_selected.length} 人',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _selected.isEmpty || _adding ? null : _doAdd,
                  child: _adding
                      ? const ActivityIndicator(size: 16)
                      : const Text('添加'),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/* ==================== 报名审核 ==================== */

class _SignupAuditSheet extends ConsumerStatefulWidget {
  const _SignupAuditSheet({
    required this.activityId,
    required this.activityName,
    required this.onChanged,
  });

  final String activityId;
  final String activityName;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<_SignupAuditSheet> createState() => _SignupAuditSheetState();
}

class _SignupAuditSheetState extends ConsumerState<_SignupAuditSheet> {
  static const int _pageSize = 50;

  List<SignupAuditRow> _rows = const <SignupAuditRow>[];
  Set<String> _selected = <String>{};
  bool _loading = true;
  int _approvingStatus = 0;
  bool get _approving => _approvingStatus != 0;
  String _error = '';

  ActivityApi get _api => ref.read(activityApiProvider);

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  List<SignupAuditRow> get _filteredRows => _rows
      .where(
        (SignupAuditRow row) =>
            row.messageTitle == '活动单人报名' &&
            row.messageContent.trim() == widget.activityName.trim(),
      )
      .toList(growable: false);

  Future<void> _fetch() async {
    if (widget.activityName.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final List<SignupAuditRow> collected = <SignupAuditRow>[];
      for (int pageNum = 1; ; pageNum++) {
        final ApiResult result = await _api.listSignupTodos(
          pageNum: pageNum,
          pageSize: _pageSize,
        );
        result.ensureSuccess();
        collected.addAll(result.rows.map(SignupAuditRow.fromJson));
        if (result.rows.isEmpty ||
            (result.total > 0 && collected.length >= result.total)) {
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _rows = collected;
        _selected = <String>{};
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _askAudit(int auditStatus) async {
    if (_selected.isEmpty || _approving) return;
    final bool pass = auditStatus == 1;
    final bool confirmed = await showConfirmDialog(
      context,
      title: pass ? '通过确认' : '驳回确认',
      message: '确定${pass ? '通过' : '驳回'}所选 ${_selected.length} 项报名吗？',
      confirmText: '确认${pass ? '通过' : '驳回'}',
      danger: !pass,
    );
    if (!confirmed || !mounted) return;

    final int count = _selected.length;
    setState(() => _approvingStatus = auditStatus);
    try {
      final ApiResult result = await _api.auditInfo(
        ids: _selected.toList(growable: false),
        auditStatus: auditStatus,
      );
      result.ensureSuccess();
      if (!mounted) return;
      await showResultDialog(
        context,
        title: pass ? '已通过' : '已驳回',
        message: '已处理 $count 项报名审核',
      );
      widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      await showResultDialog(
        context,
        title: '操作失败',
        message: errorMessage(error),
        tone: DialogTone.error,
      );
    } finally {
      _fetch();
      if (mounted) setState(() => _approvingStatus = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<SignupAuditRow> rows = _filteredRows;
    final bool allSelected =
        rows.isNotEmpty &&
        rows.every((SignupAuditRow row) => _selected.contains(row.businessId));

    return Column(
      children: <Widget>[
        const _SheetHeader(title: '报名审核'),
        Expanded(
          child: _loading && _rows.isEmpty
              ? const AppLoading()
              : rows.isEmpty
              ? const AppEmpty(
                  title: '暂无可审核的报名',
                  icon: Icon(LucideIcons.clipboardCheck),
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: rows.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final SignupAuditRow row = rows[index];
                    final bool checked = _selected.contains(row.businessId);
                    final Color titleColor = checked
                        ? colors.onPrimaryContainer
                        : colors.onSurface;
                    final Color subtitleColor = checked
                        ? colors.onPrimaryContainer.withValues(alpha: 0.75)
                        : colors.onSurfaceVariant;
                    return _SheetCard(
                      radius: 16,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      color: checked
                          ? colors.primaryContainer
                          : colors.surfaceContainerHigh,
                      onTap: () => setState(() {
                        final Set<String> next = Set<String>.of(_selected);
                        if (!next.remove(row.businessId)) {
                          next.add(row.businessId);
                        }
                        _selected = next;
                      }),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _AvatarBadge(
                            name: row.fromUserName,
                            selected: checked,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        row.fromUserName.isEmpty
                                            ? '—'
                                            : row.fromUserName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: titleColor,
                                        ),
                                      ),
                                    ),
                                    if (checked) ...<Widget>[
                                      const SizedBox(width: 6),
                                      GlyphIcon(
                                        AppGlyphs.checkCircle,
                                        size: 18,
                                        color: colors.onPrimaryContainer,
                                      ),
                                    ],
                                    const SizedBox(width: 8),
                                    StatusChip(
                                      label: '待审核',
                                      background: colors.warningFill,
                                      foreground: colors.onWarningFill,
                                      icon: const Icon(LucideIcons.clipboardList),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  row.createTime,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subtitleColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  row.messageTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: titleColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (_error.isNotEmpty) _SheetErrorLine(message: _error),
        if (rows.isNotEmpty)
          _SheetActionBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Checkbox(
                      value: allSelected,
                      onChanged: (_) => setState(() {
                        _selected = allSelected
                            ? <String>{}
                            : rows
                                  .map((SignupAuditRow row) => row.businessId)
                                  .toSet();
                      }),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '全选',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '已选 ${_selected.length} / ${rows.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        style: _dangerFilledStyle(context, colors),
                        onPressed: _selected.isEmpty || _approving
                            ? null
                            : () => _askAudit(2),
                        child: _approvingStatus == 2
                            ? const ActivityIndicator(size: 16)
                            : const Text('驳回'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _selected.isEmpty || _approving
                            ? null
                            : () => _askAudit(1),
                        child: _approvingStatus == 1
                            ? const ActivityIndicator(size: 16)
                            : const Text('通过'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
