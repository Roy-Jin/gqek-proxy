import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../../../core/ui/widgets/keyed_animated_list.dart';
import '../../auth/domain/user_scope.dart';
import '../../auth/state/session_controller.dart';
import '../../settings/state/settings_controller.dart';
import '../domain/activity_models.dart';
import '../domain/create_activity_models.dart';
import '../state/activity_list_controller.dart';
import 'activity_detail_page.dart';
import 'create_activity_page.dart';
import 'widgets/activity_status_chip.dart';

class ActivityListPage extends ConsumerStatefulWidget {
  const ActivityListPage({super.key});

  @override
  ConsumerState<ActivityListPage> createState() => _ActivityListPageState();
}

class _ActivityListPageState extends ConsumerState<ActivityListPage> {
  late final PageController _pages;
  final Map<ActivityTab, ScrollController> _scroll =
      <ActivityTab, ScrollController>{};
  final TextEditingController _searchController = TextEditingController();
  bool _searching = false;
  String _keyword = '';
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    final ActivityTab current = ref.read(activityListProvider).tab;
    _pages = PageController(initialPage: current.index);
    for (final ActivityTab tab in ActivityTab.values) {
      final ScrollController controller = ScrollController();
      controller.addListener(() => _onScroll(tab));
      _scroll[tab] = controller;
    }
    ScrollRegistry.attach('activity', _scroll[current]!);
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final ScrollController controller in _scroll.values) {
      controller.dispose();
      ScrollRegistry.detach('activity', controller);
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
      await ref.read(activityListProvider.notifier).refresh();
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  /// Pull-to-refresh shares the same top progress line as the toolbar button.
  Future<void> _pullRefresh() => _refreshManually();

  void _onScroll(ActivityTab tab) {
    final ScrollController controller = _scroll[tab]!;
    if (!controller.hasClients) return;
    if (ref.read(activityListProvider).tab != tab) return;
    if (controller.position.extentAfter < 320) {
      ref.read(activityListProvider.notifier).loadMore();
    }
  }

  void _scrollToTop() {
    final ScrollController controller =
        _scroll[ref.read(activityListProvider).tab]!;
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _setSearching(bool value) {
    setState(() {
      _searching = value;
      if (!value) {
        _keyword = '';
        _searchController.clear();
      }
    });
    if (!value) {
      unawaited(ref.read(activityListProvider.notifier).applyKeyword(''));
    }
  }

  void _submitSearch() {
    final String value = _searchController.text.trim();
    if (_keyword == value) return;
    setState(() => _keyword = value);
    unawaited(ref.read(activityListProvider.notifier).applyKeyword(value));
  }

  void _selectTab(int index) {
    final ActivityTab tab = ActivityTab.values[index];
    ref.read(activityListProvider.notifier).ensureLoaded(tab);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openCreateActivity(ActivityCreateKind kind) async {
    final bool? created = await BaseNavigator.push<bool>(
      context,
      CreateActivityFormPage(kind: kind),
    );
    if (created != true || !mounted) return;
    final ActivityTab tab = kind.isCultural
        ? ActivityTab.sports
        : ActivityTab.volunteer;
    final ActivityListController notifier = ref.read(
      activityListProvider.notifier,
    );
    await notifier.refreshTab(tab, force: true, silent: true);
    if (!mounted) return;
    _selectTab(tab.index);
  }

  @override
  Widget build(BuildContext context) {
    final ActivityTab tab = ref.watch(
      activityListProvider.select((ActivityListState value) => value.tab),
    );
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final ManualRefreshMode manualMode = ref.watch(
      settingsProvider.select((SettingsState value) => value.manualRefreshMode),
    );
    final bool pullRefresh = manualMode == ManualRefreshMode.pull;
    // Team members create volunteer activities; organisation administrators
    // and leaders create cultural and sports activities.
    final UserScope? scope = ref.watch(
      sessionProvider.select((SessionState value) => value.scope),
    );
    final bool canCreateVolunteer = scope?.hasTeam ?? true;
    final bool canCreateCultural = scope?.hasOrg ?? true;
    final ActivityListController notifier = ref.read(
      activityListProvider.notifier,
    );
    ref.listen<ActivityTab>(
      activityListProvider.select((ActivityListState value) => value.tab),
      (ActivityTab? previous, ActivityTab next) {
        ScrollRegistry.attach('activity', _scroll[next]!);
      },
    );
    ref.listen<String>(
      activityListProvider.select(
        (ActivityListState value) => value.data.refreshError,
      ),
      (String? previous, String next) {
        if (next.isEmpty) return;
        ToastService.error(next);
        ref.read(activityListProvider.notifier).clearRefreshError();
      },
    );

    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => ref
          .read(activityListProvider.notifier)
          .refresh(force: force, silent: true),
      child: AppPageScaffold(
        title: '活动',
        onTitleTap: _scrollToTop,
        search: AppBarSearch(
          controller: _searchController,
          hintText: '搜索活动名、主办方或分类',
          onSubmitted: _submitSearch,
        ),
        searching: _searching,
        onSearchingChanged: _setSearching,
        actions: <Widget>[
          if (canCreateVolunteer || canCreateCultural)
            PopupAnchor(
              targetBuilder: (open) => AppBarIconButton(
                icon: const GlyphIcon(AppGlyphs.add),
                tooltip: '创建活动',
                onPressed: open,
              ),
              popupBuilder: (BuildContext popupContext) {
                final bool showSubtitles = AppSubtitleScope.visibleOf(
                  popupContext,
                );
                return PopupMenu(
                  items: <PopupMenuItem>[
                    if (canCreateVolunteer)
                      PopupMenuItem(
                        glyph: AppGlyphs.volunteer,
                        label: '志愿活动',
                        subtitle: showSubtitles ? '创建志愿服务活动' : null,
                        onPressed: () =>
                            _openCreateActivity(ActivityCreateKind.volunteer),
                      ),
                    if (canCreateCultural)
                      PopupMenuItem(
                        glyph: AppGlyphs.palette,
                        label: '文体活动',
                        subtitle: showSubtitles ? '创建文体活动' : null,
                        onPressed: () =>
                            _openCreateActivity(ActivityCreateKind.cultural),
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
                labels: ActivityTab.values
                    .map((ActivityTab tab) => tab.label)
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
                    notifier.switchTab(ActivityTab.values[index]),
                children: <Widget>[
                  for (final ActivityTab tab in ActivityTab.values)
                    _ActivityTabList(
                      tab: tab,
                      controller: _scroll[tab]!,
                      keyword: _keyword,
                      pullRefresh: pullRefresh,
                      onPullRefresh: _pullRefresh,
                      onRefresh: _refreshManually,
                      onRetryLoadMore: notifier.retryLoadMore,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTabList extends ConsumerWidget {
  const _ActivityTabList({
    required this.tab,
    required this.controller,
    required this.keyword,
    required this.pullRefresh,
    required this.onPullRefresh,
    required this.onRefresh,
    required this.onRetryLoadMore,
  });

  final ActivityTab tab;
  final ScrollController controller;
  final String keyword;
  final bool pullRefresh;
  final Future<void> Function() onPullRefresh;
  final VoidCallback onRefresh;
  final VoidCallback onRetryLoadMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ActivityTabData data = ref.watch(
      activityListProvider.select(
        (ActivityListState value) => value.tabs[tab] ?? const ActivityTabData(),
      ),
    );
    return _ActivityRows(
      data: data,
      tab: tab,
      controller: controller,
      keyword: keyword,
      pullRefresh: pullRefresh,
      onPullRefresh: onPullRefresh,
      onRefresh: onRefresh,
      onRetryLoadMore: onRetryLoadMore,
      onLoadMore: () => ref.read(activityListProvider.notifier).loadMore(),
    );
  }
}

/// Holds the animated entries for one tab. The entries list only changes when
/// the source rows change, so flag-only rebuilds never restart the diff.
class _ActivityRows extends StatefulWidget {
  const _ActivityRows({
    required this.data,
    required this.tab,
    required this.controller,
    required this.keyword,
    required this.pullRefresh,
    required this.onPullRefresh,
    required this.onRefresh,
    required this.onRetryLoadMore,
    required this.onLoadMore,
  });

  final ActivityTabData data;
  final ActivityTab tab;
  final ScrollController controller;
  final String keyword;
  final bool pullRefresh;
  final Future<void> Function() onPullRefresh;
  final VoidCallback onRefresh;
  final VoidCallback onRetryLoadMore;
  final VoidCallback onLoadMore;

  @override
  State<_ActivityRows> createState() => _ActivityRowsState();
}

class _ActivityRowsState extends State<_ActivityRows> {
  List<ActivityItem> _rows = const <ActivityItem>[];
  List<_ActivityEntry> _entries = const <_ActivityEntry>[];
  List<ActivityItem>? _source;
  String _needle = '';

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_ActivityRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// The volunteer endpoint has no keyword filter, so its search narrows the
  /// loaded rows instead of restarting pagination. The cultural list is
  /// filtered by the server and is shown as returned.
  void _sync() {
    final List<ActivityItem> source = widget.data.rows;
    final String needle = widget.tab == ActivityTab.volunteer
        ? widget.keyword.trim().toLowerCase()
        : '';
    if (identical(source, _source) && needle == _needle) return;
    _source = source;
    _needle = needle;
    _rows = needle.isEmpty
        ? source
        : source
              .where(
                (ActivityItem item) =>
                    item.activityName.toLowerCase().contains(needle) ||
                    item.maintainerName.toLowerCase().contains(needle) ||
                    item.activityClassifyName.toLowerCase().contains(needle),
              )
              .toList(growable: false);
    // A keyed list diffs the replaced batch: rows that stay glide to their new
    // slot while inserted and removed rows grow in and collapse out.
    _entries = <_ActivityEntry>[
      for (final ActivityItem item in _rows) _ActivityEntry.item(item),
      const _ActivityEntry.footer(),
    ];
  }

  List<Widget> _buildEmptySlivers(BuildContext context) {
    final ActivityTabData data = widget.data;
    if (data.loading) {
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
                onPressed: widget.onRefresh,
              ),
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
            title: widget.keyword.trim().isEmpty ? '暂无活动' : '没有匹配的活动',
            description: widget.keyword.trim().isEmpty ? null : '换个关键词试试',
            icon: const Icon(LucideIcons.calendarX, size: 30),
          ),
        ),
      ),
      // Filtering a page can still leave gaps, so keep paging reachable while
      // the server reports more rows.
      if (!data.noMore)
        SliverToBoxAdapter(
          child: _Footer(
            data: data,
            showLoadMore: true,
            onRetry: widget.onRetryLoadMore,
            onLoadMore: widget.onLoadMore,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) {
      return PullToRefresh(
        enabled: widget.pullRefresh,
        onRefresh: widget.onPullRefresh,
        controller: widget.controller,
        padding: EdgeInsets.zero,
        sliver: SliverMainAxisGroup(
          slivers: <Widget>[
            ..._buildEmptySlivers(context),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      );
    }

    return PullToRefresh(
      enabled: widget.pullRefresh,
      onRefresh: widget.onPullRefresh,
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      semanticChildCount: _entries.length,
      sliver: KeyedAnimatedList<_ActivityEntry>(
        items: _entries,
        keyOf: (_ActivityEntry entry) => entry.key,
        estimatedItemExtent: 124,
        itemBuilder: (BuildContext context, _ActivityEntry entry) {
          if (entry.footer) {
            return _Footer(
              data: widget.data,
              // A short filtered list may not be scrollable, so searching keeps
              // an explicit load-more entry to page through further results.
              showLoadMore: widget.keyword.trim().isNotEmpty,
              onRetry: widget.onRetryLoadMore,
              onLoadMore: widget.onLoadMore,
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.gap),
            child: _ActivityCard(item: entry.item!, tab: widget.tab),
          );
        },
      ),
    );
  }
}

/// One slot of the animated list: an activity row or the paging footer.
class _ActivityEntry {
  const _ActivityEntry.item(this.item) : footer = false;
  const _ActivityEntry.footer() : item = null, footer = true;

  final ActivityItem? item;
  final bool footer;

  String get key => footer ? '__footer__' : 'activity:${item!.activityId}';
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item, required this.tab});

  final ActivityItem item;
  final ActivityTab tab;

  static const double _cover = 92;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String? duration = _durationLabel();
    final String meta = <String>[
      if (item.activityStartTime.isNotEmpty) _dateOnly(item.activityStartTime),
      ?duration,
      if (item.memberNum > 0) '${item.memberNum} 人',
    ].join('  ·  ');

    // The card grows into its page, so the push and the pop animate as one
    // gesture instead of meeting a Hero that only fires on the way back.
    return OpenContainer<void>(
      transition: OpenContainerTransition.zoom,
      clipBehavior: Clip.antiAlias,
      closedShape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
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
                child: _ActivityCover(
                  url: item.activityAvatarUrl,
                  cultural: tab == ActivityTab.sports,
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
                            item.activityName,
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
                        ActivityStatusChip(status: item.status),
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
                            item.maintainerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (item.activityClassifyName.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          AppPill(
                            label: item.activityClassifyName,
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
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      openBuilder:
          (BuildContext context, CloseContainerActionCallback<void> _) =>
              ActivityDetailPage(
                tab: tab,
                activityId: item.activityId,
                listCover: item.activityAvatarUrl,
                listDuration: item.duration,
              ),
    );
  }

  /// Keeps the row compact: "2026-03-01 09:00" -> "2026-03-01".
  String _dateOnly(String value) {
    final int space = value.indexOf(' ');
    return space > 0 ? value.substring(0, space) : value;
  }

  /// Sports rows store credits in attendTime, so the unit must follow the tab.
  String? _durationLabel() {
    final String raw = item.duration.trim();
    if (raw.isEmpty) return null;
    final double? value = double.tryParse(raw);
    if (value != null && value == 0) return null;
    return '$raw ${tab == ActivityTab.sports ? '学分' : '小时'}';
  }
}

class _ActivityCover extends StatelessWidget {
  const _ActivityCover({required this.url, required this.cultural});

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
  const _Footer({
    required this.data,
    required this.onRetry,
    required this.onLoadMore,
    this.showLoadMore = false,
  });

  final ActivityTabData data;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;

  /// Whether an explicit load-more entry is offered when nothing else is
  /// pending. Used while filtering, where the list may not be scrollable.
  final bool showLoadMore;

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
              style: TextStyle(fontSize: 13, color: colors.error),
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
            '没有更多了',
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    if (showLoadMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: AppButton(
            label: '加载更多',
            tone: AppButtonTone.neutral,
            onPressed: onLoadMore,
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}
