import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/error_message.dart';
import '../../auth/state/session_controller.dart';
import '../data/todo_api.dart';
import '../domain/todo_models.dart';

/// One tab's messages, held whole so a tab switch never mixes two datasets.
class TodoTabData {
  const TodoTabData({
    this.rows = const <TodoItem>[],
    this.loading = true,
    this.loadingMore = false,
    this.noMore = false,
    this.error = '',
    this.total = 0,
  });

  final List<TodoItem> rows;
  final bool loading;
  final bool loadingMore;
  final bool noMore;
  final String error;
  final int total;

  TodoTabData copyWith({
    List<TodoItem>? rows,
    bool? loading,
    bool? loadingMore,
    bool? noMore,
    String? error,
    int? total,
  }) {
    return TodoTabData(
      rows: rows ?? this.rows,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      noMore: noMore ?? this.noMore,
      error: error ?? this.error,
      total: total ?? this.total,
    );
  }
}

class TodoState {
  const TodoState({
    this.tab = TodoTab.todo,
    this.tabs = const <TodoTab, TodoTabData>{},
    this.keyword = '',
    this.selectedIds = const <String>[],
    this.approving = false,
    this.fabActive = false,
  });

  final TodoTab tab;
  final Map<TodoTab, TodoTabData> tabs;
  final String keyword;
  final List<String> selectedIds;
  final bool approving;
  final bool fabActive;

  TodoTabData get data => tabs[tab] ?? const TodoTabData();

  bool get allSelected =>
      data.rows.isNotEmpty &&
      data.rows.every((TodoItem row) => selectedIds.contains(row.businessId));

  TodoState copyWith({
    TodoTab? tab,
    Map<TodoTab, TodoTabData>? tabs,
    String? keyword,
    List<String>? selectedIds,
    bool? approving,
    bool? fabActive,
  }) {
    return TodoState(
      tab: tab ?? this.tab,
      tabs: tabs ?? this.tabs,
      keyword: keyword ?? this.keyword,
      selectedIds: selectedIds ?? this.selectedIds,
      approving: approving ?? this.approving,
      fabActive: fabActive ?? this.fabActive,
    );
  }
}

final NotifierProvider<TodoController, TodoState> todoControllerProvider =
    NotifierProvider<TodoController, TodoState>(TodoController.new);

/// Pagination cursors kept per tab; each tab loads on its own first visit.
class _TabCursor {
  int pageNum = 1;
  int seq = 0;
  bool started = false;
  bool loaded = false;
  bool localFilter = false;
}

class TodoController extends Notifier<TodoState> {
  final Map<TodoTab, _TabCursor> _cursors = <TodoTab, _TabCursor>{};
  Timer? _searchTimer;

  TodoApi get _api => ref.read(todoApiProvider);

  @override
  TodoState build() {
    // A different account must never reuse the previous list or selection.
    ref.watch(
      sessionProvider.select((SessionState value) => value.user?.userId),
    );
    _dropAll();
    _searchTimer?.cancel();
    _searchTimer = null;
    ref.onDispose(() => _searchTimer?.cancel());
    Future<void>.microtask(() => ensureLoaded(TodoTab.todo));
    return const TodoState();
  }

  /// Invalidates every in-flight load before dropping its cursor.
  void _dropAll() {
    for (final _TabCursor cursor in _cursors.values) {
      cursor.seq++;
      cursor.started = false;
      cursor.loaded = false;
    }
    _cursors.clear();
  }

  Future<void> switchTab(TodoTab tab) async {
    if (state.tab == tab) return;
    state = state.copyWith(
      tab: tab,
      selectedIds: const <String>[],
      fabActive: false,
    );
    await ensureLoaded(tab);
  }

  Future<void> ensureLoaded(TodoTab tab) async {
    final _TabCursor? cursor = _cursors[tab];
    if (cursor != null && (cursor.started || cursor.loaded)) return;
    await _fetch(tab, reset: true);
  }

