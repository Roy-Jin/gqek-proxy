import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart'
    show Icon, TimeOfDay, showDatePicker, showTimePicker;
import 'package:material_ui/material_ui.dart'
    as material
    show ColorScheme, Theme, ThemeData;
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';
import '../../../../core/ui/widgets/team_avatar.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../core/utils/json_read.dart';
import '../../data/activity_api.dart';
import '../../domain/create_activity_models.dart';

class DateTimeRangeValue {
  const DateTimeRangeValue(this.start, this.end);

  final DateTime start;
  final DateTime end;
}

String formatActivityDateTime(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}:00';
}

/// The material date and time pickers draw with a material theme, while the
/// app only carries prism's, so without this they fall back to light defaults.
material.ThemeData _pickerTheme(BuildContext context) {
  final ColorScheme colors = ColorScheme.of(context);
  return material.ThemeData(
    colorScheme:
        material.ColorScheme.fromSeed(
          seedColor: colors.primary,
          brightness: colors.brightness,
        ).copyWith(
          primary: colors.primary,
          onPrimary: colors.onPrimary,
          primaryContainer: colors.primaryContainer,
          onPrimaryContainer: colors.onPrimaryContainer,
          surface: colors.surface,
          onSurface: colors.onSurface,
          surfaceContainerLow: colors.surfaceContainerLow,
          surfaceContainer: colors.surfaceContainer,
          surfaceContainerHigh: colors.surfaceContainerHigh,
          surfaceContainerHighest: colors.surfaceContainerHighest,
          onSurfaceVariant: colors.onSurfaceVariant,
          outline: colors.outline,
          outlineVariant: colors.outlineVariant,
          error: colors.error,
          onError: colors.onError,
        ),
  );
}

