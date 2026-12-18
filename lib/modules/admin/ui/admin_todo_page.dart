import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_dialogs.dart';
import '../../../core/ui/widgets/keyed_animated_list.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/json_read.dart';
import '../../activity/ui/widgets/create_activity_pickers.dart';
import '../../settings/state/settings_controller.dart';
import '../data/admin_common_api.dart';
import '../data/admin_todo_api.dart';
import '../domain/admin_models.dart';
import 'admin_activity_detail_page.dart';
import 'widgets/admin_widgets.dart';

/// Admin todo list. Mirrors the non-admin todo page: 待审核 / 已处理 tabs over
/// swipeable pages, the same cards, a floating glass audit bar and the same
/// refresh behaviour. Filters and batch actions live in the app bar menu.
class AdminTodoPage extends ConsumerStatefulWidget {
  const AdminTodoPage({super.key});

  @override
  ConsumerState<AdminTodoPage> createState() => _AdminTodoPageState();
}

enum _TodoTab {
  todo('待审核'),
  done('已处理');

  const _TodoTab(this.label);
  final String label;
}

class _BusinessNode {
  const _BusinessNode({
    required this.id,
    required this.name,
    this.children = const <_BusinessNode>[],
  });

  final String id;
  final String name;
  final List<_BusinessNode> children;

  factory _BusinessNode.fromJson(Map<String, dynamic> json) {
    final Object? rawChildren = json['childrenList'] ?? json['children'];
    return _BusinessNode(
      id: jsonText(json['id']),
      name: jsonText(json['businessName']),
      children: rawChildren is List
          ? jsonMapList(
              rawChildren,
            ).map(_BusinessNode.fromJson).toList(growable: false)
          : const <_BusinessNode>[],
    );
  }
}

class _AdminTodoPageState extends ConsumerState<AdminTodoPage> {
  static const int _pageSize = 10;

  late final PageController _pages;
  final Map<_TodoTab, _TodoTabData> _data = <_TodoTab, _TodoTabData>{};
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  int _tabIndex = 0;
  bool _searching = false;
  bool _auditing = false;
  String _keyword = '';
  _TodoFilters _filters = const _TodoFilters();
  List<_BusinessNode> _tree = const <_BusinessNode>[];

  AdminTodoApi get _api => ref.read(adminTodoApiProvider);

  _TodoTabData get _current => _data[_TodoTab.values[_tabIndex]]!;

  String _idOf(AdminAuditRow row) => row.id.isEmpty ? row.auditId : row.id;

