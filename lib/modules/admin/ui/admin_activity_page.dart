import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/state/refresh_policy.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../../../core/ui/widgets/keyed_animated_list.dart';
import '../../../core/utils/error_message.dart';
import '../../activity/domain/activity_models.dart';
import '../../activity/ui/widgets/activity_status_chip.dart';
import '../../activity/ui/widgets/create_activity_pickers.dart';
import '../../auth/state/session_controller.dart';
import '../../settings/state/settings_controller.dart';
import '../data/admin_activity_api.dart';
import '../data/admin_common_api.dart';
import '../domain/admin_models.dart';
import 'admin_activity_detail_page.dart';
import 'admin_activity_form_page.dart';
import 'widgets/admin_widgets.dart';

/// Admin activity list. Mirrors the non-admin list: a tab rail for 志愿 / 文体
/// activities over swipeable pages, the same card and the same refresh
/// behaviour. Management operations live in the activity detail page.
class AdminActivityPage extends ConsumerStatefulWidget {
  const AdminActivityPage({super.key});

  @override
  ConsumerState<AdminActivityPage> createState() => _AdminActivityPageState();
}

class _AdminActivityPageState extends ConsumerState<AdminActivityPage> {
  static const int _pageSize = 10;

  late final PageController _pages;
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);
  final Map<AdminActivityKind, _KindData> _data =
      <AdminActivityKind, _KindData>{
        for (final AdminActivityKind kind in AdminActivityKind.values)
          kind: _KindData(kind),
      };

  AdminActivityKind _kind = AdminActivityKind.values.first;
  bool _searching = false;
  String _keyword = '';
  List<AdminClassifyOption> _classifies = const <AdminClassifyOption>[];

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  @override
  void initState() {
    super.initState();
    _pages = PageController(initialPage: _kind.index);
    for (final _KindData data in _data.values) {
      data.scroll.addListener(() => _onScroll(data));
    }
    ScrollRegistry.attach('admin-activity', _data[_kind]!.scroll);
    _restoreCache();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reload(_kind);
      unawaited(_loadClassifies());
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final _KindData data in _data.values) {
      ScrollRegistry.detach('admin-activity', data.scroll);
      data.scroll.dispose();
    }
    _searchController.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  Future<void> _loadClassifies() async {
    try {
      final List<AdminClassifyOption> list = await ref
          .read(adminCommonApiProvider)
          .fetchClassifies(adminSchoolId(ref));
      if (mounted) setState(() => _classifies = list);
    } catch (_) {
      // The category choices simply stay empty when the lookup fails.
    }
  }

  void _onScroll(_KindData data) {
    if (_kind != data.kind || !data.scroll.hasClients) return;
    if (data.scroll.position.extentAfter < 320) _loadMore(data);
  }

  /// The progress line lives outside the page state, so showing it does not
  /// rebuild the list. Automatic refreshes stay silent.
  Future<void> _refreshManually() async {
    if (_refreshing.value) return;
    _refreshing.value = true;
    final _KindData data = _data[_kind]!;
    try {
      await _reload(_kind, silent: data.rows.isNotEmpty);
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  Future<void> _pullRefresh() => _refreshManually();

  void _autoRefresh(bool force) {
    if (_refreshing.value) return;
    final _KindData data = _data[_kind]!;
    if (!data.requested) return;
    final DateTime? last = data.lastLoaded;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < pageRefreshThrottle) {
      return;
    }
    unawaited(_reload(_kind, silent: data.rows.isNotEmpty));
  }

  Future<void> _reload(
    AdminActivityKind kind, {
    bool silent = false,
    bool resetDepth = false,
  }) async {
    final _KindData data = _data[kind]!;
    final int seq = ++data.seq;
    // Refresh walks the pages already on screen, so the list keeps its depth
    // instead of collapsing back to the first page.
    final int targetPages = resetDepth || data.rows.isEmpty
        ? 1
        : (data.pageNum > 1 ? data.pageNum : 1);
    data.requested = true;
    data.loadingMore = false;
    if (!silent) {
      setState(() {
        data.loading = true;
        data.error = '';
      });
    }
    try {
      final ({List<AdminActivityRow> rows, int total, bool noMore, int pages})
      batch = await _fetchPages(data, targetPages);
      if (!mounted || seq != data.seq) return;
      setState(() {
        data.rows = batch.rows;
        data.total = batch.total;
        data.pageNum = batch.pages;
        data.noMore = batch.noMore;
        data.error = '';
        data.loadMoreError = '';
        data.loadingMore = false;
        data.lastLoaded = DateTime.now();
        data.rebuildEntries();
      });
      _persistCache(data);
    } catch (error) {
      if (!mounted || seq != data.seq) return;
      if (data.rows.isEmpty) {
        setState(() => data.error = errorMessage(error));
      } else if (!silent) {
        ToastService.error(errorMessage(error));
      }
    } finally {
      if (mounted && seq == data.seq) {
        setState(() => data.loading = false);
      }
    }
  }

  Future<({List<AdminActivityRow> rows, int total, bool noMore, int pages})>
  _fetchPages(_KindData data, int targetPages) async {
    final List<AdminActivityRow> rows = <AdminActivityRow>[];
    final Set<String> seen = <String>{};
    int total = 0;
    int pages = 0;
    bool noMore = false;
    for (int page = 1; page <= targetPages; page++) {
      final response = await _api.listActivities(
        volunteer: data.volunteer,
        pageNum: page,
        pageSize: _pageSize,
        activityName: data.keyword,
        status: data.filters.status,
        activityClassifyId: data.filters.classifyId,
        scoreFlag: data.filters.scoreFlag,
        startTime: data.filters.startTime,
        endTime: data.filters.endTime,
      );
      response.ensureSuccess();
      pages = page;
      final List<AdminActivityRow> pageRows = adminList(
        response,
      ).map(AdminActivityRow.fromJson).toList(growable: false);
      if (page == 1) total = adminTotal(response);
      for (final AdminActivityRow row in pageRows) {
        if (row.activityId.isNotEmpty && !seen.add(row.activityId)) continue;
        rows.add(row);
      }
      noMore =
          pageRows.length < _pageSize ||
          (total > 0 && page * _pageSize >= total);
      if (noMore) break;
    }
    return (rows: rows, total: total, noMore: noMore, pages: pages);
  }

  Future<void> _loadMore(_KindData data) async {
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
      final response = await _api.listActivities(
        volunteer: data.volunteer,
        pageNum: nextPage,
        pageSize: _pageSize,
        activityName: data.keyword,
        status: data.filters.status,
        activityClassifyId: data.filters.classifyId,
        scoreFlag: data.filters.scoreFlag,
        startTime: data.filters.startTime,
        endTime: data.filters.endTime,
      );
      if (!mounted || seq != data.seq) return;
      response.ensureSuccess();
      final List<AdminActivityRow> more = adminList(
        response,
      ).map(AdminActivityRow.fromJson).toList(growable: false);
      setState(() {
        final Set<String> seen = data.rows
            .map((AdminActivityRow item) => item.activityId)
            .toSet();
        data.rows = <AdminActivityRow>[
          ...data.rows,
          ...more.where(
            (AdminActivityRow item) => !seen.contains(item.activityId),
          ),
        ];
        data.pageNum = nextPage;
        data.noMore =
            more.length < _pageSize ||
            (data.total > 0 && data.rows.length >= data.total);
        data.loadMoreError = '';
        data.rebuildEntries();
      });
    } catch (error) {
      if (!mounted || seq != data.seq) return;
      setState(() => data.loadMoreError = errorMessage(error));
    } finally {
      if (mounted && seq == data.seq) {
        setState(() => data.loadingMore = false);
      }
    }
  }

  String _cacheFeature(AdminActivityKind kind) => 'admin-activity-${kind.name}';

  /// Restores the first cached batch so a cold start paints the lists at once;
  /// the network load below then replaces it.
  void _restoreCache() {
    final String scope = ref.read(sessionProvider).cacheScope;
    for (final AdminActivityKind kind in AdminActivityKind.values) {
      final Map<String, dynamic>? json = ref
          .read(appStorageProvider)
          .readCache(scope, _cacheFeature(kind));
      if (json == null) continue;
      final List<AdminActivityRow> rows =
          (json['rows'] as List? ?? const <dynamic>[])
              .whereType<Map>()
              .map(
                (Map item) =>
                    AdminActivityRow.fromJson(item.cast<String, dynamic>()),
              )
              .toList(growable: false);
      if (rows.isEmpty) continue;
      final _KindData data = _data[kind]!;
      data.rows = rows;
      data.total = (json['total'] as num?)?.toInt() ?? rows.length;
      data.noMore = json['noMore'] == true;
      data.loading = false;
      data.rebuildEntries();
    }
  }

  /// Caches the first batch only when the list is unfiltered, so a search or
  /// filter never overwrites the plain list used on the next cold start.
  void _persistCache(_KindData data) {
    if (data.isFiltered) return;
    final List<AdminActivityRow> rows = data.rows
        .take(_pageSize * 2)
        .toList(growable: false);
    unawaited(
      ref.read(appStorageProvider).writeCache(
        ref.read(sessionProvider).cacheScope,
        _cacheFeature(data.kind),
        <String, Object?>{
          'rows': <Object?>[for (final AdminActivityRow row in rows) row.raw],
          'total': data.total,
          'noMore': data.noMore && rows.length == data.rows.length,
        },
      ),
    );
  }

  void _selectTab(int index) {
    final AdminActivityKind kind = AdminActivityKind.values[index];
    if (!_data[kind]!.requested) unawaited(_reload(kind));
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    final AdminActivityKind kind = AdminActivityKind.values[index];
    setState(() => _kind = kind);
    ScrollRegistry.attach('admin-activity', _data[kind]!.scroll);
    if (!_data[kind]!.requested) unawaited(_reload(kind));
  }

  void _scrollToTop() {
    final ScrollController controller = _data[_kind]!.scroll;
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _submitSearch() {
    final String next = _searchController.text.trim();
    if (next == _keyword) return;
    setState(() => _keyword = next);
    _applyKeyword();
  }

  void _toggleSearch(bool value) {
    setState(() => _searching = value);
    if (!value) {
      _searchController.clear();
      if (_keyword.isNotEmpty) {
        setState(() => _keyword = '');
        _applyKeyword();
      }
    }
  }

  void _applyKeyword() {
    for (final _KindData data in _data.values) {
      data.keyword = _keyword;
    }
    for (final _KindData data in _data.values) {
      if (data.requested) {
        unawaited(
          _reload(data.kind, silent: data.rows.isNotEmpty, resetDepth: true),
        );
      }
    }
  }

  void _applyFilters(_KindData data, _ActivityFilters next) {
    if (next.sameAs(data.filters)) return;
    setState(() => data.filters = next);
    unawaited(
      _reload(data.kind, silent: data.rows.isNotEmpty, resetDepth: true),
    );
  }

  Future<void> _pickRange(_KindData data) async {
    final _ActivityFilters filters = data.filters;
    final DateTime now = DateTime.now();
    final DateTimeRangeValue? picked = await showDateTimeRangeDialog(
      context,
      title: '活动时间',
      initialStart: filters.startTime.isNotEmpty
          ? (DateTime.tryParse(filters.startTime) ?? now)
          : now,
      initialEnd: filters.endTime.isNotEmpty
          ? (DateTime.tryParse(filters.endTime) ??
                now.add(const Duration(days: 1)))
          : now.add(const Duration(days: 1)),
    );
    if (picked == null || !mounted) return;
    final String start = formatActivityDateTime(picked.start);
    final String end = formatActivityDateTime(picked.end);
    _applyFilters(
      data,
      filters.copyWith(
        startTime: start,
        endTime: end,
        rangeLabel: '${start.substring(0, 10)} ~ ${end.substring(0, 10)}',
      ),
    );
  }

  Future<void> _openCreate(AdminActivityKind kind) async {
    final bool? created = await BaseNavigator.push<bool>(
      context,
      AdminActivityFormPage(kind: kind),
    );
    if (!mounted) return;
    if (created == true) {
      final _KindData data = _data[kind]!;
      await _reload(kind, silent: data.rows.isNotEmpty);
      if (!mounted) return;
      _selectTab(kind.index);
    }
  }

  List<PopupMenuItem> _filterItems(_KindData data) {
    final bool volunteer = data.volunteer;
    final _ActivityFilters filters = data.filters;
    final int count = filters.activeCount;
    final List<PopupMenuItem> items = <PopupMenuItem>[
      PopupMenuItem(
        glyph: AppGlyphs.status,
        label: '活动状态',
        detail: filters.status.isEmpty
            ? '全部'
            : ActivityStatus.labels[int.tryParse(filters.status)] ??
                  filters.status,
        subItems: <PopupMenuItem>[
          PopupMenuItem(
            label: '全部',
            checked: filters.status.isEmpty,
            onPressed: () => _applyFilters(data, filters.copyWith(status: '')),
          ),
          for (final MapEntry<int, String> entry
              in ActivityStatus.labels.entries)
            PopupMenuItem(
              label: entry.value,
              checked: filters.status == '${entry.key}',
              onPressed: () =>
                  _applyFilters(data, filters.copyWith(status: '${entry.key}')),
            ),
        ],
      ),
      if (volunteer)
        PopupMenuItem(
          glyph: AppGlyphs.layers,
          label: '活动分类',
          detail: filters.classifyName.isEmpty ? '全部' : filters.classifyName,
          subItems: <PopupMenuItem>[
            PopupMenuItem(
              label: '全部',
              checked: filters.classifyId.isEmpty,
              onPressed: () => _applyFilters(
                data,
                filters.copyWith(classifyId: '', classifyName: ''),
              ),
            ),
            for (final AdminClassifyOption option in _classifies)
              PopupMenuItem(
                label: option.classifyName,
                checked: filters.classifyId == option.classifyId,
                onPressed: () => _applyFilters(
                  data,
                  filters.copyWith(
                    classifyId: option.classifyId,
                    classifyName: option.classifyName,
                  ),
                ),
              ),
          ],
        ),
      PopupMenuItem(
        glyph: AppGlyphs.clock,
        label: '活动时间',
        detail: filters.rangeLabel.isEmpty ? '全部' : filters.rangeLabel,
        onPressed: () => _pickRange(data),
      ),
      if (!volunteer)
        PopupMenuItem(
          glyph: AppGlyphs.verified,
          label: '学时确认',
          detail: switch (filters.scoreFlag) {
            '1' => '已确认',
            '0' => '未确认',
            _ => '全部',
          },
          subItems: <PopupMenuItem>[
            PopupMenuItem(
              label: '全部',
              checked: filters.scoreFlag.isEmpty,
              onPressed: () =>
                  _applyFilters(data, filters.copyWith(scoreFlag: '')),
            ),
            PopupMenuItem(
              label: '已确认',
              checked: filters.scoreFlag == '1',
              onPressed: () =>
                  _applyFilters(data, filters.copyWith(scoreFlag: '1')),
            ),
            PopupMenuItem(
              label: '未确认',
              checked: filters.scoreFlag == '0',
              onPressed: () =>
                  _applyFilters(data, filters.copyWith(scoreFlag: '0')),
            ),
          ],
        ),
      if (count > 0)
        PopupMenuItem(
          glyph: AppGlyphs.reset,
          label: '清除筛选',
          detail: '$count 项',
          onPressed: () => _applyFilters(data, const _ActivityFilters()),
        ),
    ];
    return items;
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
    final _KindData active = _data[_kind]!;
    final int activeFilters = active.filters.activeCount;

    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: _autoRefresh,
      child: AppPageScaffold(
        title: '活动',
        onTitleTap: _scrollToTop,
        search: AppBarSearch(
          controller: _searchController,
          hintText: '搜索活动名称',
          onSubmitted: _submitSearch,
        ),
        searching: _searching,
        onSearchingChanged: _toggleSearch,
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
                PopupMenu(items: _filterItems(_data[_kind]!)),
          ),
          PopupAnchor(
            targetBuilder: (PopupOpen open) => AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.add, size: 24),
              tooltip: '创建活动',
              onPressed: open,
            ),
            popupBuilder: (BuildContext popupContext) {
              final bool showSubtitles = AppSubtitleScope.visibleOf(
                popupContext,
              );
              return PopupMenu(
                items: <PopupMenuItem>[
                  for (final AdminActivityKind kind in AdminActivityKind.values)
                    PopupMenuItem(
                      glyph: kind == AdminActivityKind.volunteer
                          ? AppGlyphs.volunteer
                          : AppGlyphs.palette,
                      label: kind.label,
                      subtitle: showSubtitles ? '创建${kind.label}' : null,
                      onPressed: () => _openCreate(kind),
                    ),
                ],
              );
            },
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
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppTabStrip(
                controller: _pages,
                labels: AdminActivityKind.values
                    .map((AdminActivityKind kind) => kind.label)
                    .toList(growable: false),
                selected: _kind.index,
                onSelected: _selectTab,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: _onPageChanged,
                children: <Widget>[
                  for (final AdminActivityKind kind in AdminActivityKind.values)
                    _buildKind(kind, pullRefresh),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKind(AdminActivityKind kind, bool pullRefresh) {
    final _KindData data = _data[kind]!;
    if (data.rows.isEmpty) {
      return PullToRefresh(
        enabled: pullRefresh,
        onRefresh: _pullRefresh,
        controller: data.scroll,
        padding: EdgeInsets.zero,
        sliver: SliverMainAxisGroup(
          slivers: <Widget>[
            ..._buildEmptySlivers(data),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      );
    }
    return PullToRefresh(
      enabled: pullRefresh,
      onRefresh: _pullRefresh,
      controller: data.scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      semanticChildCount: data.entries.length,
      sliver: KeyedAnimatedList<_ActivityEntry>(
        items: data.entries,
        keyOf: (_ActivityEntry entry) => entry.key,
        estimatedItemExtent: 124,
        itemBuilder: (BuildContext context, _ActivityEntry entry) {
          if (entry.footer) {
            return _Footer(data: data, onRetry: () => _loadMore(data));
          }
          final AdminActivityRow row = entry.row!;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.gap),
            child: _ActivityCard(
              key: ValueKey<String>('admin-activity-${row.activityId}'),
              row: row,
              volunteer: data.volunteer,
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildEmptySlivers(_KindData data) {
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
              icon: const Icon(LucideIcons.cloudOff, size: 30),
              action: AppButton(
                label: '重新加载',
                tone: AppButtonTone.neutral,
                onPressed: () => _reload(data.kind),
              ),
            ),
          ),
        ),
      ];
    }
    final bool narrowed =
        data.filters.activeCount > 0 || data.keyword.isNotEmpty;
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppStateView(
            title: narrowed ? '没有符合条件的活动' : '暂无${data.kind.label}',
            description: narrowed ? '换个关键词或筛选条件试试' : null,
            icon: const Icon(LucideIcons.calendarX, size: 30),
          ),
        ),
      ),
    ];
  }
}

