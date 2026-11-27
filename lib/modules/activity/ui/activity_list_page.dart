import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/design/design.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../domain/activity_models.dart';
import '../state/activity_list_controller.dart';
import 'activity_detail_page.dart';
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
    super.dispose();
  }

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
  }

  void _setKeyword(String value) {
    if (_keyword == value) return;
    setState(() => _keyword = value);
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

  @override
  Widget build(BuildContext context) {
    final ActivityListState state = ref.watch(activityListProvider);
    final ActivityListController notifier = ref.read(
      activityListProvider.notifier,
    );
    ref.listen<ActivityTab>(
      activityListProvider.select((ActivityListState value) => value.tab),
      (ActivityTab? previous, ActivityTab next) {
        ScrollRegistry.attach('activity', _scroll[next]!);
      },
    );

    return AppPageScaffold(
      title: '活动',
      onTitleTap: _scrollToTop,
      search: AppBarSearch(
        controller: _searchController,
        hintText: '搜索活动名、主办方或分类',
        onChanged: _setKeyword,
      ),
      searching: _searching,
      onSearchingChanged: _setSearching,
      actions: <Widget>[
        AppBarIconButton(
          icon: Icons.refresh_rounded,
          tooltip: '刷新',
          onPressed: notifier.refresh,
        ),
      ],
      body: Column(
        children: <Widget>[
          SizedBox(height: context.appBarInset + 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: AppTabStrip(
              controller: _pages,
              labels: ActivityTab.values
                  .map((ActivityTab tab) => tab.label)
                  .toList(growable: false),
              selected: state.tab.index,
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
                    onRefresh: notifier.refresh,
                    onRetryLoadMore: notifier.retryLoadMore,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityTabList extends ConsumerWidget {
  const _ActivityTabList({
    required this.tab,
    required this.controller,
    required this.keyword,
    required this.onRefresh,
    required this.onRetryLoadMore,
  });

  final ActivityTab tab;
  final ScrollController controller;
  final String keyword;
  final VoidCallback onRefresh;
  final VoidCallback onRetryLoadMore;

  /// The activity endpoint has no keyword filter, so search narrows the rows
  /// already loaded in this tab instead of restarting its pagination.
  List<ActivityItem> _visibleRows(ActivityTabData data) {
    final String needle = keyword.trim().toLowerCase();
    if (needle.isEmpty) return data.rows;
    return data.rows
        .where(
          (ActivityItem item) =>
              item.activityName.toLowerCase().contains(needle) ||
              item.maintainerName.toLowerCase().contains(needle) ||
              item.activityClassifyName.toLowerCase().contains(needle),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ActivityTabData data =
        ref.watch(
          activityListProvider.select(
            (ActivityListState value) =>
                value.tabs[tab] ?? const ActivityTabData(),
          ),
        );
    final List<ActivityItem> rows = _visibleRows(data);

    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        ..._buildSlivers(context, rows, data),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  List<Widget> _buildSlivers(
    BuildContext context,
    List<ActivityItem> rows,
    ActivityTabData data,
  ) {
    if (rows.isEmpty) {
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
              title: keyword.trim().isEmpty ? '暂无活动' : '没有匹配的活动',
              icon: const Icon(Icons.event_busy_rounded, size: 30),
            ),
          ),
        ),
      ];
    }

    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        sliver: SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (BuildContext context, int index) {
            final ActivityItem item = rows[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.gap),
              child: _ActivityCard(item: item, tab: tab),
            );
          },
        ),
      ),
      SliverToBoxAdapter(
        child: _Footer(data: data, onRetry: onRetryLoadMore),
      ),
    ];
  }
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
      if (duration != null) duration,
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
      closedBuilder: (BuildContext context, VoidCallback open) => AppCard(
        padding: const EdgeInsets.all(10),
        clip: true,
        onTap: open,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.md),
              child: SizedBox(
                width: _cover,
                height: _cover,
                child: _ActivityCover(url: item.activityAvatarUrl),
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
                          Icons.account_balance_outlined,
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
  const _ActivityCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (url.isEmpty) {
      return Container(
        color: colors.primaryContainer,
        alignment: Alignment.center,
        child: Icon(
          Icons.auto_awesome_rounded,
          size: 26,
          color: colors.onPrimaryContainer.withValues(alpha: 0.7),
        ),
      );
    }
    return AppNetworkImage(
      url: url,
      fit: BoxFit.cover,
      memCacheWidth: 540,
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.data, required this.onRetry});

  final ActivityTabData data;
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
              style: TextStyle(fontSize: 13, color: colors.error),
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
            '没有更多了',
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}
