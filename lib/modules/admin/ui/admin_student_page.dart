import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/keyed_animated_list.dart';
import '../../../core/utils/error_message.dart';
import '../../activity/ui/widgets/create_activity_pickers.dart';
import '../../settings/state/settings_controller.dart';
import '../data/admin_common_api.dart';
import '../data/admin_student_api.dart';
import '../domain/admin_dicts.dart';
import '../domain/admin_models.dart';
import 'widgets/admin_widgets.dart';

/// Student management. Mirrors the non-admin list pages: the same scaffold,
/// popover filters, swipe-refresh and pull-to-refresh behaviour, and cards.
class AdminStudentPage extends ConsumerStatefulWidget {
  const AdminStudentPage({super.key});

  @override
  ConsumerState<AdminStudentPage> createState() => _AdminStudentPageState();
}

class _StudentFilters {
  const _StudentFilters({
    this.phonenumber = '',
    this.status = '',
    this.collegeId = '',
    this.collegeName = '',
    this.majorId = '',
    this.majorName = '',
    this.classId = '',
    this.className = '',
    this.grade = '',
    this.beginTime = '',
    this.endTime = '',
    this.rangeLabel = '',
  });

  final String phonenumber;
  final String status;
  final String collegeId;
  final String collegeName;
  final String majorId;
  final String majorName;
  final String classId;
  final String className;
  final String grade;
  final String beginTime;
  final String endTime;
  final String rangeLabel;

  int get activeCount =>
      (phonenumber.isNotEmpty ? 1 : 0) +
      (status.isNotEmpty ? 1 : 0) +
      (collegeId.isNotEmpty ? 1 : 0) +
      (majorId.isNotEmpty ? 1 : 0) +
      (classId.isNotEmpty ? 1 : 0) +
      (grade.isNotEmpty ? 1 : 0) +
      (beginTime.isNotEmpty ? 1 : 0);

  _StudentFilters copyWith({
    String? phonenumber,
    String? status,
    String? collegeId,
    String? collegeName,
    String? majorId,
    String? majorName,
    String? classId,
    String? className,
    String? grade,
    String? beginTime,
    String? endTime,
    String? rangeLabel,
  }) {
    return _StudentFilters(
      phonenumber: phonenumber ?? this.phonenumber,
      status: status ?? this.status,
      collegeId: collegeId ?? this.collegeId,
      collegeName: collegeName ?? this.collegeName,
      majorId: majorId ?? this.majorId,
      majorName: majorName ?? this.majorName,
      classId: classId ?? this.classId,
      className: className ?? this.className,
      grade: grade ?? this.grade,
      beginTime: beginTime ?? this.beginTime,
      endTime: endTime ?? this.endTime,
      rangeLabel: rangeLabel ?? this.rangeLabel,
    );
  }

  bool sameAs(_StudentFilters other) {
    return phonenumber == other.phonenumber &&
        status == other.status &&
        collegeId == other.collegeId &&
        majorId == other.majorId &&
        classId == other.classId &&
        grade == other.grade &&
        beginTime == other.beginTime &&
        endTime == other.endTime &&
        rangeLabel == other.rangeLabel;
  }
}

class _StudentEntry {
  const _StudentEntry.item(this.row) : footer = false;
  const _StudentEntry.footer() : row = null, footer = true;

  final AdminStudentRow? row;
  final bool footer;

  String get key => footer ? '__footer__' : 'student:${row?.userId ?? ''}';
}

class _AdminStudentPageState extends ConsumerState<AdminStudentPage> {
  static const int _pageSize = 10;

  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  String _keyword = '';
  _StudentFilters _filters = const _StudentFilters();
  bool _searched = false;

  List<AdminStudentRow> _rows = const <AdminStudentRow>[];
  List<_StudentEntry> _entries = const <_StudentEntry>[_StudentEntry.footer()];
  int _pageNum = 1;
  int _total = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _noMore = false;
  String _error = '';
  String _loadMoreError = '';
  int _seq = 0;
  DateTime? _lastLoaded;