/// State kept separately for each kind tab, so swiping between 志愿 and 文体
/// keeps each list, its filters and its scroll position.
class _KindData {
  _KindData(this.kind);

  final AdminActivityKind kind;
  final ScrollController scroll = ScrollController();
  _ActivityFilters filters = const _ActivityFilters();
  String keyword = '';
  List<AdminActivityRow> rows = const <AdminActivityRow>[];
  List<_ActivityEntry> entries = const <_ActivityEntry>[
    _ActivityEntry.footer(),
  ];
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

  bool get volunteer => kind == AdminActivityKind.volunteer;

  bool get isFiltered => keyword.isNotEmpty || filters.activeCount > 0;

  void rebuildEntries() {
    entries = <_ActivityEntry>[
      for (final AdminActivityRow row in rows) _ActivityEntry.item(row),
      const _ActivityEntry.footer(),
    ];
  }
}

class _ActivityEntry {
  const _ActivityEntry.item(this.row) : footer = false;
  const _ActivityEntry.footer() : row = null, footer = true;

  final AdminActivityRow? row;
  final bool footer;

  String get key => footer ? '__footer__' : 'activity:${row!.activityId}';
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({super.key, required this.row, required this.volunteer});

  final AdminActivityRow row;
  final bool volunteer;

  static const double _cover = 92;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String? duration = _durationLabel();
    final String date = _dateOnly(row.activityStartTime);
    final String meta = <String>[
      if (date.isNotEmpty) date,
      ?duration,
      if (!volunteer && row.studentName.isNotEmpty) row.studentName,
      if (volunteer && row.leaderName.isNotEmpty) row.leaderName,
    ].join('  ·  ');
    final String host = row.hostLabel.trim().isEmpty ? '—' : row.hostLabel;
    final bool hasFlags =
        row.scoreFlag == '1' ||
        (!volunteer && row.suggestFlag == '1') ||
        row.historyFlag == '1';

