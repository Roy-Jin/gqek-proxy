import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/state/refresh_policy.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/error_message.dart';
import '../../settings/state/settings_controller.dart';
import '../data/update_api.dart';
import '../domain/update_models.dart';
import 'widgets/release_notes_view.dart';

/// In-app changelog built from the repository's published releases.
class ChangelogPage extends ConsumerStatefulWidget {
  const ChangelogPage({super.key});

  @override
  ConsumerState<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends ConsumerState<ChangelogPage> {
  List<ReleaseInfo>? _releases;
  bool _loading = true;
  bool _fetching = false;
  bool _refreshing = false;
  DateTime? _lastLoadedAt;
  String _error = '';

  @override
  void initState() {
    super.initState();
    unawaited(_fetchReleases());
  }

  /// Atomic refresh: the current list stays visible until the new one arrives.
  /// [force] is false for automatic triggers throttled by
  /// [pageRefreshThrottle]; [silent] skips the progress state and error toast.
  Future<void> _fetchReleases({bool force = true, bool silent = false}) async {
    if (_fetching) return;
    if (!force &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < pageRefreshThrottle) {
      return;
    }
    _fetching = true;
    if (!silent) {
      setState(() {
        if (_releases != null) {
          _refreshing = true;
        } else {
          _loading = true;
          _error = '';
        }
      });
    }
    try {
      final List<ReleaseInfo> releases = await ref
          .read(updateApiProvider)
          .fetchReleases();
      if (!mounted) return;
      _lastLoadedAt = DateTime.now();
      setState(() {
        _releases = releases;
        _error = '';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final String message = errorMessage(error);
      if (_releases != null) {
        if (!silent) ToastService.error(message);
      } else {
        setState(() {
          _error = message;
          _loading = false;
        });
      }
    } finally {
      _fetching = false;
      if (mounted && _refreshing) setState(() => _refreshing = false);
    }
  }

  Widget _buildBody(BuildContext context, {required bool pullRefresh}) {
    final List<ReleaseInfo>? releases = _releases;
    final Widget child;
    if (releases == null && _loading) {
      child = AppPageBody(
        padding: _pagePadding(context),
        onRefresh: pullRefresh ? _fetchReleases : null,
        children: const <Widget>[
          Padding(
            padding: EdgeInsets.only(top: 48),
            child: AppStateView(title: '正在加载更新日志', loading: true),
          ),
        ],
      );
    } else if (releases == null) {
      child = AppPageBody(
        padding: _pagePadding(context),
        onRefresh: pullRefresh ? _fetchReleases : null,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: AppStateView(
              title: '加载失败',
              description: _error,
              icon: const Icon(LucideIcons.cloudOff, size: 30),
              action: AppButton(
                label: '重新加载',
                tone: AppButtonTone.neutral,
                onPressed: () => _fetchReleases(),
              ),
            ),
          ),
        ],
      );
    } else if (releases.isEmpty) {
      child = AppPageBody(
        padding: _pagePadding(context),
        onRefresh: pullRefresh ? _fetchReleases : null,
        children: const <Widget>[
          Padding(
            padding: EdgeInsets.only(top: 48),
            child: AppStateView(
              title: '暂无更新日志',
              description: '发布新版本后会显示在这里',
              icon: Icon(LucideIcons.history, size: 30),
            ),
          ),
        ],
      );
    } else {
      child = PullToRefresh(
        enabled: pullRefresh,
        onRefresh: _fetchReleases,
        padding: _pagePadding(context),
        semanticChildCount: releases.length,
        sliver: _ReleaseList(releases: releases),
      );
    }
    return Stack(
      children: <Widget>[
        child,
        if (_refreshing && releases != null)
          Positioned(
            left: 0,
            right: 0,
            top: context.appBarInset,
            child: const AppRefreshProgress(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final ManualRefreshMode manualMode = ref.watch(
      settingsProvider.select((SettingsState value) => value.manualRefreshMode),
    );
    final bool pullRefresh = manualMode == ManualRefreshMode.pull;

    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => _fetchReleases(force: force, silent: true),
      child: AppSubpageScaffold(
        title: '更新日志',
        actions: <Widget>[
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: () => _fetchReleases(),
            ),
        ],
        body: _buildBody(context, pullRefresh: pullRefresh),
      ),
    );
  }
}

EdgeInsets _pagePadding(BuildContext context) {
  final EdgeInsets safe = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(
    AppSpacing.page + safe.left,
    context.appBarInset + 8,
    AppSpacing.page + safe.right,
    24 + safe.bottom,
  );
}

class _ReleaseList extends StatelessWidget {
  const _ReleaseList({required this.releases});

  final List<ReleaseInfo> releases;

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: releases.length,
      itemBuilder: (BuildContext context, int index) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: appContentMaxWidth),
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.section),
              child: _ReleaseCard(release: releases[index]),
            ),
          ),
        );
      },
    );
  }
}

class _ReleaseCard extends StatefulWidget {
  const _ReleaseCard({required this.release});

  final ReleaseInfo release;

  @override
  State<_ReleaseCard> createState() => _ReleaseCardState();
}

class _ReleaseCardState extends State<_ReleaseCard> {
  bool _expanded = false;

  void _toggle() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final ReleaseInfo release = widget.release;
    final String notes = releaseChangeNotes(release.notes);
    final String date = _formatDate(release.publishedAt);

    return AppCard(
      glass: false,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'v${release.displayVersion}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        if (date.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            date,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (release.prerelease) ...<Widget>[
                    AppPill(
                      label: '预发布',
                      background: colors.tertiaryContainer,
                      foreground: colors.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                  ],
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: GlyphIcon(
                      AppGlyphs.chevronDown,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Container(
                          height: 1,
                          color: colors.outlineVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 12),
                        if (notes.isEmpty)
                          Text(
                            '该版本暂无更新说明',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.55,
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else
                          ReleaseNotesView(data: notes),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

String _formatDate(String iso) {
  final DateTime? parsed = DateTime.tryParse(iso);
  if (parsed == null) return '';
  final DateTime date = parsed.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
