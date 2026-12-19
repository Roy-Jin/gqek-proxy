import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../../../core/state/refresh_policy.dart';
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
    this.refreshError = '',
    this.total = 0,
  });

  final List<TodoItem> rows;
  final bool loading;
  final bool loadingMore;

  final bool noMore;
  final String error;

  /// Failure of an atomic refresh that kept the previous [rows].
  final String refreshError;
  final int total;

  TodoTabData copyWith({
    List<TodoItem>? rows,
    bool? loading,
    bool? loadingMore,
    bool? noMore,
    String? error,
    String? refreshError,
    int? total,
  }) {
    return TodoTabData(
      rows: rows ?? this.rows,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      noMore: noMore ?? this.noMore,
      error: error ?? this.error,
      refreshError: refreshError ?? this.refreshError,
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
typedef _TodoBatch = ({List<TodoItem> rows, int total, bool noMore});

class _TabCursor {
  int pageNum = 1;
  int seq = 0;
  bool started = false;
  bool loaded = false;
  bool localFilter = false;
  DateTime? lastLoadedAt;
  String rowsSignature = '';

  bool get fresh =>
      lastLoadedAt != null &&
      DateTime.now().difference(lastLoadedAt!) < pageRefreshThrottle;
}

/// Identifies what the cards actually show, so a refresh that returns the
/// same rows can skip replacing the list and its animations.
String _todoSignature(List<TodoItem> rows) => rows
    .map(
      (TodoItem row) =>
          '${row.id}|${row.messageStatus}|${row.messageType}|'
          '${row.messageBusinessType}|${row.messageTitle}|'
          '${row.messageContent}|${row.link}|${row.createTime}|'
          '${row.businessId}|${row.fromUserName}',
    )
    .join('\n');

class TodoController extends Notifier<TodoState> {
  final Map<TodoTab, _TabCursor> _cursors = <TodoTab, _TabCursor>{};

  TodoApi get _api => ref.read(todoApiProvider);

  @override
  TodoState build() {
    // A different account must never reuse the previous list or selection.
    ref.watch(
      sessionProvider.select((SessionState value) => value.user?.userId),
    );
    _dropAll();
    final Map<TodoTab, TodoTabData> cached = _restoreCache();
    Future<void>.microtask(() => ensureLoaded(TodoTab.todo));
    return TodoState(tabs: cached);
  }

  String _cacheFeature(TodoTab tab) => 'todo-${tab.name}';

  Map<TodoTab, TodoTabData> _restoreCache() {
    final Map<TodoTab, TodoTabData> tabs = <TodoTab, TodoTabData>{};
    final String scope = ref.read(sessionProvider).cacheScope;
    for (final TodoTab tab in TodoTab.values) {
      final Map<String, dynamic>? json = ref
          .read(appStorageProvider)
          .readCache(scope, _cacheFeature(tab));
      if (json == null) continue;
      final List<TodoItem> rows =
          (json['rows'] as List? ?? const <dynamic>[])
              .whereType<Map>()
              .map(
                (Map item) =>
                    TodoItem.fromJson(item.cast<String, dynamic>()),
              )
              .toList(growable: false);
      if (rows.isEmpty) continue;
      final int total = (json['total'] as num?)?.toInt() ?? rows.length;
      final bool noMore = json['noMore'] == true;
      tabs[tab] = TodoTabData(
        rows: rows,
        loading: false,
        noMore: noMore,
        total: total,
      );
      _cursors[tab] = _TabCursor()..rowsSignature = _todoSignature(rows);
    }
    return tabs;
  }

  void _persistCache(
    TodoTab tab,
    List<TodoItem> rows,
    int total,
    bool noMore,
  ) {
    final List<TodoItem> cached = rows
        .take(TodoListConfig.pageSize * 2)
        .toList(growable: false);
    unawaited(
      ref.read(appStorageProvider).writeCache(
        ref.read(sessionProvider).cacheScope,
        _cacheFeature(tab),
        <String, Object?>{
          'rows': <Object?>[for (final TodoItem row in cached) row.raw],
          'total': total,
          'noMore': noMore && cached.length == rows.length,
        },
      ),
    );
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
    final bool hasRows = _dataOf(tab).rows.isNotEmpty;
    await _fetch(tab, reset: true, atomic: hasRows, silent: hasRows);
  }

  /// Title search triggered explicitly from the search action.
  void setKeyword(String value) {
    if (state.keyword == value) return;
    state = state.copyWith(keyword: value);
    _dropAll();
    unawaited(_fetch(state.tab, reset: true));
  }

  /// Atomic refresh: the current rows stay on screen until the new batch is
  /// complete, then the whole list is replaced in one state change.
  ///
  /// [force] is false for automatic triggers, which reuse data fetched within
  /// [pageRefreshThrottle]. [silent] suppresses failure toasts for automatic
  /// triggers.
  Future<void> refresh({bool force = true, bool silent = false}) => _fetch(
    state.tab,
    reset: true,
    atomic: true,
    force: force,
    silent: silent,
  );

  void clearRefreshError() {
    final TodoTabData data = state.data;
    if (data.refreshError.isEmpty) return;
    _setTab(state.tab, data.copyWith(refreshError: ''));
  }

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
      state = state.copyWith(
        approving: false,
        selectedIds: const <String>[],
        fabActive: false,
      );
      // Both tabs change: a handled item leaves the todo list for the done one.
      _dropAll();
      unawaited(_fetch(state.tab, reset: true, atomic: true));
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

  TodoTabData _dataOf(TodoTab tab) => state.tabs[tab] ?? const TodoTabData();

  void _setTab(TodoTab tab, TodoTabData data) {
    state = state.copyWith(
      tabs: <TodoTab, TodoTabData>{...state.tabs, tab: data},
    );
  }

  /// Load one batch for [tab]; [reset] restarts that tab from page 1. With
  /// [atomic] the visible rows stay until the complete batch is ready.
  Future<void> _fetch(
    TodoTab tab, {
    required bool reset,
    bool atomic = false,
    bool force = true,
    bool silent = false,
  }) async {
    final _TabCursor cursor = _cursors.putIfAbsent(tab, _TabCursor.new);
    final TodoTabData data = _dataOf(tab);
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
    final String needle = state.keyword.trim();
    final bool keepRows = reset && atomic && data.rows.isNotEmpty;
    // A kept list still paginates from where it was, so the refresh walks a
    // draft cursor and only commits it once the batch is ready.
    final _TabCursor working = keepRows ? _TabCursor() : cursor;
    if (keepRows) working.seq = seq;
    if (reset) {
      working.pageNum = 1;
      working.localFilter = false;
      if (!keepRows) {
        state = state.copyWith(selectedIds: const <String>[], fabActive: false);
        _setTab(
          tab,
          data.copyWith(
            rows: const <TodoItem>[],
            total: 0,
            noMore: false,
            loading: true,
            loadingMore: false,
            error: '',
            refreshError: '',
          ),
        );
      }
    } else {
      _setTab(
        tab,
        data.copyWith(loadingMore: true, error: '', refreshError: ''),
      );
    }
    try {
      // A refresh refetches as many pages as are currently loaded, so the list
      // keeps its depth instead of collapsing back to the first page.
      final int targetPages = keepRows
          ? (cursor.pageNum > 1 ? cursor.pageNum - 1 : 1)
          : 1;
      final _TodoBatch batch = await _fetchRows(
        tab,
        working,
        seq,
        needle,
        reset ? const <TodoItem>[] : data.rows,
        targetPages: targetPages,
      );
      if (seq != cursor.seq) return;
      final TodoTabData current = _dataOf(tab);
      final String signature = _todoSignature(batch.rows);
      // An automatic refresh that returns the same cards is a no-op: no state
      // update, no list diff and no animations.
      final bool unchanged =
          keepRows &&
          signature == cursor.rowsSignature &&
          batch.noMore == current.noMore &&
          batch.total == current.total;
      if (!unchanged) {
        if (keepRows) {
          final Set<String> ids = <String>{
            for (final TodoItem row in batch.rows) row.businessId,
          };
          final List<String> selected = state.selectedIds
              .where(ids.contains)
              .toList(growable: false);
          state = state.copyWith(
            tabs: <TodoTab, TodoTabData>{
              ...state.tabs,
              tab: current.copyWith(
                rows: batch.rows,
                total: batch.total,
                noMore: batch.noMore,
                loading: false,
                loadingMore: false,
                error: '',
                refreshError: '',
              ),
            },
            selectedIds: selected,
            fabActive: selected.isNotEmpty && state.fabActive,
          );
        } else {
          _setTab(
            tab,
            current.copyWith(
              rows: batch.rows,
              total: batch.total,
              noMore: batch.noMore,
              loading: false,
              loadingMore: false,
              error: '',
              refreshError: '',
            ),
          );
        }
        cursor.rowsSignature = signature;
      }
      if (keepRows) {
        cursor.pageNum = working.pageNum;
        cursor.localFilter = working.localFilter;
      }
      cursor.lastLoadedAt = DateTime.now();
      if (needle.isEmpty) {
        _persistCache(tab, batch.rows, batch.total, batch.noMore);
      }
    } catch (error) {
      if (seq != cursor.seq) return;
      final String message = errorMessage(error);
      final TodoTabData current = _dataOf(tab);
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
        final TodoTabData current = _dataOf(tab);
        if (current.loading || current.loadingMore) {
          _setTab(tab, current.copyWith(loading: false, loadingMore: false));
        }
        cursor.loaded = true;
        cursor.started = false;
      }
    }
  }

  /// Pulls the whole visible batch without committing it, so the caller can
  /// replace the rows atomically. [targetPages] is the number of pages to walk;
  /// a refresh passes the depth already loaded, an incremental load one.
  Future<_TodoBatch> _fetchRows(
    TodoTab tab,
    _TabCursor cursor,
    int seq,
    String needle,
    List<TodoItem> base, {
    int targetPages = 1,
  }) async {
    final List<TodoItem> merged = <TodoItem>[...base];
    int total = 0;
    int pulled = 0;
    while (true) {
      final ApiResult result = await _api.listTodo(
        pageNum: cursor.pageNum,
        messageStatus: tab.value,
        messageTitle: cursor.localFilter
            ? null
            : (needle.isEmpty ? null : needle),
      );
      if (seq != cursor.seq) {
        return (rows: merged, total: total, noMore: false);
      }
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
      merged.addAll(matched);
      total = cursor.localFilter ? merged.length : result.total;
      final bool exhausted =
          source.length < TodoListConfig.pageSize ||
          (!cursor.localFilter && merged.length >= total);
      if (exhausted) {
        return (rows: merged, total: total, noMore: true);
      }
      pulled++;
      if (!cursor.localFilter && pulled >= targetPages) {
        return (rows: merged, total: total, noMore: false);
      }
      // Local keyword mode keeps scanning empty pages until one matches.
      if (cursor.localFilter && matched.isNotEmpty) {
        return (rows: merged, total: total, noMore: false);
      }
    }
  }
}