  List<AdminDictItem> _grades = const <AdminDictItem>[];
  List<AdminCollegeOption> _colleges = const <AdminCollegeOption>[];
  List<AdminMajorOption> _majors = const <AdminMajorOption>[];

  AdminStudentApi get _api => ref.read(adminStudentApiProvider);

  String get _schoolId => adminSchoolId(ref);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(_loadOptions());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchController.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 320) {
      _loadMore();
    }
  }

  void _rebuildEntries() {
    _entries = <_StudentEntry>[
      for (final AdminStudentRow row in _rows) _StudentEntry.item(row),
      const _StudentEntry.footer(),
    ];
  }

  Future<void> _loadOptions() async {
    try {
      final List<AdminDictItem> grades = await ref.read(
        adminDictProvider('grade_type').future,
      );
      if (mounted) setState(() => _grades = grades);
    } catch (_) {
      // The grade choices simply stay empty when the dictionary lookup fails.
    }
    await _loadColleges();
  }

  Future<void> _loadColleges() async {
    try {
      final List<AdminCollegeOption> list = await ref
          .read(adminCommonApiProvider)
          .fetchColleges(_schoolId);
      if (mounted) setState(() => _colleges = list);
    } catch (_) {
      // Filters stay usable without the college lookup.
    }
  }

  Future<void> _loadMajors(String collegeId) async {
    try {
      final List<AdminMajorOption> list = await ref
          .read(adminCommonApiProvider)
          .fetchMajors(collegeId);
      if (mounted && collegeId == _filters.collegeId) {
        setState(() => _majors = list);
      }
    } catch (_) {
      // The major list stays empty when the lookup fails.
    }
  }

  /// Manual refresh: the progress line lives outside the page state, so
  /// showing it does not rebuild the list. Automatic refreshes stay silent.
  Future<void> _refreshManually() async {
    if (_refreshing.value) return;
    _refreshing.value = true;
    if (!_searched) {
      setState(() => _searched = true);
    }
    try {
      await _reload(silent: _rows.isNotEmpty);
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  Future<void> _pullRefresh() => _refreshManually();

  void _autoRefresh(bool force) {
    if (_refreshing.value || !_searched) return;
    final DateTime? last = _lastLoaded;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 30)) {
      return;
    }
    unawaited(_reload(silent: _rows.isNotEmpty));
  }

  Future<void> _reload({bool silent = false}) async {
    final int seq = ++_seq;
    _loadMoreError = '';
    if (!silent) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    try {
      final ApiResult response = await _api.list(
        pageNum: 1,
        pageSize: _pageSize,
        userName: _keyword,
        phonenumber: _filters.phonenumber,
        status: _filters.status,
        schoolId: _schoolId,
        collegeId: _filters.collegeId,
        majorId: _filters.majorId,
        classId: _filters.classId,
        grade: _filters.grade,
        beginTime: _filters.beginTime,
        endTime: _filters.endTime,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      final List<AdminStudentRow> rows = adminList(
        response,
      ).map(AdminStudentRow.fromJson).toList(growable: false);
      setState(() {
        _rows = rows;
        _total = adminTotal(response);
        _pageNum = 1;
        _noMore =
            rows.length < _pageSize || (_total > 0 && rows.length >= _total);
        _error = '';
        _lastLoaded = DateTime.now();
        _rebuildEntries();
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      if (_rows.isEmpty) {
        setState(() => _error = errorMessage(error));
      } else {
        ToastService.error(errorMessage(error));
      }
    } finally {
      if (mounted && seq == _seq) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _noMore || !_searched) return;
    final int seq = _seq;
    setState(() {
      _loadingMore = true;
      _loadMoreError = '';
    });
    try {
      final int nextPage = _pageNum + 1;
      final ApiResult response = await _api.list(
        pageNum: nextPage,
        pageSize: _pageSize,
        userName: _keyword,
        phonenumber: _filters.phonenumber,
        status: _filters.status,
        schoolId: _schoolId,
        collegeId: _filters.collegeId,
        majorId: _filters.majorId,
        classId: _filters.classId,
        grade: _filters.grade,
        beginTime: _filters.beginTime,
        endTime: _filters.endTime,
      );
      if (!mounted || seq != _seq) return;
      response.ensureSuccess();
      final List<AdminStudentRow> more = adminList(
        response,
      ).map(AdminStudentRow.fromJson).toList(growable: false);
      setState(() {
        final Set<String> seen = _rows
            .map((AdminStudentRow item) => item.userId)
            .toSet();
        _rows = <AdminStudentRow>[
          ..._rows,
          ...more.where((AdminStudentRow item) => !seen.contains(item.userId)),
        ];
        _pageNum = nextPage;
        _noMore = more.length < _pageSize;
        _rebuildEntries();
      });
    } catch (error) {
      if (mounted) setState(() => _loadMoreError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _submitSearch() {
    final String next = _searchController.text.trim();
    if (_searched && next == _keyword) return;
    setState(() {
      _keyword = next;
      _searched = true;
    });
    unawaited(_reload(silent: _rows.isNotEmpty));
  }

  /// Clearing the field (clear button or backspace) drops an applied keyword
  /// and shows the unfiltered list again.
  void _onSearchChanged(String value) {
    if (value.isNotEmpty || _keyword.isEmpty) return;
    setState(() {
      _keyword = '';
      _searched = true;
    });
    unawaited(_reload(silent: _rows.isNotEmpty));
  }

  void _applyFilters(_StudentFilters next) {
    if (next.sameAs(_filters)) return;
    setState(() {
      _filters = next;
      _searched = true;
    });
    unawaited(_reload(silent: _rows.isNotEmpty));
  }

  Future<void> _pickPhone() async {
    final String? value = await showAdminInputDialog(
      context,
      title: '手机号',
      initial: _filters.phonenumber,
      hint: '输入完整或部分手机号',
      confirmText: '确定',
    );
    if (value == null || !mounted) return;
    _applyFilters(_filters.copyWith(phonenumber: value.trim()));
  }

  Future<void> _pickClass() async {
    final AdminClassOption? picked = await showAdminClassPicker(
      context,
      schoolId: _schoolId,
    );
    if (picked == null || !mounted) return;
    _applyFilters(
      _filters.copyWith(classId: picked.classId, className: picked.className),
    );
  }

  Future<void> _pickRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRangeValue? picked = await showDateTimeRangeDialog(
      context,
      title: '创建时间',
      initialStart: _filters.beginTime.isNotEmpty
          ? (DateTime.tryParse(_filters.beginTime) ?? now)
          : now,
      initialEnd: _filters.endTime.isNotEmpty
          ? (DateTime.tryParse(_filters.endTime) ??
                now.add(const Duration(days: 1)))
          : now.add(const Duration(days: 1)),
    );
    if (picked == null || !mounted) return;
    final String begin = formatActivityDateTime(picked.start);
    final String end = formatActivityDateTime(picked.end);
    _applyFilters(
      _filters.copyWith(
        beginTime: begin,
        endTime: end,
        rangeLabel: '${begin.substring(0, 10)} ~ ${end.substring(0, 10)}',
      ),
    );
  }

  String _statusLabel(String value, List<AdminDictItem> dict) {
    for (final AdminDictItem item in dict) {
      if (item.value == value) return item.label;
    }
    return value;
  }

  String _gradeLabel(String value) {
    for (final AdminDictItem item in _grades) {
      if (item.value == value) return item.label;
    }
    return value;
  }

  String _orAll(String value) => value.isEmpty ? '全部' : value;

  List<PopupMenuItem> _filterItems(List<AdminDictItem> statusDict) {
    final _StudentFilters filters = _filters;
    final int count = filters.activeCount;
    return <PopupMenuItem>[
      PopupMenuItem(
        glyph: AppGlyphs.filter,
        label: '状态',
        detail: _orAll(_statusLabel(filters.status, statusDict)),
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: filters.status.isEmpty,
            onPressed: () => _applyFilters(filters.copyWith(status: '')),
          ),
          for (final AdminDictItem item in statusDict)
            PopupMenuItem(
              label: item.label,
              checked: filters.status == item.value,
              onPressed: () =>
                  _applyFilters(filters.copyWith(status: item.value)),
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.profiles,
        label: '院系',
        detail: _orAll(filters.collegeName),
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: filters.collegeId.isEmpty,
            onPressed: () => _applyFilters(
              filters.copyWith(
                collegeId: '',
                collegeName: '',
                majorId: '',
                majorName: '',
              ),
            ),
          ),
          for (final AdminCollegeOption option in _colleges)
            PopupMenuItem(
              label: option.collegeName,
              checked: filters.collegeId == option.collegeId,
              onPressed: () {
                setState(() => _majors = const <AdminMajorOption>[]);
                _applyFilters(
                  filters.copyWith(
                    collegeId: option.collegeId,
                    collegeName: option.collegeName,
                    majorId: '',
                    majorName: '',
                  ),
                );
                unawaited(_loadMajors(option.collegeId));
              },
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.certificate,
        label: '专业',
        detail: _orAll(filters.majorName),
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: filters.majorId.isEmpty,
            onPressed: () =>
                _applyFilters(filters.copyWith(majorId: '', majorName: '')),
          ),
          for (final AdminMajorOption option in _majors)
            PopupMenuItem(
              label: option.majorName,
              checked: filters.majorId == option.majorId,
              onPressed: () => _applyFilters(
                filters.copyWith(
                  majorId: option.majorId,
                  majorName: option.majorName,
                ),
              ),
            ),
          if (filters.collegeId.isNotEmpty && _majors.isEmpty)
            const PopupMenuItem(label: '暂无可选专业'),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.nodeGroup,
        label: '班级',
        detail: _orAll(filters.className),
        onPressed: _pickClass,
      ),
      PopupMenuItem(
        glyph: AppGlyphs.logs,
        label: '年级',
        detail: _orAll(_gradeLabel(filters.grade)),
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: filters.grade.isEmpty,
            onPressed: () => _applyFilters(filters.copyWith(grade: '')),
          ),
          for (final AdminDictItem item in _grades)
            PopupMenuItem(
              label: item.label,
              checked: filters.grade == item.value,
              onPressed: () =>
                  _applyFilters(filters.copyWith(grade: item.value)),
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: '创建时间',
        detail: _orAll(filters.rangeLabel),
        onPressed: _pickRange,
      ),
      PopupMenuItem(
        glyph: AppGlyphs.connections,
        label: '手机号',
        detail: _orAll(filters.phonenumber),
        onPressed: _pickPhone,
      ),
      if (count > 0)
        PopupMenuItem(
          glyph: AppGlyphs.reset,
          label: '清除筛选',
          detail: '$count 项',
          onPressed: () => _applyFilters(const _StudentFilters()),
        ),
    ];
  }

  Future<void> _openForm(AdminStudentRow row) async {
    final bool? saved = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.92,
        child: SafeArea(
          top: true,
          bottom: false,
          child: _StudentFormSheet(row: row, schoolId: _schoolId),
        ),
      ),
    );
    if (saved == true && mounted) {
      ToastService.success('学生信息已更新');
      await _reload(silent: true);
    }
  }

  Future<void> _resetPassword(AdminStudentRow row) async {
    final String? password = await showAdminInputDialog(
      context,
      title: '重置密码',
      message: '为「${row.nickName.isEmpty ? row.userName : row.nickName}」设置新密码',
      hint: '请输入新密码',
      confirmText: '确认重置',
    );
    if (password == null || !mounted) return;
    if (password.trim().length < 6) {
      ToastService.error('密码长度不能少于 6 位');
      return;
    }
    try {
      final ApiResult result = await _api.resetPassword(
        userId: row.userId,
        userType: row.userType.isEmpty ? '1' : row.userType,
        password: password.trim(),
      );
      result.ensureSuccess();
      ToastService.success('密码已重置');
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _openActions(AdminStudentRow row) async {
    final String? picked = await showAdminActionSheet(
      context,
      title: row.nickName.isEmpty ? row.userName : row.nickName,
      actions: const <AdminAction>[
        AdminAction(
          label: '修改信息',
          value: 'edit',
          icon: GlyphIcon(AppGlyphs.edit, size: 18),
        ),
        AdminAction(
          label: '重置密码',
          value: 'password',
          icon: GlyphIcon(AppGlyphs.lock, size: 18),
        ),
      ],
    );
    if (picked == null || !mounted) return;
    if (picked == 'edit') {
      await _openForm(row);
    } else if (picked == 'password') {
      await _resetPassword(row);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final bool pullRefresh = ref.watch(
      settingsProvider.select(
        (SettingsState value) =>
            value.manualRefreshMode == ManualRefreshMode.pull,
      ),
    );
    final List<AdminDictItem> statusDict =
        ref.watch(adminDictProvider('sys_status')).value ??
        AdminDicts.sysStatus;
    final int activeFilters = _filters.activeCount;
    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: _autoRefresh,
      child: AppSubpageScaffold(
        title: '学生管理',
        actions: <Widget>[
          PopupAnchor(
            targetBuilder: (PopupOpen open) => AppBarIconButton(
              icon: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  const GlyphIcon(AppGlyphs.filter, size: 22),
                  if (activeFilters > 0)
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
                          '$activeFilters',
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
            popupBuilder: (BuildContext popupContext) =>
                PopupMenu(items: _filterItems(statusDict)),
          ),
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: _refreshManually,
            ),
        ],
        body: Column(
          children: <Widget>[
            Stack(
              children: <Widget>[
                SizedBox(height: context.appBarInset + 8),
                Positioned(
                  left: 0,
                  right: 0,
                  top: context.appBarInset,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _refreshing,
                    builder:
                        (BuildContext context, bool refreshing, Widget? _) {
                          return refreshing
                              ? const AppRefreshProgress()
                              : const SizedBox.shrink();
                        },
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: SearchField(
                controller: _searchController,
                hintText: '搜索姓名或学号',
                fill: colors.surfaceContainerHigh,
                height: 40,
                onChanged: _onSearchChanged,
                onSubmitted: _submitSearch,
              ),
            ),
            Expanded(child: _buildBody(pullRefresh, statusDict)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool pullRefresh, List<AdminDictItem> statusDict) {
    final Widget list;
    if (!_searched && _rows.isEmpty) {
      list = CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: AppStateView(
                icon: const GlyphIcon(AppGlyphs.search, size: 30),
                title: '搜索学生信息',
                description: '输入姓名、学号或设置筛选条件后搜索',
              ),
            ),
          ),
        ],
      );
    } else if (_rows.isEmpty) {
      list = CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: _buildEmptySlivers(),
      );
    } else {
      list = KeyedAnimatedList<_StudentEntry>(
        items: _entries,
        keyOf: (_StudentEntry entry) => entry.key,
        controller: _scroll,
        estimatedItemExtent: 112,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        itemBuilder: (BuildContext context, _StudentEntry entry) {
          if (entry.footer) {
            return _Footer(
              loadingMore: _loadingMore,
              error: _loadMoreError,
              noMore: _noMore,
              total: _total,
              onRetry: _loadMore,
            );
          }
          final AdminStudentRow row = entry.row!;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.gap),
            child: _StudentCard(
              key: ValueKey<String>('admin-student-${row.userId}'),
              row: row,
              statusLabel: adminDictLabel(statusDict, row.status),
              onTap: () => _openActions(row),
            ),
          );
        },
      );
    }
    return PullToRefresh(
      enabled: pullRefresh,
      onRefresh: _pullRefresh,
      child: list,
    );
  }

  List<Widget> _buildEmptySlivers() {
    if (_loading) {
      return <Widget>[
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: ActivityIndicator()),
        ),
      ];
    }
    if (_error.isNotEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 40),
            child: AppStateView(
              title: '加载失败',
              description: _error,
              icon: const GlyphIcon(AppGlyphs.cloudDownload, size: 30),
              action: TonalButton(label: '重新加载', onPressed: () => _reload()),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ];
    }
    final bool narrowed = _filters.activeCount > 0 || _keyword.isNotEmpty;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppStateView(
            icon: const GlyphIcon(AppGlyphs.profiles, size: 30),
            title: '没有找到符合条件的学生',
            description: narrowed ? '换个关键词或筛选条件试试' : null,
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 120)),
    ];
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({
    super.key,
    required this.row,
    required this.statusLabel,
    required this.onTap,
  });

  final AdminStudentRow row;
  final String statusLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String name = row.nickName.isEmpty
        ? (row.userName.isEmpty ? '未命名学生' : row.userName)
        : row.nickName;
    final String program = <String>[
      row.collegeName,
      row.majorName,
      row.className,
    ].where((String item) => item.isNotEmpty).join(' · ');
    final String studentNo = row.userName.isEmpty ? '—' : row.userName;
    final String integrity = row.integrityValue.isEmpty
        ? '—'
        : row.integrityValue;
    final String hours = row.hours.isEmpty ? '—' : row.hours;
    final String score = row.score.isEmpty ? '—' : row.score;
    final Color avatarBackground = row.isNormal
        ? colors.primaryContainer
        : colors.surfaceContainerHighest;
    final Color avatarForeground = row.isNormal
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    return AppCard(
      padding: const EdgeInsets.all(10),
      clip: true,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppIconBadge(
            icon: const GlyphIcon(AppGlyphs.account, size: 24),
            size: 54,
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
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppPill(
                      label: statusLabel,
                      background: avatarBackground,
                      foreground: avatarForeground,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    GlyphIcon(
                      AppGlyphs.profiles,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '学号 $studentNo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (program.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    program,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  '诚信值 $integrity  ·  学时 $hours  ·  学分 $score',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.loadingMore,
    required this.error,
    required this.noMore,
    required this.total,
    required this.onRetry,
  });

  final bool loadingMore;
  final String error;
  final bool noMore;
  final int total;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (error.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Column(
          children: <Widget>[
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: colors.error),
            ),
            const SizedBox(height: 4),
            TonalButton(label: '点此重试', onPressed: onRetry),
          ],
        ),
      );
    }
    if (noMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            '共 $total 名学生 · 没有更多了',
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}