  @override
  void initState() {
    super.initState();
    for (final _TodoTab tab in _TodoTab.values) {
      final _TodoTabData data = _TodoTabData(tab);
      _data[tab] = data;
      data.scroll.addListener(() => _onScroll(data));
    }
    _pages = PageController(initialPage: 0);
    ScrollRegistry.attach('admin-todo', _current.scroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureLoaded(_TodoTab.todo);
      _loadTree();
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final _TodoTabData data in _data.values) {
      ScrollRegistry.detach('admin-todo', data.scroll);
      data.scroll.dispose();
    }
    _searchController.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  void _onScroll(_TodoTabData data) {
    if (!data.scroll.hasClients) return;
    if (data.tab != _current.tab) return;
    if (data.scroll.position.extentAfter < 320) _loadMore(data);
  }

  Future<void> _loadTree() async {
    if (_tree.isNotEmpty) return;
    try {
      final ApiResult response = await _api.businessTypeTree();
      if (response.code == 200) {
        final List<Map<String, dynamic>> raw = adminList(response);
        final List<_BusinessNode> parsed = raw.isNotEmpty
            ? raw.map(_BusinessNode.fromJson).toList(growable: false)
            : jsonMapList(
                adminPayloadMap(response)?['data'],
              ).map(_BusinessNode.fromJson).toList(growable: false);
        if (mounted) setState(() => _tree = parsed);
      }
    } catch (_) {
      // The business filter simply stays empty when the tree fails.
    }
  }

  Future<Set<String>> _pendingValues() async {
    List<AdminDictItem> dict;
    try {
      dict = await ref.read(adminDictProvider('node_status').future);
    } catch (_) {
      dict = const <AdminDictItem>[];
    }
    return _pendingOf(dict);
  }

  /// "待审核" values come from the node_status dictionary, so we never guess
  /// the backend's enum: any value labelled 待审核/待审批 is still pending.
  Set<String> _pendingOf(List<AdminDictItem> dict) {
    final Set<String> values = <String>{
      for (final AdminDictItem item in dict)
        if (item.label.contains('待审')) item.value,
    };
    if (values.isEmpty) {
      // Dictionary unavailable: fall back to the documented pending markers.
      values.addAll(const <String>['0', '']);
    }
    return values;
  }

  Future<ApiResult> _request(_TodoTab tab, int pageNum) async {
    // 待审核 tab asks the backend for the dictionary's pending value, not a
    // hard-coded '0' (which the node_status dict may not even contain).
    String auditResult = _filters.auditResult;
    if (tab == _TodoTab.todo) {
      final Set<String> pending = await _pendingValues();
      auditResult = pending.isEmpty ? '0' : pending.first;
    }
    return _api.list(
      pageNum: pageNum,
      pageSize: _pageSize,
      businessName: _keyword,
      businessTypeCode: _filters.businessTypeCode,
      operationTypeCode: _filters.operationTypeCode,
      auditResult: auditResult,
      initiatorBeginTime: _filters.beginTime,
      initiatorEndTime: _filters.endTime,
    );
  }

  List<AdminAuditRow> _visible(
    _TodoTab tab,
    List<AdminAuditRow> raw,
    Set<String> pendingValues,
  ) {
    if (tab == _TodoTab.todo) {
      return raw
          .where(
            (AdminAuditRow row) => pendingValues.contains(row.auditResult),
          )
          .toList(growable: false);
    }
    return raw
        .where(
          (AdminAuditRow row) => !pendingValues.contains(row.auditResult),
        )
        .toList(growable: false);
  }

  void _ensureLoaded(_TodoTab tab) {
    if (_data[tab]!.requested) return;
    _reload(tab);
  }

  Future<void> _reload(_TodoTab tab, {bool silent = false}) async {
    final _TodoTabData data = _data[tab]!;
    final int seq = ++data.seq;
    if (!silent || data.rows.isEmpty) {
      setState(() {
        data.loading = true;
        data.error = '';
        data.loadMoreError = '';
      });
    } else {
      setState(() => data.loadMoreError = '');
    }
    try {
      final Set<String> pendingValues = await _pendingValues();
      if (!mounted || seq != data.seq) return;
      final ApiResult response = await _request(tab, 1);
      if (!mounted || seq != data.seq) return;
      response.ensureSuccess();
      final List<AdminAuditRow> raw = adminList(
        response,
      ).map(AdminAuditRow.fromJson).toList(growable: false);
      final List<AdminAuditRow> rows = _visible(tab, raw, pendingValues);
      final int serverTotal = adminTotal(response);
      setState(() {
        data.requested = true;
        data.rows = rows;
        data.total = tab == _TodoTab.todo
            ? (serverTotal > 0 ? serverTotal : rows.length)
            : rows.length;
        data.pageNum = 1;
        data.noMore =
            raw.length < _pageSize ||
            (serverTotal > 0 && raw.length >= serverTotal);
        data.error = '';
        data.loadMoreError = '';
        data.lastLoaded = DateTime.now();
        data.rebuildEntries();
      });
    } catch (error) {
      if (!mounted || seq != data.seq) return;
      if (data.rows.isEmpty) {
        setState(() {
          data.requested = true;
          data.error = errorMessage(error);
        });
      } else {
        ToastService.error(errorMessage(error));
      }
    } finally {
      if (mounted && seq == data.seq) {
        setState(() => data.loading = false);
      }
    }
  }

  Future<void> _loadMore(_TodoTabData data) async {
    if (!data.requested || data.loading || data.loadingMore || data.noMore) {
      return;
    }
    final int seq = data.seq;
    setState(() {
      data.loadingMore = true;
      data.loadMoreError = '';
    });
    try {
      final int nextPage = data.pageNum + 1;
      final Set<String> pendingValues = await _pendingValues();
      if (!mounted || seq != data.seq) return;
      final ApiResult response = await _request(data.tab, nextPage);
      if (!mounted || seq != data.seq) return;
      response.ensureSuccess();
      final List<AdminAuditRow> raw = adminList(
        response,
      ).map(AdminAuditRow.fromJson).toList(growable: false);
      final List<AdminAuditRow> more = _visible(
        data.tab,
        raw,
        pendingValues,
      );
      final int serverTotal = adminTotal(response);
      setState(() {
        final Set<String> seen = data.rows.map(_idOf).toSet();
        final List<AdminAuditRow> added = more
            .where((AdminAuditRow row) => !seen.contains(_idOf(row)))
            .toList(growable: false);
        data.rows = <AdminAuditRow>[...data.rows, ...added];
        data.pageNum = nextPage;
        data.noMore =
            raw.length < _pageSize ||
            (serverTotal > 0 && nextPage * _pageSize >= serverTotal);
        data.total = data.tab == _TodoTab.todo
            ? (serverTotal > 0 ? serverTotal : data.rows.length)
            : data.rows.length;
        data.rebuildEntries();
      });
    } catch (error) {
      if (mounted && seq == data.seq) {
        setState(() => data.loadMoreError = errorMessage(error));
      }
    } finally {
      if (mounted && seq == data.seq) {
        setState(() => data.loadingMore = false);
      }
    }
  }

  void _invalidateTabs({_TodoTab? keep}) {
    for (final _TodoTabData data in _data.values) {
      if (data.tab == keep) continue;
      data.requested = false;
      data.loading = true;
      data.rows = const <AdminAuditRow>[];
      data.entries = const <_TodoEntry>[_TodoEntry.footer()];
      data.pageNum = 1;
      data.total = 0;
      data.noMore = false;
      data.error = '';
      data.loadMoreError = '';
      data.seq++;
      if (data.scroll.hasClients) data.scroll.jumpTo(0);
    }
  }

  Future<void> _refreshManually() async {
    if (_refreshing.value) return;
    _refreshing.value = true;
    try {
      await _reload(_current.tab, silent: true);
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  Future<void> _pullRefresh() => _refreshManually();

  void _autoRefresh(bool force) {
    final _TodoTabData data = _current;
    if (_refreshing.value || _auditing) return;
    final DateTime? last = data.lastLoaded;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 30)) {
      return;
    }
    _reload(data.tab, silent: data.rows.isNotEmpty);
  }

  void _scrollToTop() {
    final ScrollController controller = _current.scroll;
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _selectTab(int index) {
    final _TodoTab tab = _TodoTab.values[index];
    _ensureLoaded(tab);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    final _TodoTab tab = _TodoTab.values[index];
    if (_tabIndex != index) setState(() => _tabIndex = index);
    ScrollRegistry.attach('admin-todo', _data[tab]!.scroll);
    _ensureLoaded(tab);
  }

  void _submitSearch() {
    final String next = _searchController.text.trim();
    if (next == _keyword) return;
    final _TodoTabData current = _current;
    setState(() {
      _keyword = next;
      _invalidateTabs(keep: current.tab);
    });
    _reload(current.tab, silent: current.rows.isNotEmpty);
  }

  void _toggleSearch(bool value) {
    setState(() => _searching = value);
    if (value) return;
    _searchController.clear();
    if (_keyword.isEmpty) return;
    final _TodoTabData current = _current;
    setState(() {
      _keyword = '';
      _invalidateTabs(keep: current.tab);
    });
    _reload(current.tab, silent: current.rows.isNotEmpty);
  }

  Future<void> _applyFilters(_TodoFilters next) async {
    if (next.sameAs(_filters)) return;
    final _TodoTabData current = _current;
    setState(() {
      _filters = next;
      _invalidateTabs(keep: current.tab);
    });
    await _reload(current.tab, silent: current.rows.isNotEmpty);
  }

  Future<void> _clearFilters() => _applyFilters(const _TodoFilters());

  Future<void> _pickRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRangeValue? picked = await showDateTimeRangeDialog(
      context,
      title: '发起时间',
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
    await _applyFilters(
      _filters.copyWith(
        beginTime: begin,
        endTime: end,
        rangeLabel: '${begin.substring(0, 10)} ~ ${end.substring(0, 10)}',
      ),
    );
  }

  int get _filterCount =>
      (_filters.businessTypeCode.isNotEmpty ? 1 : 0) +
      (_filters.operationTypeCode.isNotEmpty ? 1 : 0) +
      (_filters.beginTime.isNotEmpty ? 1 : 0) +
      (_current.tab == _TodoTab.done && _filters.auditResult.isNotEmpty
          ? 1
          : 0);

  String _resultLabel(List<AdminDictItem> results, String value) {
    if (value.isEmpty) return '全部';
    for (final AdminDictItem item in results) {
      if (item.value == value) return item.label;
    }
    return value;
  }

  List<PopupMenuItem> _menuItems(
    List<AdminDictItem> nodeStatus,
    bool showSubtitles,
  ) {
    final _TodoFilters filters = _filters;
    final bool done = _current.tab == _TodoTab.done;
    final List<_BusinessNode> operations = <_BusinessNode>[
      for (final _BusinessNode node in _tree)
        if (node.id == filters.businessTypeCode) ...node.children,
    ];
    final Set<String> pendingValues = _pendingOf(nodeStatus);
    final List<AdminDictItem> results = nodeStatus
        .where((AdminDictItem item) => !pendingValues.contains(item.value))
        .toList(growable: false);
    final int count = _filterCount;
    final List<PopupMenuItem> items = <PopupMenuItem>[
      if (done && results.isNotEmpty)
        PopupMenuItem(
          glyph: AppGlyphs.verified,
          label: '审核结果',
          detail: _resultLabel(results, filters.auditResult),
          subItems: <PopupMenuItem>[
            PopupMenuItem(
              label: '全部',
              checked: filters.auditResult.isEmpty,
              onPressed: () => _applyFilters(filters.copyWith(auditResult: '')),
            ),
            for (final AdminDictItem item in results)
              PopupMenuItem(
                label: item.label,
                checked: filters.auditResult == item.value,
                onPressed: () =>
                    _applyFilters(filters.copyWith(auditResult: item.value)),
              ),
          ],
        ),
      if (_tree.isNotEmpty)
        PopupMenuItem(
          glyph: AppGlyphs.sort,
          label: '业务类型',
          detail: filters.businessTypeName.isEmpty
              ? '全部'
              : filters.businessTypeName,
          subItems: <PopupMenuItem>[
            PopupMenuItem(
              label: '全部',
              checked: filters.businessTypeCode.isEmpty,
              onPressed: () => _applyFilters(
                filters.copyWith(
                  businessTypeCode: '',
                  businessTypeName: '',
                  operationTypeCode: '',
                  operationTypeName: '',
                ),
              ),
            ),
            for (final _BusinessNode node in _tree)
              PopupMenuItem(
                label: node.name,
                checked: filters.businessTypeCode == node.id,
                onPressed: () => _applyFilters(
                  filters.copyWith(
                    businessTypeCode: node.id,
                    businessTypeName: node.name,
                    operationTypeCode: '',
                    operationTypeName: '',
                  ),
                ),
              ),
          ],
        ),
      if (operations.isNotEmpty)
        PopupMenuItem(
          glyph: AppGlyphs.listAdd,
          label: '操作类型',
          detail: filters.operationTypeName.isEmpty
              ? '全部'
              : filters.operationTypeName,
          subItems: <PopupMenuItem>[
            PopupMenuItem(
              label: '全部',
              checked: filters.operationTypeCode.isEmpty,
              onPressed: () => _applyFilters(
                filters.copyWith(operationTypeCode: '', operationTypeName: ''),
              ),
            ),
            for (final _BusinessNode node in operations)
              PopupMenuItem(
                label: node.name,
                checked: filters.operationTypeCode == node.id,
                onPressed: () => _applyFilters(
                  filters.copyWith(
                    operationTypeCode: node.id,
                    operationTypeName: node.name,
                  ),
                ),
              ),
          ],
        ),
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: '发起时间',
        detail: filters.rangeLabel.isEmpty ? '全部' : filters.rangeLabel,
        onPressed: _pickRange,
      ),
      if (count > 0)
        PopupMenuItem(
          glyph: AppGlyphs.close,
          label: '清除筛选',
          onPressed: _clearFilters,
        ),
    ];
    return items;
  }

  Widget _filterIcon(ColorScheme colors) {
    final int count = _filterCount;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        const GlyphIcon(AppGlyphs.filter, size: 22),
        if (count > 0)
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
                count.toString(),
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool pullRefresh = ref.watch(
      settingsProvider.select(
        (SettingsState value) =>
            value.manualRefreshMode == ManualRefreshMode.pull,
      ),
    );
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final List<AdminDictItem> nodeStatus =
        ref.watch(adminDictProvider('node_status')).value ??
        const <AdminDictItem>[];
    final _TodoTab tab = _current.tab;
    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: _autoRefresh,
      child: AppPageScaffold(
        title: '待办',
        onTitleTap: _scrollToTop,
        search: AppBarSearch(
          controller: _searchController,
          hintText: '搜索申请人、标题或内容',
          onSubmitted: _submitSearch,
        ),
        searching: _searching,
        onSearchingChanged: _toggleSearch,
        actions: <Widget>[
          PopupAnchor(
            targetBuilder: (PopupOpen open) => AppBarIconButton(
              icon: _filterIcon(colors),
              tooltip: '筛选与操作',
              onPressed: open,
            ),
            popupBuilder: (BuildContext popupContext) {
              final bool subtitles = AppSubtitleScope.visibleOf(popupContext);
              return PopupMenu(items: _menuItems(nodeStatus, subtitles));
            },
          ),
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: _refreshManually,
            ),
        ],
        body: Stack(
          children: <Widget>[
            Column(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.page,
                  ),
                  child: AppTabStrip(
                    controller: _pages,
                    labels: _TodoTab.values
                        .map((_TodoTab tab) => tab.label)
                        .toList(growable: false),
                    selected: tab.index,
                    onSelected: _selectTab,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: _onPageChanged,
                    children: <Widget>[
                      for (final _TodoTab t in _TodoTab.values)
                        _buildTab(t, nodeStatus, pullRefresh),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTab(
    _TodoTab tab,
    List<AdminDictItem> nodeStatus,
    bool pullRefresh,
  ) {
    final _TodoTabData data = _data[tab]!;
    final Set<String> pendingValues = _pendingOf(nodeStatus);
    final Widget list;
    if (data.rows.isEmpty) {
      list = CustomScrollView(
        controller: data.scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          ..._buildEmptySlivers(data),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      );
    } else {
      list = KeyedAnimatedList<_TodoEntry>(
        items: data.entries,
        keyOf: (_TodoEntry entry) => entry.key,
        controller: data.scroll,
        estimatedItemExtent: 118,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        itemBuilder: (BuildContext context, _TodoEntry entry) {
          if (entry.footer) {
            return _Footer(data: data, onRetry: () => _loadMore(data));
          }
          final AdminAuditRow row = entry.row!;
          final bool pending = pendingValues.contains(row.auditResult);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.gap),
            child: _AuditCard(
              key: ValueKey<String>('admin-todo-${_idOf(row)}'),
              row: row,
              statusLabel: adminDictLabel(nodeStatus, row.auditResult),
              pending: pending,
              menuItems: _rowMenu(row, pending),
              onTap: pending ? () => _audit(row) : () => _openRow(row),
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

  List<Widget> _buildEmptySlivers(_TodoTabData data) {
    if (data.loading || !data.requested) {
      return const <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: ActivityIndicator()),
        ),
      ];
    }
    if (data.error.isNotEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 40),
            child: AppStateView(
              title: '加载失败',
              description: data.error,
              icon: const GlyphIcon(AppGlyphs.warning, size: 30),
              action: TonalButton(
                label: '重新加载',
                onPressed: () => _reload(data.tab),
              ),
            ),
          ),
        ),
      ];
    }
    final bool narrowed =
        _keyword.isNotEmpty ||
        _filters.businessTypeCode.isNotEmpty ||
        _filters.operationTypeCode.isNotEmpty ||
        _filters.beginTime.isNotEmpty ||
        (data.done && _filters.auditResult.isNotEmpty);
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppStateView(
            title: narrowed
                ? '没有匹配的审批'
                : (data.done ? '暂无已处理审批' : '暂无待审核审批'),
            description: narrowed
                ? '换个关键词或筛选条件试试'
                : (data.done ? '处理完成的审批会出现在这里' : '新的审批事项会显示在这里'),
            icon: const GlyphIcon(AppGlyphs.requests, size: 30),
          ),
        ),
      ),
    ];
  }