  /// Debounced title search; typing restarts every tab from page 1.
  void setKeyword(String value) {
    if (state.keyword == value) return;
    state = state.copyWith(keyword: value);
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      _searchTimer = null;
      _dropAll();
      unawaited(_fetch(state.tab, reset: true));
    });
  }

  /// The bar's refresh button restarts the current tab from page 1.
  Future<void> refresh() => _fetch(state.tab, reset: true);

  Future<void> loadMore() async {
    final TodoTabData data = state.data;
    if (data.loading || data.loadingMore || data.noMore) return;
    await _fetch(state.tab, reset: false);
  }

  /// Retry one failed incremental load while keeping the existing rows.
  Future<void> retryLoadMore() async {
    final TodoTabData data = state.data;
    if (data.loading || data.loadingMore) return;
    _setTab(state.tab, data.copyWith(error: ''));
    await loadMore();
  }

  void toggleSelect(String businessId) {
    final List<String> next = List<String>.of(state.selectedIds);
    if (next.contains(businessId)) {
      next.remove(businessId);
    } else {
      next.add(businessId);
    }
    state = state.copyWith(
      selectedIds: next,
      fabActive: next.isEmpty ? false : state.fabActive,
    );
  }

  void toggleSelectAll() {
    final List<String> next = state.allSelected
        ? const <String>[]
        : state.data.rows
              .map((TodoItem row) => row.businessId)
              .toList(growable: false);
    state = state.copyWith(
      selectedIds: next,
      fabActive: next.isEmpty ? false : state.fabActive,
    );
  }

  void toggleFab() => state = state.copyWith(fabActive: !state.fabActive);

  void closeFab() => state = state.copyWith(fabActive: false);

  /// Approve (1) or reject (2) the current selection; null when nothing is selected.
  Future<TodoAuditFeedback?> runAudit(int auditStatus) async {
    final int count = state.selectedIds.length;
    if (count == 0) return null;
    final List<String> ids = List<String>.of(state.selectedIds);
    state = state.copyWith(approving: true);
    try {
      final ApiResult result = await _api.audit(
        ids: ids,
        auditStatus: auditStatus,
      );
      if (result.code != 200) {
        final String message = result.message;
        throw ApiException(
          message.isNotEmpty ? message : '操作失败（${result.code}）',
        );
      }
      state = state.copyWith(approving: false);
      // Both tabs change: a handled item leaves the todo list for the done one.
      _dropAll();
      unawaited(_fetch(state.tab, reset: true));
      return TodoAuditFeedback(
        success: true,
        title: auditStatus == TodoAuditStatus.approve ? '已通过' : '已驳回',
        description: '已处理 $count 项待办',
      );
    } catch (error) {
      state = state.copyWith(approving: false);
      return TodoAuditFeedback(
        success: false,
        title: '操作失败',
        description: errorMessage(error),
      );
    }
  }

  TodoTabData _dataOf(TodoTab tab) =>
      state.tabs[tab] ?? const TodoTabData();

  void _setTab(TodoTab tab, TodoTabData data) {
    state = state.copyWith(
      tabs: <TodoTab, TodoTabData>{...state.tabs, tab: data},
    );
  }

  /// Load one batch for [tab]; [reset] drops that tab's rows and restarts it.
  Future<void> _fetch(TodoTab tab, {required bool reset}) async {
    final _TabCursor cursor = _cursors.putIfAbsent(tab, _TabCursor.new);
    final TodoTabData data = _dataOf(tab);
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
    final String needle = state.keyword.trim();
    if (reset) {
      cursor.pageNum = 1;
      cursor.localFilter = false;
      state = state.copyWith(
        selectedIds: const <String>[],
        fabActive: false,
      );
      _setTab(
        tab,
        data.copyWith(
          rows: const <TodoItem>[],
          total: 0,
          noMore: false,
          loading: true,
          loadingMore: false,
          error: '',
        ),
      );
    } else {
      _setTab(tab, data.copyWith(loadingMore: true, error: ''));
    }
    try {
      while (true) {
        final ApiResult result = await _api.listTodo(
          pageNum: cursor.pageNum,
          messageStatus: tab.value,
          messageTitle: cursor.localFilter
              ? null
              : (needle.isEmpty ? null : needle),
        );
        if (seq != cursor.seq) return;
        result.ensureSuccess();

        final List<Map<String, dynamic>> source = result.rows;
        // Title search hit nothing: drop the param and scan the raw first page.
        if (!cursor.localFilter &&
            needle.isNotEmpty &&
            cursor.pageNum == 1 &&
            source.isEmpty) {
          cursor.localFilter = true;
          cursor.pageNum = 1;
          continue;
        }

        cursor.pageNum++;
        final List<TodoItem> matched = cursor.localFilter
            ? source
                  .map(TodoItem.fromJson)
                  .where((TodoItem row) => row.matchesKeyword(needle))
                  .toList(growable: false)
            : source.map(TodoItem.fromJson).toList(growable: false);
        final TodoTabData current = _dataOf(tab);
        final List<TodoItem> merged = <TodoItem>[...current.rows, ...matched];
        final int total = cursor.localFilter ? merged.length : result.total;
        final bool exhausted =
            source.length < TodoListConfig.pageSize ||
            (!cursor.localFilter && merged.length >= total);
        _setTab(
          tab,
          current.copyWith(rows: merged, total: total, noMore: exhausted),
        );
        if (exhausted) break;
        // Server mode needs one page only; local mode keeps scanning empty pages.
        if (!cursor.localFilter || matched.isNotEmpty) break;
      }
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
}