class _StudentFormSheet extends ConsumerStatefulWidget {
  const _StudentFormSheet({required this.row, required this.schoolId});

  final AdminStudentRow row;
  final String schoolId;

  @override
  ConsumerState<_StudentFormSheet> createState() => _StudentFormSheetState();
}

class _StudentFormSheetState extends ConsumerState<_StudentFormSheet> {
  final TextEditingController _nickName = TextEditingController();
  final TextEditingController _userName = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _qq = TextEditingController();
  final TextEditingController _wx = TextEditingController();
  AdminClassOption? _class;
  String _sex = '0';
  String _nation = '1';
  String _identity = '0';
  String _status = '0';
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final AdminStudentRow row = widget.row;
    _nickName.text = row.nickName;
    _userName.text = row.userName;
    _phone.text = row.phonenumber;
    _email.text = row.email;
    _qq.text = row.qqAccount;
    _wx.text = row.wxAccount;
    _sex = row.sex.isEmpty ? '0' : row.sex;
    _nation = row.nation.isEmpty ? '1' : row.nation;
    _identity = row.identity.isEmpty ? '0' : row.identity;
    _status = row.status.isEmpty ? '1' : row.status;
    if (row.classId.isNotEmpty) {
      _class = AdminClassOption(
        classId: row.classId,
        className: row.className.isEmpty ? row.classId : row.className,
      );
    }
  }

  @override
  void dispose() {
    for (final TextEditingController controller in <TextEditingController>[
      _nickName,
      _userName,
      _phone,
      _email,
      _qq,
      _wx,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final String nick = _nickName.text.trim();
    final String userName = _userName.text.trim();
    if (nick.isEmpty) {
      setState(() => _error = '请输入学生姓名');
      return;
    }
    if (nick.length > 30) {
      setState(() => _error = '姓名不能超过 30 字');
      return;
    }
    if (userName.length < 2 || userName.length > 20) {
      setState(() => _error = '学号长度需为 2~20 位');
      return;
    }
    if (_class == null || _class!.classId.isEmpty) {
      setState(() => _error = '请选择班级');
      return;
    }
    final String phone = _phone.text.trim();
    if (phone.isNotEmpty && !RegExp(r'^1[3-9]\d{9}$').hasMatch(phone)) {
      setState(() => _error = '手机号格式不正确');
      return;
    }
    final String email = _email.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = '邮箱格式不正确');
      return;
    }
    final Map<String, Object?> data = <String, Object?>{
      'userId': widget.row.userId,
      'userType': '1',
      'nickName': nick,
      'userName': userName,
      'classId': _class!.classId,
      'changeClassId': _class!.classId,
      'sex': _sex,
      'nation': _nation,
      'identity': _identity,
      'phonenumber': phone,
      'email': email,
      'qqAccount': _qq.text.trim(),
      'wxAccount': _wx.text.trim(),
      'status': _status,
    };
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final AdminStudentApi api = ref.read(adminStudentApiProvider);
      final ApiResult result = await api.update(data);
      result.ensureSuccess();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<AdminDictItem> identityDict =
        ref.watch(adminDictProvider('user_identity')).value ??
        const <AdminDictItem>[];
    final List<AdminDictItem> statusDict =
        ref.watch(adminDictProvider('sys_status')).value ??
        AdminDicts.sysStatus;
    return Column(
      children: <Widget>[
        const AdminSheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 10, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: const Text(
                  '修改学生信息',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: <Widget>[
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error,
                    style: TextStyle(fontSize: 12.5, color: colors.error),
                  ),
                ),
              AppSection(
                title: '基础信息',
                icon: const GlyphIcon(AppGlyphs.account),
                items: <Widget>[
                  AdminFieldTile(
                    title: '姓名',
                    required: true,
                    child: TextField(
                      controller: _nickName,
                      maxLength: 30,
                      decoration: const InputDecoration(hintText: '请输入姓名'),
                    ),
                  ),
                  AdminFieldTile(
                    title: '学号',
                    required: true,
                    child: TextField(
                      controller: _userName,
                      maxLength: 20,
                      decoration: const InputDecoration(hintText: '请输入学号'),
                    ),
                  ),
                  AdminPickerField(
                    title: '班级',
                    required: true,
                    value: _class?.className ?? '',
                    onTap: () async {
                      final AdminClassOption? picked =
                          await showAdminClassPicker(
                            context,
                            schoolId: widget.schoolId,
                          );
                      if (picked != null && mounted) {
                        setState(() => _class = picked);
                      }
                    },
                  ),
                  AdminDictOptionsRow(
                    title: '性别',
                    required: true,
                    items: AdminDicts.sysUserSex,
                    value: _sex,
                    onChanged: (String value) => setState(() => _sex = value),
                  ),
                  AdminDictOptionsRow(
                    title: '民族',
                    items: AdminDicts.userNation,
                    value: _nation,
                    onChanged: (String value) =>
                        setState(() => _nation = value),
                  ),
                  AdminDictOptionsRow(
                    title: '政治面貌',
                    items: identityDict,
                    value: _identity,
                    onChanged: (String value) =>
                        setState(() => _identity = value),
                  ),
                  AdminFieldTile(
                    title: '手机号',
                    child: TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                      ],
                      decoration: const InputDecoration(hintText: '选填'),
                    ),
                  ),
                  AdminFieldTile(
                    title: '邮箱',
                    child: TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(hintText: '选填'),
                    ),
                  ),
                  AdminFieldTile(
                    title: 'QQ',
                    child: TextField(
                      controller: _qq,
                      maxLength: 15,
                      decoration: const InputDecoration(hintText: '选填'),
                    ),
                  ),
                  AdminFieldTile(
                    title: '微信',
                    child: TextField(
                      controller: _wx,
                      maxLength: 50,
                      decoration: const InputDecoration(hintText: '选填'),
                    ),
                  ),
                  AdminDictOptionsRow(
                    title: '状态',
                    items: statusDict,
                    value: _status,
                    onChanged: (String value) =>
                        setState(() => _status = value),
                  ),
                ],
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: AppButton(
                label: '保存修改',
                loading: _saving,
                onPressed: _saving ? null : _submit,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