  List<PopupMenuItem> _rowMenu(AdminAuditRow row, bool pending) {
    return <PopupMenuItem>[
      if (pending)
        PopupMenuItem(
          glyph: AppGlyphs.check,
          label: '提交审核',
          onPressed: () => _audit(row),
        ),
      if (_activityTarget(row) != null)
        PopupMenuItem(
          glyph: AppGlyphs.activity,
          label: '查看活动详情',
          onPressed: () => _openActivity(row),
        ),
    ];
  }

  Future<void> _audit(AdminAuditRow row) async {
    await _auditIds(<String>[_idOf(row)]);
  }

  Future<void> _auditIds(List<String> ids) async {
    if (ids.isEmpty || _auditing) return;
    final _TodoTab tab = _current.tab;
    final ({String status, String option})? choice =
        await showAdminAuditDialog(
          context,
          title: '审核确认',
          message: '请选择审核结果',
        );
    if (choice == null || !mounted) return;
    setState(() => _auditing = true);
    try {
      final ApiResult result = await _api.audit(
        ids: ids,
        auditStatus: choice.status,
        auditOption: choice.option.trim(),
      );
      result.ensureSuccess();
      if (!mounted) return;
      final bool approved = choice.status == '1';
      _invalidateTabs(keep: tab);
      unawaited(_reload(tab, silent: true));
      await showResultDialog(
        context,
        title: approved ? '已通过' : '已驳回',
        message: '已处理 ${ids.length} 项审批',
        okText: '完成',
        tone: DialogTone.success,
      );
    } catch (error) {
      ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _auditing = false);
    }
  }

  ({AdminActivityKind kind, String activityId, String auditId})?
  _activityTarget(AdminAuditRow row) {
    final Uri? uri = Uri.tryParse(row.link);
    final Map<String, String> query =
        uri?.queryParameters ?? const <String, String>{};
    final String id = (query['activityId'] ?? '').trim();
    if (id.isEmpty) return null;
    final String text =
        '${row.businessTypeName} ${row.operationTypeName} ${row.businessName}';
    return (
      kind: text.contains('志愿')
          ? AdminActivityKind.volunteer
          : AdminActivityKind.cultural,
      activityId: id,
      auditId: row.auditId.isEmpty ? row.id : row.auditId,
    );
  }

  Future<void> _openActivity(AdminAuditRow row) async {
    final ({AdminActivityKind kind, String activityId, String auditId})?
    target = _activityTarget(row);
    if (target == null) return;
    final _TodoTab tab = _current.tab;
    await BaseNavigator.push<bool>(
      context,
      AdminActivityDetailPage(
        kind: target.kind,
        activityId: target.activityId,
        auditId: target.auditId,
        auditResult: row.auditResult,
      ),
    );
    if (mounted) await _reload(tab, silent: true);
  }

  Future<void> _openRow(AdminAuditRow row) async {
    if (_activityTarget(row) == null) return;
    await _openActivity(row);
  }
}

