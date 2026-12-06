import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_dialogs.dart';
import '../../activity/domain/activity_models.dart';
import '../../activity/state/activity_list_controller.dart';
import '../../activity/ui/activity_detail_page.dart';
import '../../settings/state/settings_controller.dart';
import '../domain/todo_models.dart';
import '../state/todo_controller.dart';

/// Todo list body; the shell owns the Scaffold and bottom navigation.
class TodoPage extends ConsumerStatefulWidget {
  const TodoPage({super.key});

  @override
  ConsumerState<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends ConsumerState<TodoPage> {
  late final PageController _pages;
  final Map<TodoTab, ScrollController> _scroll =
      <TodoTab, ScrollController>{};
  final TextEditingController _searchController = TextEditingController();
  bool _searching = false;
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    final TodoTab current = ref.read(todoControllerProvider).tab;
    _pages = PageController(initialPage: current.index);
    for (final TodoTab tab in TodoTab.values) {
      final ScrollController controller = ScrollController();
      controller.addListener(() => _onScroll(tab));
      _scroll[tab] = controller;
    }
    ScrollRegistry.attach('todo', _scroll[current]!);
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final ScrollController controller in _scroll.values) {
      controller.dispose();
      ScrollRegistry.detach('todo', controller);
    }
    _searchController.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  /// The progress line lives outside the page state, so showing it does not
  /// rebuild the list. Automatic refreshes stay silent.
  Future<void> _refreshManually() async {
    if (_refreshing.value) return;
    _refreshing.value = true;
    try {
      await ref.read(todoControllerProvider.notifier).refresh();
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  /// Pull-to-refresh shares the same top progress line as the toolbar button.
  Future<void> _pullRefresh() => _refreshManually();

  void _onScroll(TodoTab tab) {
    final ScrollController controller = _scroll[tab]!;
    if (!controller.hasClients) return;
    if (ref.read(todoControllerProvider).tab != tab) return;
    if (controller.position.extentAfter < 320) {
      ref.read(todoControllerProvider.notifier).loadMore();
    }
  }

  void _scrollToTop() {
    final ScrollController controller =
        _scroll[ref.read(todoControllerProvider).tab]!;
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _setSearching(bool value) {
    setState(() => _searching = value);
    if (!value) {
      _searchController.clear();
      ref.read(todoControllerProvider.notifier).setKeyword('');
    }
  }

  void _selectTab(int index) {
    final TodoTab tab = TodoTab.values[index];
    ref.read(todoControllerProvider.notifier).ensureLoaded(tab);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _confirmAudit(int auditStatus) async {
    final TodoController notifier = ref.read(todoControllerProvider.notifier);
    final int count = ref.read(todoControllerProvider).selectedIds.length;
    notifier.closeFab();
    if (count == 0) return;

    final bool approve = auditStatus == TodoAuditStatus.approve;
    final bool confirmed = await showConfirmDialog(
      context,
      title: approve ? '通过确认' : '驳回确认',
      message: '确定${approve ? '通过' : '驳回'}所选 $count 项吗？',
      confirmText: approve ? '确认通过' : '确认驳回',
      cancelText: '取消',
      danger: !approve,
    );
    if (!confirmed || !mounted) return;

    final TodoAuditFeedback? feedback = await notifier.runAudit(auditStatus);
    if (!mounted || feedback == null) return;
    await showResultDialog(
      context,
      title: feedback.title,
      message: feedback.description,
      okText: '完成',
      tone: feedback.success ? DialogTone.success : DialogTone.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      todoControllerProvider.select((TodoState value) => value.keyword),
      (String? previous, String next) {
        if (_searchController.text == next) return;
        _searchController.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      },
    );
    ref.listen<TodoTab>(
      todoControllerProvider.select((TodoState value) => value.tab),
      (TodoTab? previous, TodoTab next) {
        ScrollRegistry.attach('todo', _scroll[next]!);
      },
    );
    ref.listen<String>(
      todoControllerProvider.select(
        (TodoState value) => value.data.refreshError,
      ),
      (String? previous, String next) {
        if (next.isEmpty) return;
        ToastService.error(next);
        ref.read(todoControllerProvider.notifier).clearRefreshError();
      },
    );

    final TodoTab tab = ref.watch(
      todoControllerProvider.select((TodoState value) => value.tab),
    );
    final String keyword = ref.watch(
      todoControllerProvider.select((TodoState value) => value.keyword),
    );
    final List<String> selectedIds = ref.watch(
      todoControllerProvider.select((TodoState value) => value.selectedIds),
    );
    final bool approving = ref.watch(
      todoControllerProvider.select((TodoState value) => value.approving),
    );
    final bool listLoading = ref.watch(
      todoControllerProvider.select((TodoState value) => value.data.loading),
    );
    final bool hasRows = ref.watch(
      todoControllerProvider.select(
        (TodoState value) => value.data.rows.isNotEmpty,
      ),
    );
    final bool allSelected = ref.watch(
      todoControllerProvider.select((TodoState value) => value.allSelected),
    );
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final ManualRefreshMode manualMode = ref.watch(
      settingsProvider.select(
        (SettingsState value) => value.manualRefreshMode,
      ),
    );
    final bool pullRefresh = manualMode == ManualRefreshMode.pull;
    final TodoController notifier = ref.read(todoControllerProvider.notifier);
    // The audit bar doubles as the select-all entry, so it only appears
    // once the todo tab actually has rows.
    final bool showBar = tab == TodoTab.todo && hasRows && !listLoading;
    final bool canAudit = selectedIds.isNotEmpty && !approving;

    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => ref
          .read(todoControllerProvider.notifier)
          .refresh(force: force, silent: true),
      child: AppPageScaffold(
        title: '待办',
        onTitleTap: _scrollToTop,
        search: AppBarSearch(
          controller: _searchController,
          hintText: '搜索申请人、标题或内容',
          onChanged: notifier.setKeyword,
        ),
        searching: _searching,
        onSearchingChanged: _setSearching,
        actions: <Widget>[
          if (!pullRefresh)
            AppBarIconButton(
              icon: Icons.refresh_rounded,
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
                        builder: (
                          BuildContext context,
                          bool refreshing,
                          Widget? _,
                        ) {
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
                    labels: TodoTab.values
                        .map((TodoTab tab) => tab.label)
                        .toList(growable: false),
                    selected: tab.index,
                    onSelected: _selectTab,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (int index) =>
                        notifier.switchTab(TodoTab.values[index]),
                    children: <Widget>[
                      for (final TodoTab tab in TodoTab.values)
                        _TodoTabList(
                          tab: tab,
                          controller: _scroll[tab]!,
                          keyword: keyword,
                          barRoom: showBar && tab == TodoTab.todo,
                          selectedIds: selectedIds,
                          pullRefresh: pullRefresh,
                          onPullRefresh: _pullRefresh,
                          onRefresh: _refreshManually,
                          onRetryLoadMore: notifier.retryLoadMore,
                          onToggle: notifier.toggleSelect,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (showBar)
              Positioned(
                left: 0,
                right: 0,
                bottom: BottomInsetScope.of(context),
                child: _AuditBar(
                  selectedCount: selectedIds.length,
                  allSelected: allSelected,
                  canAudit: canAudit,
                  onToggleAll: notifier.toggleSelectAll,
                  onApprove: () => _confirmAudit(TodoAuditStatus.approve),
                  onReject: () => _confirmAudit(TodoAuditStatus.reject),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TodoTabList extends ConsumerWidget {
  const _TodoTabList({
    required this.tab,
    required this.controller,
    required this.keyword,
    required this.barRoom,
    required this.selectedIds,
    required this.pullRefresh,
    required this.onPullRefresh,
    required this.onRefresh,
    required this.onRetryLoadMore,
    required this.onToggle,
  });

  final TodoTab tab;
  final ScrollController controller;
  final String keyword;
  final bool barRoom;
  final List<String> selectedIds;
  final bool pullRefresh;
  final Future<void> Function() onPullRefresh;
  final VoidCallback onRefresh;
  final VoidCallback onRetryLoadMore;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TodoTabData data =
        ref.watch(
          todoControllerProvider.select(
            (TodoState value) => value.tabs[tab] ?? const TodoTabData(),
          ),
        );
    final bool selectable = tab == TodoTab.todo;
    final ActivityListState activityLists = ref.watch(activityListProvider);

    if (data.rows.isEmpty) {
      final Widget empty = CustomScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          ..._buildEmptySlivers(context, data),
          SliverToBoxAdapter(child: SizedBox(height: barRoom ? 132 : 120)),
        ],
      );
      return PullToRefresh(
        enabled: pullRefresh,
        onRefresh: onPullRefresh,
        child: empty,
      );
    }

    return _TodoRows(
      rows: data.rows,
      data: data,
      tab: tab,
      controller: controller,
      barRoom: barRoom,
      selectable: selectable,
      selectedIds: selectedIds,
      activityLists: activityLists,
      pullRefresh: pullRefresh,
      onPullRefresh: onPullRefresh,
      onRetryLoadMore: onRetryLoadMore,
      onToggle: onToggle,
    );
  }

  List<Widget> _buildEmptySlivers(BuildContext context, TodoTabData data) {
    if (data.loading) {
      return const <Widget>[
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(child: _TodoSkeleton()),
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
              icon: const Icon(Icons.cloud_off_rounded, size: 30),
              action: TonalButton(label: '重新加载', onPressed: onRefresh),
            ),
          ),
        ),
      ];
    }
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppStateView(
            title: keyword.trim().isNotEmpty
                ? '没有匹配的${tab.label}'
                : '暂无${tab.label}消息',
            description: keyword.trim().isNotEmpty
                ? '换个关键词再搜搜看'
                : '有人发起需要你审核的申请时，会出现在这里',
            icon: const Icon(Icons.inbox_rounded, size: 30),
          ),
        ),
      ),
    ];
  }
}

/// Holds the animated entries for one tab. The entries list only changes when
/// the source rows change, so selection or activity-cache rebuilds never
/// restart the diff.
class _TodoRows extends StatefulWidget {
  const _TodoRows({
    required this.rows,
    required this.data,
    required this.tab,
    required this.controller,
    required this.barRoom,
    required this.selectable,
    required this.selectedIds,
    required this.activityLists,
    required this.pullRefresh,
    required this.onPullRefresh,
    required this.onRetryLoadMore,
    required this.onToggle,
  });

  final List<TodoItem> rows;
  final TodoTabData data;
  final TodoTab tab;
  final ScrollController controller;
  final bool barRoom;
  final bool selectable;
  final List<String> selectedIds;
  final ActivityListState activityLists;
  final bool pullRefresh;
  final Future<void> Function() onPullRefresh;
  final VoidCallback onRetryLoadMore;
  final ValueChanged<String> onToggle;

  @override
  State<_TodoRows> createState() => _TodoRowsState();
}

class _TodoRowsState extends State<_TodoRows> {
  late List<_TodoEntry> _entries = _buildEntries();

  List<_TodoEntry> _buildEntries() {
    // The keyed list diffs a replaced batch: kept rows glide to their new slot
    // while new rows grow in and removed ones collapse out.
    return <_TodoEntry>[
      for (final TodoItem item in widget.rows) _TodoEntry.item(item),
      const _TodoEntry.footer(),
    ];
  }

  @override
  void didUpdateWidget(_TodoRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.rows, widget.rows)) {
      _entries = _buildEntries();
    }
  }

  /// Prefer the id in the message link; fall back to the cached activity name.
  ({String id, ActivityTab? tab, String duration, String cover})?
  _activityTarget(TodoItem item, ActivityListState lists) {
    final String linkedId = item.linkedActivityId;
    if (linkedId.isNotEmpty) {
      return (id: linkedId, tab: null, duration: '', cover: '');
    }

    final String name = item.messageContent.trim();
    if (name.isEmpty) return null;
    for (final ActivityTab activityTab in ActivityTab.values) {
      final List<ActivityItem> rows =
          lists.tabs[activityTab]?.rows ?? const <ActivityItem>[];
      for (final ActivityItem row in rows) {
        if (row.activityName.trim() == name) {
          return (
            id: row.activityId,
            tab: activityTab,
            duration: row.duration,
            cover: row.activityAvatarUrl,
          );
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final Widget list = KeyedAnimatedList<_TodoEntry>(
      items: _entries,
      keyOf: (_TodoEntry entry) => entry.key,
      controller: widget.controller,
      estimatedItemExtent: 118,
      padding: EdgeInsets.fromLTRB(16, 12, 16, widget.barRoom ? 132 : 120),
      itemBuilder: (BuildContext context, _TodoEntry entry) {
        if (entry.footer) {
          return _Footer(data: widget.data, onRetry: widget.onRetryLoadMore);
        }
        final TodoItem item = entry.item!;
        final ({String id, ActivityTab? tab, String duration, String cover})?
        target = item.isActivitySignup
            ? _activityTarget(item, widget.activityLists)
            : null;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.gap),
          child: _TodoCard(
            item: item,
            selectable: widget.selectable,
            selected: widget.selectedIds.contains(item.businessId),
            activityId: target?.id,
            activityTab: target?.tab,
            activityDuration: target?.duration,
            activityCover: target?.cover,
            onToggle: widget.selectable
                ? () => widget.onToggle(item.businessId)
                : null,
          ),
        );
      },
    );
    return PullToRefresh(
      enabled: widget.pullRefresh,
      onRefresh: widget.onPullRefresh,
      child: list,
    );
  }
}

/// One slot of the animated list: a todo row or the paging footer.
class _TodoEntry {
  const _TodoEntry.item(this.item) : footer = false;
  const _TodoEntry.footer() : item = null, footer = true;

  final TodoItem? item;
  final bool footer;

  String get key {
    if (footer) return '__footer__';
    final TodoItem row = item!;
    return row.id.isNotEmpty
        ? 'todo:${row.id}'
        : 'todo:${row.businessId}:${row.createTime}';
  }
}

class _TodoSkeleton extends StatelessWidget {
  const _TodoSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: <Widget>[
        _SkeletonRow(),
        SizedBox(height: AppSpacing.gap),
        _SkeletonRow(),
        SizedBox(height: AppSpacing.gap),
        _SkeletonRow(),
      ],
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SkeletonPill(width: 42, height: 42),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonPill(width: 90, height: 12),
                SizedBox(height: 8),
                SkeletonPill(width: 180, height: 14),
                SizedBox(height: 8),
                SkeletonPill(width: double.infinity, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({
    required this.item,
    required this.selectable,
    required this.selected,
    this.activityId,
    this.activityTab,
    this.activityDuration,
    this.activityCover,
    this.onToggle,
  });

  final TodoItem item;
  final bool selectable;
  final bool selected;
  final String? activityId;
  final ActivityTab? activityTab;
  final String? activityDuration;
  final String? activityCover;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final String? id = activityId;
    if (id == null || id.isEmpty) {
      return _buildCard(context, onToggle);
    }
    // Same zoom transition as the activity list so both entries feel alike.
    return OpenContainer<void>(
      transition: OpenContainerTransition.zoom,
      clipBehavior: Clip.antiAlias,
      closedShape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      openBuilder: (BuildContext context, VoidCallback _) => ActivityDetailPage(
        activityId: id,
        tab: activityTab,
        listCover: activityCover ?? '',
        listDuration: activityDuration ?? '',
      ),
      closedBuilder: (BuildContext context, VoidCallback open) {
        if (!selectable) {
          // Finished rows open the detail on a normal tap.
          return _buildCard(context, open);
        }
        // Pending rows keep tap-to-select; long press lifts an action sheet.
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => _showActivityActions(context, open),
          child: _buildCard(context, onToggle),
        );
      },
    );
  }

  Future<void> _showActivityActions(
    BuildContext context,
    VoidCallback open,
  ) async {
    final String title = item.messageContent.isNotEmpty
        ? item.messageContent
        : item.messageTitle;
    final bool? view = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) => AppSheetBody(
        title: title,
        description:
            '${item.messageTitle} · ${item.fromUserName} · ${item.createTime}',
        actions: <Widget>[
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop(true),
              icon: const Icon(Icons.visibility_outlined, size: 19),
              label: const Text('查看活动详情'),
            ),
          ),
        ],
        children: const <Widget>[],
      ),
    );
    if (view == true) open();
  }

  Widget _buildCard(BuildContext context, VoidCallback? onTap) {
    final ColorScheme colors = ColorScheme.of(context);
    final Color titleColor = selected
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final Color subtitleColor = selected
        ? colors.onPrimaryContainer.withValues(alpha: 0.72)
        : colors.onSurfaceVariant;

    return AppCard(
      padding: EdgeInsets.fromLTRB(14, 14, selectable ? 4 : 16, 14),
      color: selected ? colors.primaryContainer : null,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppIconBadge(
            icon: Icon(
              selectable
                  ? Icons.mark_chat_unread_rounded
                  : Icons.task_alt_rounded,
              size: 19,
            ),
            size: 42,
            background: selected
                ? colors.surface.withValues(alpha: 0.65)
                : null,
            color: selected ? colors.onPrimaryContainer : null,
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
                        item.fromUserName,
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
                      item.createTime,
                      style: TextStyle(fontSize: 11, color: subtitleColor),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.messageTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                if (item.messageContent.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    item.messageContent,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: subtitleColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (selectable) ...<Widget>[
            const SizedBox(width: 2),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Checkbox(
                value: selected,
                onChanged: onToggle == null
                    ? null
                    : (bool? _) => onToggle?.call(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Floating glass action bar for batch actions.
class _AuditBar extends StatelessWidget {
  const _AuditBar({
    required this.selectedCount,
    required this.allSelected,
    required this.canAudit,
    required this.onToggleAll,
    required this.onApprove,
    required this.onReject,
  });

  final int selectedCount;
  final bool allSelected;
  final bool canAudit;
  final VoidCallback onToggleAll;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool glass = LiquidGlassScope.of(context);
    final BorderRadius shape = BorderRadius.circular(AppRadii.sheet);
    final Widget content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
      child: Row(
        children: <Widget>[
          PressSurface(
            fill: const Color(0x00000000),
            shape: AppShape.all(AppRadii.pill),
            padding: const EdgeInsets.only(left: 2, right: 8),
            onPressed: onToggleAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Checkbox(
                  value: allSelected,
                  onChanged: (bool? _) => onToggleAll(),
                ),
                Text(
                  '全选',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (selectedCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: AppPill(
                label: '$selectedCount 项',
                background: colors.primaryContainer,
                foreground: colors.onPrimaryContainer,
              ),
            ),
          TonalButtonTheme(
            glass: glass,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ElasticPress(
                  child: OutlinedButton(
                    onPressed: canAudit ? onReject : null,
                    style: ButtonStyle.from(foregroundColor: colors.error),
                    child: const Text('驳回'),
                  ),
                ),
                const SizedBox(width: 8),
                ElasticPress(
                  child: FilledButton(
                    onPressed: canAudit ? onApprove : null,
                    child: const Text('通过'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: glass
          ? LiquidGlass(
              style: LiquidGlassStyle.pill(colors),
              borderRadius: shape,
              shadows: menuShadows(colors, 0.8),
              child: content,
            )
          : Surface(
              color: colors.surfaceContainer,
              shape: RoundedSuperellipseBorder(borderRadius: shape),
              child: content,
            ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.data, required this.onRetry});

  final TodoTabData data;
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
    if (data.error.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Column(
          children: <Widget>[
            Text(
              data.error,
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
