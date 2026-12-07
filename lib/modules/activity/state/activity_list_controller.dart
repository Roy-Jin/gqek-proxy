import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_result.dart';
import '../../../core/state/refresh_policy.dart';
import '../../../core/utils/error_message.dart';
import '../../auth/state/session_controller.dart';
import '../data/activity_api.dart';
import '../domain/activity_models.dart';

/// One tab's list, held whole so a tab switch never mixes two datasets.
class ActivityTabData {
  const ActivityTabData({
    this.rows = const <ActivityItem>[],
    this.loading = true,
    this.loadingMore = false,
    this.noMore = false,
    this.error = '',
    this.refreshError = '',
  });

  final List<ActivityItem> rows;
  final bool loading;
  final bool loadingMore;

  final bool noMore;
  final String error;

  /// Failure of an atomic refresh that kept the previous [rows].
  final String refreshError;

  ActivityTabData copyWith({
    List<ActivityItem>? rows,
    bool? loading,
    bool? loadingMore,
    bool? noMore,
    String? error,
    String? refreshError,
  }) {
    return ActivityTabData(
      rows: rows ?? this.rows,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      noMore: noMore ?? this.noMore,
      error: error ?? this.error,
      refreshError: refreshError ?? this.refreshError,
    );
  }
}

class ActivityListState {
  const ActivityListState({
    this.tab = ActivityTab.volunteer,
    this.tabs = const <ActivityTab, ActivityTabData>{},
  });

  final ActivityTab tab;
  final Map<ActivityTab, ActivityTabData> tabs;

  ActivityTabData get data => tabs[tab] ?? const ActivityTabData();

  ActivityListState copyWith({
    ActivityTab? tab,
    Map<ActivityTab, ActivityTabData>? tabs,
  }) {
    return ActivityListState(tab: tab ?? this.tab, tabs: tabs ?? this.tabs);
  }
}

final NotifierProvider<ActivityListController, ActivityListState>
activityListProvider =
    NotifierProvider<ActivityListController, ActivityListState>(
      ActivityListController.new,
    );

/// Pagination cursors kept per tab; a tab that has never been shown loads on
/// first visit instead of holding up the one already on screen.
typedef _ActivityBatch = ({List<ActivityItem> items, bool noMore});

class _TabCursor {
  int serverPage = 1;
  int seq = 0;
  bool started = false;
  bool loaded = false;
  DateTime? lastLoadedAt;
  String rowsSignature = '';
  Set<String> orgMaintainerIds = <String>{};
  Set<String> seenIds = <String>{};

  bool get fresh =>
      lastLoadedAt != null &&
      DateTime.now().difference(lastLoadedAt!) < pageRefreshThrottle;
}

/// Identifies what the cards actually show, so a refresh that returns the
/// same rows can skip replacing the list and its animations.
String _activitySignature(List<ActivityItem> rows) => rows
    .map(
      (ActivityItem row) =>
          '${row.activityId}|${row.status}|${row.memberNum}|${row.duration}|'
          '${row.activityName}|${row.activityAvatarUrl}|${row.maintainerName}|'
          '${row.activityClassifyName}|${row.activityStartTime}|'
          '${row.activityEndTime}',
    )
    .join('\n');

class ActivityListController extends Notifier<ActivityListState> {
  final Map<ActivityTab, _TabCursor> _cursors = <ActivityTab, _TabCursor>{};

  ActivityApi get _api => ref.read(activityApiProvider);

  String get _userId => ref.read(sessionProvider).user?.userId ?? '';

  @override
  ActivityListState build() {
    // A different account must never reuse the previous lists.
    ref.watch(
      sessionProvider.select((SessionState value) => value.user?.userId),
    );
    _cursors.clear();
    // Show the account's cached lists at once; the load below replaces them.
    final Map<ActivityTab, ActivityTabData> tabs =
        <ActivityTab, ActivityTabData>{};
    for (final ActivityTab tab in ActivityTab.values) {
      _restoreCache(tab, tabs);
    }
    Future<void>.microtask(() => ensureLoaded(ActivityTab.volunteer));
    return ActivityListState(tabs: tabs);
  }

  String _cacheFeature(ActivityTab tab) => 'activity-${tab.query}';