class _TodoTabData {
  _TodoTabData(this.tab);

  final _TodoTab tab;
  final ScrollController scroll = ScrollController();
  List<AdminAuditRow> rows = const <AdminAuditRow>[];
  List<_TodoEntry> entries = const <_TodoEntry>[_TodoEntry.footer()];
  int pageNum = 1;
  int total = 0;
  int seq = 0;
  bool requested = false;
  bool loading = true;
  bool loadingMore = false;
  bool noMore = false;
  String error = '';
  String loadMoreError = '';
  DateTime? lastLoaded;

  bool get done => tab == _TodoTab.done;

  void rebuildEntries() {
    entries = <_TodoEntry>[
      for (final AdminAuditRow row in rows) _TodoEntry.item(row),
      const _TodoEntry.footer(),
    ];
  }
}

class _TodoEntry {
  const _TodoEntry.item(this.row) : footer = false;
  const _TodoEntry.footer() : row = null, footer = true;

  final AdminAuditRow? row;
  final bool footer;

  String get key {
    if (footer) return '__footer__';
    final AdminAuditRow row = this.row!;
    final String id = row.id.isEmpty ? row.auditId : row.id;
    return 'audit:$id';
  }
}

class _AuditCard extends StatelessWidget {
  const _AuditCard({
    super.key,
    required this.row,
    required this.statusLabel,
    required this.pending,
    required this.menuItems,
    required this.onTap,
  });