    return OpenContainer<void>(
      transition: OpenContainerTransition.zoom,
      clipBehavior: Clip.antiAlias,
      closedShape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      openBuilder:
          (BuildContext context, CloseContainerActionCallback<void> close) =>
              AdminActivityDetailPage(
                kind: volunteer
                    ? AdminActivityKind.volunteer
                    : AdminActivityKind.cultural,
                activityId: row.activityId,
                listCover: row.activityAvatar,
                listDuration: _rawDuration() ?? '',
              ),
      closedBuilder: (BuildContext context, VoidCallback open) => Card(
        padding: const EdgeInsets.all(10),
        radius: AppRadii.card,
        onPressed: open,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipOval(
              child: SizedBox(
                width: _cover,
                height: _cover,
                child: _AdminActivityCover(
                  url: row.activityAvatar,
                  cultural: !volunteer,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _cover),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            row.activityName.isEmpty
                                ? '未命名活动'
                                : row.activityName,
                            maxLines: 2,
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
                        ActivityStatusChip(status: row.status),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: <Widget>[
                        Icon(
                          LucideIcons.landmark,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (row.activityClassifyName.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          AppPill(
                            label: row.activityClassifyName,
                            background: colors.surfaceContainerHigh,
                            foreground: colors.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                    if (meta.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (hasFlags) ...<Widget>[
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          if (row.scoreFlag == '1')
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: AppPill(
                                label: '学时已确认',
                                background: colors.primaryContainer,
                                foreground: colors.onPrimaryContainer,
                              ),
                            ),
                          if (!volunteer && row.suggestFlag == '1')
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: AppPill(
                                label: '已推荐',
                                background: colors.tertiaryContainer,
                                foreground: colors.onTertiaryContainer,
                              ),
                            ),
                          if (row.historyFlag == '1')
                            AppPill(
                              label: '历史活动',
                              background: colors.surfaceContainerHighest,
                              foreground: colors.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _dateOnly(String value) {
    final int space = value.indexOf(' ');
    return space > 0 ? value.substring(0, space) : value;
  }

  String? _rawDuration() {
    final String raw = volunteer
        ? (row.serviceTime.isNotEmpty ? row.serviceTime : row.attendTime)
        : row.attendTime;
    final String value = raw.trim();
    if (value.isEmpty) return null;
    final double? number = double.tryParse(value);
    if (number != null && number == 0) return null;
    return value;
  }

  String? _durationLabel() {
    final String? value = _rawDuration();
    if (value == null) return null;
    return '$value ${volunteer ? '小时' : '学分'}';
  }
}

class _AdminActivityCover extends StatelessWidget {
  const _AdminActivityCover({required this.url, required this.cultural});

  final String url;
  final bool cultural;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (url.isEmpty) {
      return Container(
        color: colors.primaryContainer,
        alignment: Alignment.center,
        child: cultural
            ? GlyphIcon(
                AppGlyphs.palette,
                size: 26,
                color: colors.onPrimaryContainer.withValues(alpha: 0.7),
              )
            : Icon(
                LucideIcons.heartHandshake,
                size: 26,
                color: colors.onPrimaryContainer.withValues(alpha: 0.7),
              ),
      );
    }
    return AppNetworkImage(url: url, fit: BoxFit.cover, memCacheWidth: 540);
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.data, required this.onRetry});

  final _KindData data;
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
            AppButton(
              label: '点此重试',
              tone: AppButtonTone.neutral,
              height: 32,
              onPressed: onRetry,
            ),
          ],
        ),
      );
    }
    if (data.noMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            data.total > 0 ? '共 ${data.total} 个活动 · 没有更多了' : '没有更多了',
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}

class _ActivityFilters {
  const _ActivityFilters({
    this.status = '',
    this.classifyId = '',
    this.classifyName = '',
    this.scoreFlag = '',
    this.startTime = '',
    this.endTime = '',
    this.rangeLabel = '',
  });

  final String status;
  final String classifyId;
  final String classifyName;
  final String scoreFlag;
  final String startTime;
  final String endTime;
  final String rangeLabel;

  int get activeCount =>
      (status.isNotEmpty ? 1 : 0) +
      (classifyId.isNotEmpty ? 1 : 0) +
      (scoreFlag.isNotEmpty ? 1 : 0) +
      (startTime.isNotEmpty || endTime.isNotEmpty ? 1 : 0);

  bool sameAs(_ActivityFilters other) =>
      status == other.status &&
      classifyId == other.classifyId &&
      scoreFlag == other.scoreFlag &&
      startTime == other.startTime &&
      endTime == other.endTime;

  _ActivityFilters copyWith({
    String? status,
    String? classifyId,
    String? classifyName,
    String? scoreFlag,
    String? startTime,
    String? endTime,
    String? rangeLabel,
  }) {
    return _ActivityFilters(
      status: status ?? this.status,
      classifyId: classifyId ?? this.classifyId,
      classifyName: classifyName ?? this.classifyName,
      scoreFlag: scoreFlag ?? this.scoreFlag,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      rangeLabel: rangeLabel ?? this.rangeLabel,
    );
  }
}