  void _restoreCache(ActivityTab tab, Map<ActivityTab, ActivityTabData> tabs) {
    final Map<String, dynamic>? json = ref
        .read(appStorageProvider)
        .readCache(_userId, _cacheFeature(tab));
    if (json == null) return;
    final List<ActivityItem> rows = (json['rows'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((Map item) => ActivityItem.fromCache(item.cast<String, dynamic>()))
        .toList(growable: false);
    if (rows.isEmpty) return;
    final _TabCursor cursor = _TabCursor();
    // A cold entry starts at the top, so only the first batch is revalidated;
    // the cached depth is not refetched page by page.
    cursor.serverPage = 1;
    cursor.rowsSignature = '${json['signature'] ?? ''}';
    _cursors[tab] = cursor;
    tabs[tab] = ActivityTabData(
      rows: rows,
      noMore: json['noMore'] == true,
      loading: false,
    );
  }

  /// Only the first batch is cached, so a cold entry costs one request.
  static const int _cacheRowLimit = ActivityListConfig.pageSize * 2;

  void _persistCache(ActivityTab tab, List<ActivityItem> rows, bool noMore) {
    final bool clamped = rows.length > _cacheRowLimit;
    final List<ActivityItem> cached = clamped
        ? rows.sublist(0, _cacheRowLimit)
        : rows;
    unawaited(
      ref.read(appStorageProvider).writeCache(
        _userId,
        _cacheFeature(tab),
        <String, Object?>{
          'rows': <Object?>[
            for (final ActivityItem row in cached) row.toJson(),
          ],
          'noMore': noMore && !clamped,
          'signature': _activitySignature(cached),
        },
      ),
    );
  }

  Future<void> switchTab(ActivityTab tab) async {
    if (state.tab == tab) return;
    state = state.copyWith(tab: tab);
    await ensureLoaded(tab);
  }

  Future<void> ensureLoaded(ActivityTab tab) async {
    final _TabCursor? cursor = _cursors[tab];
    if (cursor != null && (cursor.started || cursor.loaded)) return;
    await _load(tab, reset: true);
  }

  /// Atomic refresh: the current rows stay on screen until the new batch is
  /// complete, then the whole list is replaced in one state change.
  ///
  /// [force] is false for automatic triggers, which reuse data fetched within
  /// [pageRefreshThrottle]. [silent] suppresses failure toasts for automatic
  /// triggers.
  Future<void> refresh({bool force = true, bool silent = false}) =>
      _load(state.tab, reset: true, atomic: true, force: force, silent: silent);

  /// Refreshes one tab even when another tab is currently visible.
  Future<void> refreshTab(
    ActivityTab tab, {
    bool force = true,
    bool silent = false,
  }) => _load(tab, reset: true, atomic: true, force: force, silent: silent);

  void clearRefreshError() {
    final ActivityTabData data = state.data;
    if (data.refreshError.isEmpty) return;
    _setTab(state.tab, data.copyWith(refreshError: ''));
  }

  Future<void> loadMore() async {
    final ActivityTabData data = state.data;
    if (data.loading || data.loadingMore || data.noMore) return;
    await _load(state.tab, reset: false);
  }

  /// Retry one failed incremental load while keeping the existing rows.
  Future<void> retryLoadMore() async {
    final ActivityTabData data = state.data;
    if (data.loading || data.loadingMore) return;
    _setTab(state.tab, data.copyWith(error: ''));
    await loadMore();
  }

  ActivityTabData _dataOf(ActivityTab tab) =>
      state.tabs[tab] ?? const ActivityTabData();

  void _setTab(ActivityTab tab, ActivityTabData data) {
    state = state.copyWith(
      tabs: <ActivityTab, ActivityTabData>{...state.tabs, tab: data},
    );
  }

  Future<void> _load(
    ActivityTab tab, {
    required bool reset,
    bool atomic = false,
    bool force = true,
    bool silent = false,
  }) async {
    final _TabCursor cursor = _cursors.putIfAbsent(tab, _TabCursor.new);
    final ActivityTabData data = _dataOf(tab);
    if (reset) {
      if (cursor.started) return;
      if (atomic && !force && cursor.fresh) return;
    } else if (!cursor.loaded ||
        cursor.started ||
        data.loading ||
        data.loadingMore ||
        data.noMore) {
      return;
    }
    final int seq = ++cursor.seq;
    cursor.started = true;
    // A refresh with rows on screen (including a cached placeholder) keeps
    // them until the new batch is ready; a first load still shows the skeleton.
    final bool keepRows = reset && data.rows.isNotEmpty;
    // A kept list still paginates from where it was, so the refresh walks a
    // draft cursor and only commits it once the batch is ready.
    final _TabCursor working = keepRows ? _TabCursor() : cursor;
    if (keepRows) working.seq = seq;
    if (reset) {
      working.serverPage = 1;
      working.orgMaintainerIds = <String>{};
      working.seenIds = <String>{};
    }
    if (!keepRows) {
      _setTab(
        tab,
        data.copyWith(
          rows: reset ? const <ActivityItem>[] : data.rows,
          loading: reset,
          loadingMore: !reset,
          noMore: false,
          error: '',
          refreshError: '',
        ),
      );
    }
    try {
      // A refresh refetches as many pages as are currently loaded, so the list
      // keeps its depth instead of collapsing back to the first page.
      final int targetPages = keepRows
          ? (cursor.serverPage > 1 ? cursor.serverPage - 1 : 1)
          : 1;
      final _ActivityBatch batch = await _fetchRows(
        tab,
        working,
        seq,
        targetPages: targetPages,
      );
      if (seq != cursor.seq) return;
      final ActivityTabData current = _dataOf(tab);
      final List<ActivityItem> rows = reset
          ? batch.items
          : <ActivityItem>[...current.rows, ...batch.items];
      final String signature = _activitySignature(rows);
      // An automatic refresh that returns the same cards is a no-op: no state
      // update, no list diff and no animations.
      final bool unchanged =
          keepRows &&
          signature == cursor.rowsSignature &&
          batch.noMore == current.noMore;
      if (!unchanged) {
        _setTab(
          tab,
          current.copyWith(
            rows: rows,
            noMore: batch.noMore,
            loading: false,
            loadingMore: false,
            error: '',
            refreshError: '',
          ),
        );
        cursor.rowsSignature = signature;
      }
      if (keepRows) {
        cursor.serverPage = working.serverPage;
        cursor.orgMaintainerIds = working.orgMaintainerIds;
        cursor.seenIds = working.seenIds;
      }
      cursor.lastLoadedAt = DateTime.now();
      // Load-more only extends the visible list; the cached first batch stays.
      if (reset && !unchanged) {
        _persistCache(tab, rows, batch.noMore);
      }
    } catch (error) {
      if (seq != cursor.seq) return;
      final String message = errorMessage(error);
      final ActivityTabData current = _dataOf(tab);
      if (reset && atomic && current.rows.isNotEmpty) {
        // A failed refresh keeps the previous rows; automatic triggers stay
        // quiet instead of toasting on every resume.
        if (!silent) {
          _setTab(
            tab,
            current.copyWith(
              refreshError: message,
              loading: false,
              loadingMore: false,
            ),
          );
        }
      } else {
        _setTab(
          tab,
          current.copyWith(error: message, loading: false, loadingMore: false),
        );
      }
    } finally {
      if (seq == cursor.seq) {
        final ActivityTabData current = _dataOf(tab);
        if (current.loading || current.loadingMore) {
          _setTab(tab, current.copyWith(loading: false, loadingMore: false));
        }
        cursor.loaded = true;
        cursor.started = false;
      }
    }
  }

  /// Pulls one batch without touching the visible rows, so the caller can
  /// commit it atomically. [targetPages] is the number of pages to walk; a
  /// refresh passes the depth already loaded, an incremental load one.
  Future<_ActivityBatch> _fetchRows(
    ActivityTab tab,
    _TabCursor cursor,
    int seq, {
    int targetPages = 1,
  }) async {
    final List<Map<String, dynamic>> collected = <Map<String, dynamic>>[];
    bool noMore = false;

    Future<bool> pullPage() async {
      final ApiResult result = await _api.listActivities(
        tab: tab,
        pageNum: cursor.serverPage,
        userId: _userId,
      );
      if (seq != cursor.seq) return false;
      result.ensureSuccess();
      cursor.serverPage++;
      if (result.rows.length < ActivityListConfig.pageSize) {
        noMore = true;
      }
      collected.addAll(result.rows);
      return true;
    }

    List<ActivityItem> items = const <ActivityItem>[];
    int pulled = 0;
    while (pulled < targetPages && !noMore) {
      if (!await pullPage()) {
        return (items: items, noMore: noMore);
      }
      pulled++;
      _collectAnchors(cursor, collected);
      items = _selectOrgRows(tab, cursor, collected);
    }

    if (items.length < ActivityListConfig.minBatchItems && !noMore) {
      if (!await pullPage()) {
        return (items: items, noMore: noMore);
      }
      _collectAnchors(cursor, collected);
      items = _selectOrgRows(tab, cursor, collected);
    }

    for (final ActivityItem item in items) {
      cursor.seenIds.add(item.activityId);
    }
    return (items: items, noMore: noMore);
  }

  /// Org anchor: maintainerId of rows the current user created.
  void _collectAnchors(_TabCursor cursor, List<Map<String, dynamic>> list) {
    final String userId = _userId;
    if (userId.isEmpty) return;
    for (final Map<String, dynamic> raw in list) {
      final String createBy = '${raw['createBy'] ?? ''}';
      final String maintainerId = '${raw['maintainerId'] ?? ''}';
      if (createBy == userId && maintainerId.isNotEmpty) {
        cursor.orgMaintainerIds.add(maintainerId);
      }
    }
  }

  /// Dedup by activityId, keep rows whose maintainerId belongs to the anchor set.
  List<ActivityItem> _selectOrgRows(
    ActivityTab tab,
    _TabCursor cursor,
    List<Map<String, dynamic>> list,
  ) {
    final Set<String> batchIds = <String>{};
    final List<ActivityItem> items = <ActivityItem>[];
    for (final Map<String, dynamic> raw in list) {
      final String id = '${raw['activityId'] ?? ''}';
      if (id.isEmpty || batchIds.contains(id) || cursor.seenIds.contains(id)) {
        continue;
      }
      batchIds.add(id);
      final String maintainerId = '${raw['maintainerId'] ?? ''}';
      if (maintainerId.isEmpty ||
          !cursor.orgMaintainerIds.contains(maintainerId)) {
        continue;
      }
      items.add(ActivityItem.fromJson(tab, raw));
    }
    return items;
  }
}