Future<ActivityTeamOption?> showTeamPicker(
  BuildContext context,
  List<ActivityTeamOption> teams,
) {
  return showAppSheet<ActivityTeamOption>(
    context,
    builder: (BuildContext sheetContext) => AppSheetBody(
      title: '选择主办单位',
      children: <Widget>[
        if (teams.isEmpty)
          const _EmptySheetHint(text: '暂无可选团队')
        else
          AppSection(
            items: <Widget>[
              for (final ActivityTeamOption team in teams)
                AppListRow(
                  title: team.teamName,
                  leading: TeamAvatar(
                    avatarUrl: team.avatar,
                    teamName: team.teamName,
                    size: 40,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(team),
                ),
            ],
          ),
      ],
    ),
  );
}

Future<ActivityDeptOption?> showDeptPicker(
  BuildContext context,
  List<ActivityDeptOption> depts,
) {
  return showAppSheet<ActivityDeptOption>(
    context,
    builder: (BuildContext sheetContext) => AppSheetBody(
      title: '选择主办单位',
      children: <Widget>[
        if (depts.isEmpty)
          const _EmptySheetHint(text: '暂无可选单位')
        else
          AppSection(
            items: <Widget>[
              for (final ActivityDeptOption dept in depts)
                AppListRow(
                  title: dept.deptName,
                  subtitle: dept.isOwned ? '我负责的组织' : null,
                  leading: TeamAvatar(
                    avatarUrl: dept.avatar,
                    teamName: dept.deptName,
                    size: 40,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(dept),
                ),
            ],
          ),
      ],
    ),
  );
}

Future<ActivityClassifyOption?> showClassifyPicker(
  BuildContext context,
  List<ActivityClassifyOption> classifies,
) {
  return showAppSheet<ActivityClassifyOption>(
    context,
    builder: (BuildContext sheetContext) => AppSheetBody(
      title: '选择活动分类',
      children: <Widget>[
        if (classifies.isEmpty)
          const _EmptySheetHint(text: '暂无可选分类')
        else
          AppSection(
            items: <Widget>[
              for (final ActivityClassifyOption classify in classifies)
                AppListRow(
                  title: classify.classifyName,
                  leading: const AppIconBadge(icon: Icon(LucideIcons.shapes)),
                  onTap: () => Navigator.of(sheetContext).pop(classify),
                ),
            ],
          ),
      ],
    ),
  );
}

Future<ActivityUserCandidate?> showUserPicker(
  BuildContext context, {
  required ActivityApi api,
  required String schoolId,
  required String title,
  required bool teacherOnly,
}) {
  return showSheet<ActivityUserCandidate>(
    context: context,
    builder: (BuildContext sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.72,
      child: _UserPickerSheet(
        api: api,
        schoolId: schoolId,
        title: title,
        teacherOnly: teacherOnly,
      ),
    ),
  );
}

Future<DateTimeRangeValue?> showDateTimeRangeDialog(
  BuildContext context, {
  required String title,
  required DateTime initialStart,
  required DateTime initialEnd,
  DateTime? minStart,
  String? minStartHint,
}) {
  return showFloatingDialog<DateTimeRangeValue>(
    context: context,
    child: _DateTimeRangeDialog(
      title: title,
      initialStart: initialStart,
      initialEnd: initialEnd,
      minStart: minStart,
      minStartHint: minStartHint,
    ),
  );
}

class _EmptySheetHint extends StatelessWidget {
  const _EmptySheetHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: ColorScheme.of(context).onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _UserPickerSheet extends StatefulWidget {
  const _UserPickerSheet({
    required this.api,
    required this.schoolId,
    required this.title,
    required this.teacherOnly,
  });

  final ActivityApi api;
  final String schoolId;
  final String title;
  final bool teacherOnly;

  @override
  State<_UserPickerSheet> createState() => _UserPickerSheetState();
}

class _UserPickerSheetState extends State<_UserPickerSheet> {
  final TextEditingController _keyword = TextEditingController();
  List<ActivityUserCandidate> _results = const <ActivityUserCandidate>[];
  bool _searching = false;
  bool _searched = false;
  String _error = '';

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final String query = _keyword.text.trim();
    if (query.isEmpty) {
      setState(() => _error = '请输入姓名或学号');
      return;
    }
    setState(() {
      _searching = true;
      _error = '';
    });
    try {
      final ApiResult result = widget.teacherOnly
          ? await widget.api.searchTeachers(
              schoolId: widget.schoolId,
              nameOrNo: query,
            )
          : await widget.api.searchUsers(
              schoolId: widget.schoolId,
              userName: query,
            );
      result.ensureSuccess();
      final Object? payload = result.payload;
      final List<Map<String, dynamic>> rows = widget.teacherOnly
          ? jsonMapList(payload)
          : payload is Map && payload['rows'] is List
          ? jsonMapList(payload['rows'])
          : result.rows;
      final List<ActivityUserCandidate> list = rows
          .map(ActivityUserCandidate.fromJson)
          .where((ActivityUserCandidate item) => item.userId.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _results = list;
        _searched = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _results = const <ActivityUserCandidate>[];
        _searched = true;
        _error = errorMessage(error);
      });
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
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
                    widget.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const GlyphIcon(AppGlyphs.close, size: 19),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FilledInputTheme(
                    fillColor: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    child: TextField(
                      controller: _keyword,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _search(),
                      decoration: InputDecoration(
                        hintText: widget.teacherOnly ? '输入姓名或学号' : '输入姓名',
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _searching ? null : _search,
                  child: _searching
                      ? const ActivityIndicator(size: 16)
                      : const Text('搜索'),
                ),
              ],
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error,
                  style: TextStyle(fontSize: 12, color: colors.error),
                ),
              ),
            ),
          Expanded(
            child: _searching
                ? const Center(child: ActivityIndicator())
                : _results.isEmpty
                ? Center(
                    child: Text(
                      _searched ? '没有找到匹配的人员' : '搜索后选择人员',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final ActivityUserCandidate user = _results[index];
                      return ItemPositionProvider(
                        position: ItemPosition.startAndEnd,
                        child: AppListRow(
                          title: user.displayName,
                          subtitle: user.userId,
                          alwaysShowSubtitle: true,
                          leading: const AppIconBadge(
                            icon: GlyphIcon(AppGlyphs.account),
                          ),
                          onTap: () => Navigator.of(context).pop(user),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DateTimeRangeDialog extends StatefulWidget {
  const _DateTimeRangeDialog({
    required this.title,
    required this.initialStart,
    required this.initialEnd,
    this.minStart,
    this.minStartHint,
  });

  final String title;
  final DateTime initialStart;
  final DateTime initialEnd;

  /// Earliest selectable start, used to keep the activity after registration.
  final DateTime? minStart;

  /// Hint shown when a picked start is snapped to [minStart].
  final String? minStartHint;

  @override
  State<_DateTimeRangeDialog> createState() => _DateTimeRangeDialogState();
}

class _DateTimeRangeDialogState extends State<_DateTimeRangeDialog> {
  late DateTime _start;
  late DateTime _end;
  String _error = '';

  String get _startHint => widget.minStartHint ?? '活动开始时间需晚于报名结束时间';

  @override
  void initState() {
    super.initState();
    _start = _resolveStart(widget.initialStart);
    _end = widget.initialEnd.isAfter(_start)
        ? widget.initialEnd
        : _start.add(const Duration(hours: 1));
  }

  /// The server requires the activity to start after registration ends, so a
  /// value on or before the bound is snapped to the first allowed minute.
  DateTime _resolveStart(DateTime value) {
    final DateTime? min = widget.minStart;
    if (min == null || value.isAfter(min)) return value;
    return min.add(const Duration(minutes: 1));
  }

  Future<void> _pickDate(bool start) async {
    final DateTime current = start ? _resolveStart(_start) : _end;
    final DateTime? bound = start ? widget.minStart : null;
    final DateTime firstDate = bound == null
        ? DateTime(2020)
        : DateTime(bound.year, bound.month, bound.day);
    final DateTime initialDate = current.isBefore(firstDate)
        ? firstDate
        : current;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime(2100),
      builder: (BuildContext context, Widget? child) =>
          material.Theme(data: _pickerTheme(context), child: child!),
    );
    if (picked == null || !mounted) return;
    setState(() {
      DateTime next = DateTime(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      );
      if (start) {
        final DateTime resolved = _resolveStart(next);
        final bool bounded = resolved != next;
        next = resolved;
        _start = next;
        if (!_end.isAfter(_start)) _end = _start.add(const Duration(hours: 1));
        _error = bounded ? _startHint : '';
      } else {
        _end = next;
        _error = '';
      }
    });
  }

  Future<void> _pickTime(bool start) async {
    final DateTime current = start ? _resolveStart(_start) : _end;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      builder: (BuildContext context, Widget? child) => material.Theme(
        data: _pickerTheme(context),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      DateTime next = DateTime(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      );
      if (start) {
        final DateTime resolved = _resolveStart(next);
        final bool bounded = resolved != next;
        next = resolved;
        _start = next;
        if (!_end.isAfter(_start)) _end = _start.add(const Duration(hours: 1));
        _error = bounded ? _startHint : '';
      } else {
        _end = next;
        _error = '';
      }
    });
  }

  void _confirm() {
    if (!_end.isAfter(_start)) {
      setState(() => _error = '结束时间应大于开始时间');
      return;
    }
    Navigator.of(context).pop(DateTimeRangeValue(_start, _end));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AlertDialog(
      title: widget.title,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('确定')),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _DateTimeRow(
            label: '开始',
            value: _start,
            onDate: () => _pickDate(true),
            onTime: () => _pickTime(true),
          ),
          const SizedBox(height: 10),
          _DateTimeRow(
            label: '结束',
            value: _end,
            onDate: () => _pickDate(false),
            onTime: () => _pickTime(false),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error,
                style: TextStyle(fontSize: 12, color: colors.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.label,
    required this.value,
    required this.onDate,
    required this.onTime,
  });

  final String label;
  final DateTime value;
  final VoidCallback onDate;
  final VoidCallback onTime;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    String two(int number) => number.toString().padLeft(2, '0');
    final String date = '${value.year}-${two(value.month)}-${two(value.day)}';
    final String time = '${two(value.hour)}:${two(value.minute)}';

    return Row(
      children: <Widget>[
        SizedBox(
          width: 40,
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: TextButton(onPressed: onDate, child: Text(date)),
        ),
        Expanded(
          child: TextButton(onPressed: onTime, child: Text(time)),
        ),
      ],
    );
  }
}