  final AdminAuditRow row;
  final String statusLabel;
  final bool pending;
  final List<PopupMenuItem> menuItems;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color titleColor = colors.onSurface;
    final Color subtitleColor = colors.onSurfaceVariant;
    final String typeLine = <String>[
      row.businessTypeName,
      row.operationTypeName,
    ].where((String item) => item.isNotEmpty).join(' / ');
    final Widget card = AppCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppIconBadge(
            icon: pending
                ? const GlyphIcon(AppGlyphs.compose, size: 19)
                : const GlyphIcon(AppGlyphs.checkCircle, size: 19),
            size: 42,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        row.initiatorUserName.isEmpty
                            ? '审批事项'
                            : row.initiatorUserName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      row.createTime,
                      style: TextStyle(fontSize: 11, color: subtitleColor),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  row.businessName.isEmpty ? '未命名审批' : row.businessName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                if (row.businessDesc.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    row.businessDesc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: subtitleColor,
                    ),
                  ),
                ],
                if (typeLine.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    typeLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: subtitleColor),
                  ),
                ],
                if (!pending && statusLabel.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  AppPill(
                    label: statusLabel,
                    background: colors.surfaceContainerHighest,
                    foreground: colors.onSurfaceVariant,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (menuItems.isEmpty) return card;
    return ContextMenuRegion(menuItems: menuItems, child: card);
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.data, required this.onRetry});

  final _TodoTabData data;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (data.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(child: ActivityIndicator()),
      );
    }
    if (data.loadMoreError.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Column(
          children: <Widget>[
            Text(
              data.loadMoreError,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: colors.error),
            ),
            const SizedBox(height: 4),
            TonalButton(label: '点此重试', onPressed: onRetry),
          ],
        ),
      );
    }
    if (data.noMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            '共 ${data.total} 项 · 没有更多了',
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}

