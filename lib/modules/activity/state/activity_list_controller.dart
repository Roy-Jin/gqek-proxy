import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_result.dart';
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
  });

  final List<ActivityItem> rows;
  final bool loading;
  final bool loadingMore;
  final bool noMore;
  final String error;

  ActivityTabData copyWith({
    List<ActivityItem>? rows,
    bool? loading,
    bool? loadingMore,
    bool? noMore,
    String? error,
  }) {
    return ActivityTabData(
      rows: rows ?? this.rows,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      noMore: noMore ?? this.noMore,
      error: error ?? this.error,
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
class _TabCursor {
  int serverPage = 1;
  int seq = 0;
  bool started = false;
  bool loaded = false;
  Set<String> orgMaintainerIds = <String>{};
  Set<String> seenIds = <String>{};
}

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
    Future<void>.microtask(() => ensureLoaded(ActivityTab.volunteer));
    return const ActivityListState();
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

  Future<void> refresh() => _load(state.tab, reset: true);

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

  Future<void> _load(ActivityTab tab, {required bool reset}) async {
    final _TabCursor cursor = _cursors.putIfAbsent(tab, _TabCursor.new);
    final ActivityTabData data = _dataOf(tab);
    if (reset) {
      if (cursor.started) return;
    } else if (!cursor.loaded ||
        data.loading ||
        data.loadingMore ||
        data.noMore) {
      return;
    }
    final int seq = ++cursor.seq;
    cursor.started = true;
    if (reset) {
      cursor.serverPage = 1;
      cursor.orgMaintainerIds = <String>{};
      cursor.seenIds = <String>{};
    }
    _setTab(
      tab,
      data.copyWith(
        rows: reset ? const <ActivityItem>[] : data.rows,
        loading: reset,
        loadingMore: !reset,
        noMore: false,
        error: '',
      ),
    );
    try {
      await _fetchBatch(tab, cursor, seq);
    } catch (error) {
      if (seq != cursor.seq) return;
      _setTab(tab, _dataOf(tab).copyWith(error: errorMessage(error)));
    } finally {
      if (seq == cursor.seq) {
        _setTab(tab, _dataOf(tab).copyWith(loading: false, loadingMore: false));
        cursor.loaded = true;
        cursor.started = false;
      }
    }
  }

  Future<void> _fetchBatch(
    ActivityTab tab,
    _TabCursor cursor,
    int seq,
  ) async {
    final List<Map<String, dynamic>> collected = <Map<String, dynamic>>[];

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
        _setTab(tab, _dataOf(tab).copyWith(noMore: true));
      }
      collected.addAll(result.rows);
      return true;
    }

    if (!await pullPage()) return;
    _collectAnchors(cursor, collected);
    List<ActivityItem> items = _selectOrgRows(tab, cursor, collected);

    if (items.length < ActivityListConfig.minBatchItems &&
        !_dataOf(tab).noMore) {
      if (!await pullPage()) return;
      _collectAnchors(cursor, collected);
      items = _selectOrgRows(tab, cursor, collected);
    }

    final ActivityTabData data = _dataOf(tab);
    _setTab(tab, data.copyWith(rows: <ActivityItem>[...data.rows, ...items]));
    for (final ActivityItem item in items) {
      cursor.seenIds.add(item.activityId);
    }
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
