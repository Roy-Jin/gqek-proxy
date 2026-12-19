import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/widgets/app_states.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/json_read.dart';
import '../data/admin_common_api.dart';
import '../data/admin_student_api.dart';
import '../domain/admin_models.dart';

/// Student detail with report card and volunteer hours tabs, reusing the same
/// record endpoints as the admin H5 report card page.
class AdminStudentDetailPage extends ConsumerStatefulWidget {
  const AdminStudentDetailPage({
    super.key,
    required this.schoolId,
    required this.userId,
    this.studentName = '',
  });

  final String schoolId;
  final String userId;
  final String studentName;

  @override
  ConsumerState<AdminStudentDetailPage> createState() =>
      _AdminStudentDetailPageState();
}

class _AdminStudentDetailPageState
    extends ConsumerState<AdminStudentDetailPage> {
  late final PageController _pages = PageController();
  final ScrollController _detailScroll = ScrollController();
  final ScrollController _gradeScroll = ScrollController();
  final ScrollController _volunteerScroll = ScrollController();
  final TextEditingController _recordSearchController = TextEditingController();
  final TextEditingController _volunteerSearchController =
      TextEditingController();
  int _tabIndex = 0;
  bool _loading = true;
  String _error = '';
  String _recordKeyword = '';
  String _volunteerKeyword = '';
  String _recordTermFilter = '';
  String _recordTypeFilter = '';
  String _volunteerPeriodFilter = '';
  bool _recordAscending = false;
  bool _volunteerAscending = false;
  AdminReportStudent? _student;
  List<AdminReportYearStat> _stats = const <AdminReportYearStat>[];
  List<AdminReportRecord> _records = const <AdminReportRecord>[];
  List<AdminReportVolunteer> _volunteers = const <AdminReportVolunteer>[];
  List<AdminReportPrize> _prizes = const <AdminReportPrize>[];
  bool _standard = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _pages.dispose();
    _detailScroll.dispose();
    _gradeScroll.dispose();
    _volunteerScroll.dispose();
    _recordSearchController.dispose();
    _volunteerSearchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final AdminStudentApi api = ref.read(adminStudentApiProvider);
      final List<ApiResult?> results =
          await Future.wait<ApiResult?>(<Future<ApiResult?>>[
            api.reportStudent(schoolId: widget.schoolId, userId: widget.userId),
            api.reportStatistics(
              schoolId: widget.schoolId,
              userId: widget.userId,
            ),
            api.reportRecords(schoolId: widget.schoolId, userId: widget.userId),
            _optional(api.reportVolunteers(widget.userId)),
            _optional(api.reportCreditStandard(widget.userId)),
            _optional(api.reportPrizeApplies(widget.userId)),
          ]);
      if (!mounted) return;
      final List<Map<String, dynamic>> studentRows = adminList(results[0]!);
      final List<Map<String, dynamic>> statsRows = adminList(results[1]!);
      final List<Map<String, dynamic>> recordRows = adminList(results[2]!);
      final ApiResult? volunteerRes = results[3];
      setState(() {
        _student = studentRows.isEmpty
            ? const AdminReportStudent()
            : AdminReportStudent.fromJson(studentRows.first);
        _stats = statsRows
            .map(AdminReportYearStat.fromJson)
            .toList(growable: false);
        _records = recordRows
            .map(AdminReportRecord.fromJson)
            .toList(growable: false);
        _volunteers = volunteerRes == null
            ? const <AdminReportVolunteer>[]
            : _mapRows(
                volunteerRes,
              ).map(AdminReportVolunteer.fromJson).toList(growable: false);
        _standard = _truthy(results[4]);
        _prizes = _prizesOf(results[5]);
        _error = '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<ApiResult?> _optional(Future<ApiResult> call) async {
    try {
      final ApiResult result = await call;
      if (result.isSuccess || (result.code == null && result.data is List)) {
        return result;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Endpoints such as myVolunteerActivitiyInfoBase answer with a bare list.
  List<Map<String, dynamic>> _mapRows(ApiResult result) {
    final Object? body = result.data;
    if (body is List) return jsonMapList(body);
    return adminList(result);
  }

  bool _truthy(ApiResult? result) {
    final Object? value = result?.payload;
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final String text = value.trim().toLowerCase();
      return text.isNotEmpty &&
          text != 'false' &&
          text != '0' &&
          text != 'null';
    }
    if (value is List) return value.isNotEmpty;
    if (value is Map) return value.isNotEmpty;
    return true;
  }

  List<AdminReportPrize> _prizesOf(ApiResult? result) {
    if (result == null) return const <AdminReportPrize>[];
    List<Map<String, dynamic>> rows = const <Map<String, dynamic>>[];
    final Object? payload = result.payload;
    if (payload is Map) {
      final Object? list = payload['historyPrizeApplies'];
      if (list is List) rows = jsonMapList(list);
    }
    if (rows.isEmpty) rows = _mapRows(result);
    return rows.map(AdminReportPrize.fromJson).toList(growable: false);
  }

  String _hours(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  String _volunteerPeriod(String createTime) {
    final DateTime? date = DateTime.tryParse(createTime);
    if (date == null) return createTime;
    final int month = date.month;
    final String term = (month >= 9 || month == 1)
        ? '上学期'
        : (month >= 2 && month <= 6 ? '下学期' : '假期');
    return '${date.year}年度$term';
  }

  DateTime? _parseTime(String value) => DateTime.tryParse(value.trim());

  int _compareTime(String a, String b, {required bool ascending}) {
    final DateTime? left = _parseTime(a);
    final DateTime? right = _parseTime(b);
    if (left == null && right == null) return 0;
    if (left == null) return 1;
    if (right == null) return -1;
    final int cmp = left.compareTo(right);
    return ascending ? cmp : -cmp;
  }

  List<T> _sortByTime<T>(
    List<T> items,
    String Function(T item) timeOf, {
    required bool ascending,
  }) {
    final List<int> order = List<int>.generate(items.length, (int i) => i)
      ..sort((int a, int b) {
        final int cmp = _compareTime(
          timeOf(items[a]),
          timeOf(items[b]),
          ascending: ascending,
        );
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    return <T>[for (final int index in order) items[index]];
  }

  int get _recordFilterCount =>
      (_recordTermFilter.isNotEmpty ? 1 : 0) +
      (_recordTypeFilter.isNotEmpty ? 1 : 0);

  int get _volunteerFilterCount => _volunteerPeriodFilter.isNotEmpty ? 1 : 0;

  void _onRecordSearch(String value) {
    setState(() => _recordKeyword = value.trim());
  }

  void _onVolunteerSearch(String value) {
    setState(() => _volunteerKeyword = value.trim());
  }

  List<String> _recordTerms() {
    final Set<String> seen = <String>{};
    final List<String> terms = <String>[];
    for (final AdminReportRecord record in _sortByTime(
      _records,
      (AdminReportRecord item) => item.getTime,
      ascending: _recordAscending,
    )) {
      if (seen.add(record.termLabel)) terms.add(record.termLabel);
    }
    return terms;
  }

  List<String> _volunteerPeriods() {
    final Set<String> seen = <String>{};
    final List<String> periods = <String>[];
    for (final AdminReportVolunteer item in _sortByTime(
      _volunteers,
      (AdminReportVolunteer entry) => entry.createTime,
      ascending: _volunteerAscending,
    )) {
      final String period = _volunteerPeriod(item.createTime);
      if (seen.add(period)) periods.add(period);
    }
    return periods;
  }

  List<AdminReportRecord> _filteredRecords() {
    final String keyword = _recordKeyword.toLowerCase();
    final List<AdminReportRecord> sorted = _sortByTime(
      _records,
      (AdminReportRecord record) => record.getTime,
      ascending: _recordAscending,
    );
    if (_recordTermFilter.isEmpty &&
        _recordTypeFilter.isEmpty &&
        keyword.isEmpty) {
      return sorted;
    }
    return sorted
        .where((AdminReportRecord record) {
          if (_recordTermFilter.isNotEmpty &&
              record.termLabel != _recordTermFilter) {
            return false;
          }
          if (_recordTypeFilter == 'plus' && !record.isPlus) return false;
          if (_recordTypeFilter == 'minus' && record.isPlus) return false;
          if (keyword.isEmpty) return true;
          return record.classifyName.toLowerCase().contains(keyword) ||
              record.affirmDetail.toLowerCase().contains(keyword);
        })
        .toList(growable: false);
  }

  List<AdminReportVolunteer> _filteredVolunteers() {
    final String keyword = _volunteerKeyword.toLowerCase();
    final List<AdminReportVolunteer> sorted = _sortByTime(
      _volunteers,
      (AdminReportVolunteer item) => item.createTime,
      ascending: _volunteerAscending,
    );
    if (_volunteerPeriodFilter.isEmpty && keyword.isEmpty) return sorted;
    return sorted
        .where((AdminReportVolunteer item) {
          if (_volunteerPeriodFilter.isNotEmpty &&
              _volunteerPeriod(item.createTime) != _volunteerPeriodFilter) {
            return false;
          }
          if (keyword.isEmpty) return true;
          return item.activityName.toLowerCase().contains(keyword);
        })
        .toList(growable: false);
  }

  List<PopupMenuItem> _recordFilterItems() {
    final List<String> terms = _recordTerms();
    final String typeLabel = switch (_recordTypeFilter) {
      'plus' => '加分',
      'minus' => '扣分',
      _ => '全部',
    };
    return <PopupMenuItem>[
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: '学年学期',
        detail: _recordTermFilter.isEmpty ? '全部' : _recordTermFilter,
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: _recordTermFilter.isEmpty,
            onPressed: () => setState(() => _recordTermFilter = ''),
          ),
          for (final String term in terms)
            PopupMenuItem(
              label: term,
              checked: _recordTermFilter == term,
              onPressed: () => setState(() => _recordTermFilter = term),
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.status,
        label: '加减类型',
        detail: typeLabel,
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: _recordTypeFilter.isEmpty,
            onPressed: () => setState(() => _recordTypeFilter = ''),
          ),
          PopupMenuItem(
            label: '加分',
            checked: _recordTypeFilter == 'plus',
            onPressed: () => setState(() => _recordTypeFilter = 'plus'),
          ),
          PopupMenuItem(
            label: '扣分',
            checked: _recordTypeFilter == 'minus',
            onPressed: () => setState(() => _recordTypeFilter = 'minus'),
          ),
        ],
      ),
      if (_recordFilterCount > 0)
        PopupMenuItem(
          glyph: AppGlyphs.reset,
          label: '清除筛选',
          detail: '$_recordFilterCount 项',
          onPressed: () => setState(() {
            _recordTermFilter = '';
            _recordTypeFilter = '';
          }),
        ),
    ];
  }

  List<PopupMenuItem> _volunteerFilterItems() {
    final List<String> periods = _volunteerPeriods();
    return <PopupMenuItem>[
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: '学年时段',
        detail: _volunteerPeriodFilter.isEmpty ? '全部' : _volunteerPeriodFilter,
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: _volunteerPeriodFilter.isEmpty,
            onPressed: () => setState(() => _volunteerPeriodFilter = ''),
          ),
          for (final String period in periods)
            PopupMenuItem(
              label: period,
              checked: _volunteerPeriodFilter == period,
              onPressed: () => setState(() => _volunteerPeriodFilter = period),
            ),
        ],
      ),
      if (_volunteerFilterCount > 0)
        PopupMenuItem(
          glyph: AppGlyphs.reset,
          label: '清除筛选',
          detail: '$_volunteerFilterCount 项',
          onPressed: () => setState(() => _volunteerPeriodFilter = ''),
        ),
    ];
  }

  void _selectTab(int index) {
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _scrollToTop() {
    final ScrollController controller = switch (_tabIndex) {
      0 => _detailScroll,
      1 => _gradeScroll,
      _ => _volunteerScroll,
    };
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const AppSubpageScaffold(
        title: '学生详情',
        body: Center(child: ActivityIndicator()),
      );
    }
    if (_error.isNotEmpty) {
      return AppSubpageScaffold(
        title: '学生详情',
        body: Center(
          child: AppErrorState(message: _error, onRetry: _load),
        ),
      );
    }
    final AdminReportStudent student = _student ?? const AdminReportStudent();
    final double totalHours = _stats.fold<double>(
      0,
      (double sum, AdminReportYearStat item) => sum + item.classHourTotal,
    );
    final double totalCredits = _stats.fold<double>(
      0,
      (double sum, AdminReportYearStat item) => sum + item.creditHourTotal,
    );
    final double totalVolunteer = _volunteers.fold<double>(
      0,
      (double sum, AdminReportVolunteer item) => sum + item.serviceTime,
    );
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return AppSubpageScaffold(
      title: '学生详情',
      onTitleTap: _scrollToTop,
      body: Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page + safe.left,
              context.appBarInset + 4,
              AppSpacing.page + safe.right,
              0,
            ),
            child: AppTabStrip(
              controller: _pages,
              labels: const <String>['详细信息', '成绩单', '志愿时长'],
              selected: _tabIndex,
              onSelected: _selectTab,
            ),
          ),
          const SizedBox(height: 8),
          if (_tabIndex > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page + safe.left,
                0,
                AppSpacing.page + safe.right,
                0,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: _searchField(context)),
                  const SizedBox(width: 8),
                  _sortButton(context),
                  _filterButton(context),
                ],
              ),
            ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (int index) {
                if (_tabIndex != index) setState(() => _tabIndex = index);
              },
              children: <Widget>[
                _tabList(
                  safe,
                  controller: _detailScroll,
                  children: <Widget>[_profileCard(context, student)],
                ),
                _tabList(
                  safe,
                  controller: _gradeScroll,
                  children: <Widget>[
                    _overviewSection(context, totalHours, totalCredits),
                    ..._recordSections(context),
                    if (_prizes.isNotEmpty) _prizesSection(context),
                  ],
                ),
                _tabList(
                  safe,
                  controller: _volunteerScroll,
                  children: <Widget>[
                    _volunteerSummary(context, totalVolunteer),
                    ..._volunteerSections(context),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (_tabIndex == 1) {
      return SearchField(
        key: const ValueKey<String>('admin-detail-record-search'),
        controller: _recordSearchController,
        hintText: '搜索认定分类或明细',
        fill: colors.surfaceContainerHigh,
        height: 40,
        onChanged: _onRecordSearch,
      );
    }
    return SearchField(
      key: const ValueKey<String>('admin-detail-volunteer-search'),
      controller: _volunteerSearchController,
      hintText: '搜索志愿活动名称',
      fill: colors.surfaceContainerHigh,
      height: 40,
      onChanged: _onVolunteerSearch,
    );
  }

  Widget _sortButton(BuildContext context) {
    final bool ascending = _tabIndex == 1
        ? _recordAscending
        : _volunteerAscending;
    return AppBarIconButton(
      icon: GlyphIcon(
        ascending ? AppGlyphs.arrowUp : AppGlyphs.arrowDown,
        size: 22,
      ),
      tooltip: ascending ? '时间升序，点击切换为降序' : '时间降序，点击切换为升序',
      onPressed: () {
        setState(() {
          if (_tabIndex == 1) {
            _recordAscending = !_recordAscending;
          } else {
            _volunteerAscending = !_volunteerAscending;
          }
        });
      },
    );
  }

  Widget _filterButton(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final int active = _tabIndex == 1
        ? _recordFilterCount
        : _volunteerFilterCount;
    return PopupAnchor(
      targetBuilder: (PopupOpen open) => AppBarIconButton(
        icon: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            const GlyphIcon(AppGlyphs.filter, size: 22),
            if (active > 0)
              Positioned(
                right: -5,
                top: -5,
                child: Container(
                  width: 14,
                  height: 14,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$active',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: colors.onPrimary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        tooltip: '筛选',
        onPressed: open,
      ),
      popupBuilder: (BuildContext popupContext) => PopupMenu(
        items: _tabIndex == 1 ? _recordFilterItems() : _volunteerFilterItems(),
      ),
    );
  }

  Widget _tabList(
    EdgeInsets safe, {
    required ScrollController controller,
    required List<Widget> children,
  }) {
    return ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page + safe.left,
        12,
        AppSpacing.page + safe.right,
        24 + safe.bottom,
      ),
      children: children,
    );
  }

  Widget _profileCard(BuildContext context, AdminReportStudent student) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<AdminDictItem> identityDict =
        ref.watch(adminDictProvider('user_identity')).value ??
        const <AdminDictItem>[];
    final String name = student.nickName.isNotEmpty
        ? student.nickName
        : (widget.studentName.isEmpty ? '学生详情' : widget.studentName);
    final String sex = switch (student.sex) {
      '0' => '男',
      '1' => '女',
      '' => '—',
      _ => '未知',
    };
    final String identity = adminDictLabel(identityDict, student.identity);
    final String subtitle = <String>[
      student.collegeName,
      student.majorName,
      student.className,
    ].where((String item) => item.isNotEmpty).join(' · ');
    final List<({String label, String value})> info =
        <({String label, String value})>[
          (label: '学号', value: student.userName),
          (label: '年级', value: student.grade),
          (label: '性别', value: sex),
          (label: '政治面貌', value: identity),
          (label: '院系', value: student.collegeName),
          (label: '专业', value: student.majorName),
          (label: '班级', value: student.className),
        ];
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIconBadge(
                icon: const Icon(LucideIcons.circleUser, size: 26),
                size: 50,
                background: colors.primaryContainer,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle.isEmpty ? '暂无学籍信息' : subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: colors.onSurface.withValues(alpha: 0.06)),
          const SizedBox(height: 14),
          for (int i = 0; i < info.length; i += 2)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: _InfoPair(
                      label: info[i].label,
                      value: info[i].value,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < info.length
                        ? _InfoPair(
                            label: info[i + 1].label,
                            value: info[i + 1].value,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _overviewSection(
    BuildContext context,
    double totalHours,
    double totalCredits,
  ) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppSection(
      title: '赣青二课总成绩',
      icon: const Icon(LucideIcons.award),
      items: <Widget>[
        AppSectionRow(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '已获得',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Text(
                            _hours(totalHours),
                            style: TextStyle(
                              fontSize: 24,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 1),
                            child: Text(
                              '学时（=${_hours(totalCredits)} 学分）',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppPill(
                  label: _standard ? '达标' : '不达标',
                  background: _standard
                      ? colors.successContainer
                      : colors.warningContainer,
                  foreground: _standard
                      ? colors.onSuccessContainer
                      : colors.onWarningContainer,
                ),
              ],
            ),
          ),
        ),
        for (final AdminReportYearStat stat in _stats)
          AppListRow(
            title: '${stat.yearName.isEmpty ? '—' : stat.yearName}学年',
            trailing: Text(
              '${_hours(stat.classHourTotal)} 学时',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  double _recordSum(List<AdminReportRecord> records) {
    return records.fold<double>(
      0,
      (double sum, AdminReportRecord record) =>
          sum + (record.isPlus ? record.classHour : -record.classHour),
    );
  }

  Widget _recordRow(BuildContext context, AdminReportRecord record) {
    final ColorScheme colors = ColorScheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                record.classifyName.isEmpty ? '未分类' : record.classifyName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (record.affirmDetail.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  record.affirmDetail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (record.getTime.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  record.getTime,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${record.isPlus ? '+' : '-'} ${_hours(record.classHour)} 学时',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: record.isPlus ? colors.success : colors.error,
          ),
        ),
      ],
    );
  }

  List<Widget> _recordSections(BuildContext context) {
    if (_records.isEmpty) {
      return <Widget>[
        const AppSection(
          title: '认定明细',
          icon: Icon(LucideIcons.fileText),
          items: <Widget>[AppListRow(title: '暂无认定明细')],
        ),
      ];
    }
    final List<AdminReportRecord> filtered = _filteredRecords();
    if (filtered.isEmpty) {
      return <Widget>[
        const AppSection(
          title: '认定明细',
          icon: Icon(LucideIcons.fileText),
          items: <Widget>[AppListRow(title: '没有找到符合条件的认定明细')],
        ),
      ];
    }
    return <Widget>[
      AppSection(
        title: '认定明细',
        icon: const Icon(LucideIcons.fileText),
        caption:
            '共 ${filtered.length} 条记录 · ${_hours(_recordSum(filtered))} 学时',
        items: <Widget>[
          for (final AdminReportRecord record in filtered)
            AppSectionRow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: _recordRow(context, record),
              ),
            ),
        ],
      ),
    ];
  }

  Widget _volunteerSummary(BuildContext context, double totalVolunteer) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: <Widget>[
          AppIconBadge(
            icon: const Icon(LucideIcons.heartHandshake, size: 24),
            size: 48,
            background: colors.primaryContainer,
            color: colors.onPrimaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '累计志愿时长',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      _hours(totalVolunteer),
                      style: TextStyle(
                        fontSize: 26,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: Text(
                        '小时',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _prizesSection(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppSection(
      title: '奖项申报记录',
      icon: const Icon(LucideIcons.trophy),
      items: <Widget>[
        for (final AdminReportPrize prize in _prizes)
          AppSectionRow(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          prize.prizeName.isEmpty
                              ? (prize.projectName.isEmpty
                                    ? '未命名奖项'
                                    : prize.projectName)
                              : prize.prizeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '+${_hours(prize.getHours)} 学时',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.success,
                        ),
                      ),
                    ],
                  ),
                  if (prize.projectName.isNotEmpty &&
                      prize.prizeName.isNotEmpty)
                    _metaLine(context, '项目名称', prize.projectName),
                  if (prize.distributionTime.isNotEmpty)
                    _metaLine(context, '获奖时间', prize.distributionTime),
                  _metaLine(
                    context,
                    '关联活动',
                    prize.activityName.isEmpty ? '暂无关联活动' : prize.activityName,
                  ),
                  _metaLine(
                    context,
                    '荣誉名称',
                    prize.remark.isEmpty ? '无' : prize.remark,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _volunteerSections(BuildContext context) {
    if (_volunteers.isEmpty) {
      return <Widget>[
        const AppSection(
          title: '志愿服务活动明细',
          icon: Icon(LucideIcons.heartHandshake),
          items: <Widget>[AppListRow(title: '暂无志愿服务活动记录')],
        ),
      ];
    }
    final List<AdminReportVolunteer> filtered = _filteredVolunteers();
    if (filtered.isEmpty) {
      return <Widget>[
        const AppSection(
          title: '志愿服务活动明细',
          icon: Icon(LucideIcons.heartHandshake),
          items: <Widget>[AppListRow(title: '没有找到符合条件的志愿活动')],
        ),
      ];
    }
    final double totalHours = filtered.fold<double>(
      0,
      (double sum, AdminReportVolunteer item) => sum + item.serviceTime,
    );
    return <Widget>[
      AppSection(
        title: '志愿服务活动明细',
        icon: const Icon(LucideIcons.heartHandshake),
        caption: '共 ${filtered.length} 项活动 · ${_hours(totalHours)} 小时',
        items: <Widget>[
          for (final AdminReportVolunteer item in filtered)
            AppSectionRow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: _volunteerRow(context, item),
              ),
            ),
        ],
      ),
    ];
  }

  Widget _volunteerRow(BuildContext context, AdminReportVolunteer item) {
    final ColorScheme colors = ColorScheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.activityName.isEmpty ? '未命名活动' : item.activityName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
              if (item.createTime.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  item.createTime,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${_hours(item.serviceTime)} 小时',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _metaLine(BuildContext context, String label, String value) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(
              text: '$label：',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: TextStyle(color: colors.onSurface),
            ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, height: 1.4),
      ),
    );
  }
}

class _InfoPair extends StatelessWidget {
  const _InfoPair({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value.trim().isEmpty ? '—' : value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w500,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }
}