class _TodoFilters {
  const _TodoFilters({
    this.auditResult = '',
    this.businessTypeCode = '',
    this.operationTypeCode = '',
    this.businessTypeName = '',
    this.operationTypeName = '',
    this.beginTime = '',
    this.endTime = '',
    this.rangeLabel = '',
  });

  final String auditResult;
  final String businessTypeCode;
  final String operationTypeCode;
  final String businessTypeName;
  final String operationTypeName;
  final String beginTime;
  final String endTime;
  final String rangeLabel;

  _TodoFilters copyWith({
    String? auditResult,
    String? businessTypeCode,
    String? operationTypeCode,
    String? businessTypeName,
    String? operationTypeName,
    String? beginTime,
    String? endTime,
    String? rangeLabel,
  }) {
    return _TodoFilters(
      auditResult: auditResult ?? this.auditResult,
      businessTypeCode: businessTypeCode ?? this.businessTypeCode,
      operationTypeCode: operationTypeCode ?? this.operationTypeCode,
      businessTypeName: businessTypeName ?? this.businessTypeName,
      operationTypeName: operationTypeName ?? this.operationTypeName,
      beginTime: beginTime ?? this.beginTime,
      endTime: endTime ?? this.endTime,
      rangeLabel: rangeLabel ?? this.rangeLabel,
    );
  }

  bool sameAs(_TodoFilters other) {
    return auditResult == other.auditResult &&
        businessTypeCode == other.businessTypeCode &&
        operationTypeCode == other.operationTypeCode &&
        businessTypeName == other.businessTypeName &&
        operationTypeName == other.operationTypeName &&
        beginTime == other.beginTime &&
        endTime == other.endTime &&
        rangeLabel == other.rangeLabel;
  }
}
