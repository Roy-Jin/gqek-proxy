import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_result.dart';
import '../../../core/services/oss_service.dart';
import '../../../core/state/refresh_policy.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/widgets/app_states.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_network_image.dart';
import '../../../core/utils/error_message.dart';
import '../../settings/state/settings_controller.dart';
import '../data/activity_api.dart';
import '../data/activity_edit_mapper.dart';
import '../domain/activity_models.dart';
import '../domain/create_activity_models.dart';
import 'create_activity_page.dart';
import 'widgets/activity_sheets.dart';
import 'widgets/activity_status_chip.dart';
import 'widgets/finish_report_sheet.dart';
import 'widgets/qr_preview.dart';

class ActivityDetailPage extends ConsumerStatefulWidget {
  const ActivityDetailPage({
    super.key,
    required this.activityId,
    this.tab,
    this.listCover = '',
    this.listDuration = '',
  });

  /// Null when the caller only knows the id; the page then probes both tabs.
  final ActivityTab? tab;
  final String activityId;
  final String listCover;

  /// Value the list showed for this row; sports details omit the credit.
  final String listDuration;

  @override
  ConsumerState<ActivityDetailPage> createState() => _ActivityDetailPageState();
}

class _ActivityDetailPageState extends ConsumerState<ActivityDetailPage> {
  ActivityDetail? _detail;
  Map<String, dynamic>? _rawDetail;
  ActivityTab? _resolvedTab;
  bool _loading = true;
  bool _fetching = false;
  DateTime? _lastLoadedAt;
  String _error = '';
  bool _signing = false;
  bool _cancelling = false;
  String _ossCover = '';
  String _payloadSignature = '';
  final List<OSSFileInfo> _reportAttachments = <OSSFileInfo>[];

  ActivityApi get _api => ref.read(activityApiProvider);

  @override
  void initState() {
    super.initState();
    _fetchDetail();
  }

  /// Atomic refresh: the current detail stays on screen until the new one
  /// arrives. [force] is false for automatic triggers, which reuse a detail
  /// fetched within [pageRefreshThrottle]. [silent] skips the progress state
  /// so an automatic refresh only rebuilds when the data changes.
  Future<void> _fetchDetail({bool force = true, bool silent = false}) async {
    if (_fetching) return;
    if (!force &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < pageRefreshThrottle) {
      return;
    }
    if (widget.activityId.isEmpty) {
      setState(() {
        _loading = false;
        _error = '缺少活动 ID';
      });
      return;
    }
    _fetching = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }
    final ActivityTab? preferred = _resolvedTab ?? widget.tab;
    final List<ActivityTab> candidates = preferred == null
        ? ActivityTab.values
        : <ActivityTab>[preferred];
    ActivityDetail? detail;
    Map<String, dynamic>? rawDetail;
    String lastError = '';
    String nextSignature = '';
    try {
      for (final ActivityTab tab in candidates) {
        try {
          final ApiResult result = await _api.detail(
            tab: tab,
            activityId: widget.activityId,
          );
          result.ensureSuccess();
          final Map<String, dynamic>? data = (result.payload as Map?)
              ?.cast<String, dynamic>();
          if (data == null ||
              '${data['activityId'] ?? ''}' != widget.activityId) {
            throw StateError('当前分类下没有该活动');
          }
          detail = ActivityDetail.fromJson(data);
          rawDetail = data;
          nextSignature = jsonEncode(data);
          _resolvedTab = tab;
          break;
        } catch (error) {
          lastError = errorMessage(error);
        }
      }
      if (!mounted) return;
      if (detail != null) {
        _rawDetail = rawDetail;
        // A refresh that returns the same payload skips the rebuild, so an
        // automatic refresh never re-lays out the page.
        final bool unchanged =
            _detail != null && nextSignature == _payloadSignature;
        _payloadSignature = nextSignature;
        if (!unchanged) setState(() => _detail = detail);
        _lastLoadedAt = DateTime.now();
        unawaited(_resolveOssCover(detail));
      } else {
        final String message = lastError.isEmpty ? '暂无活动数据' : lastError;
        final bool hadDetail = _detail != null;
        if (hadDetail) {
          // A failed refresh keeps the previous detail; automatic triggers
          // stay quiet instead of toasting on every resume.
          if (!silent) {
            setState(() => _error = message);
            ToastService.error(message);
          }
        } else {
          setState(() => _error = message);
        }
      }
    } finally {
      _fetching = false;
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  bool get _canManageMembers {
    final int status = _detail?.status ?? 0;
    return status > 2 && status < 7;
  }

  /// Sign management stays visible for the whole activity lifecycle so the tool
  /// set is discoverable, but only unlocks once registration has closed.
  bool get _showSign {
    final ActivityDetail? detail = _detail;
    if (detail == null) return false;
    return detail.checkinFlag != 0 && detail.status <= 7;
  }

  bool get _signEnabled => (_detail?.status ?? 0) >= 4;

  /// The finish section is shown from the beginning and stays disabled until
  /// the activity reaches the finish-report states.
  bool get _showFinish {
    final int status = _detail?.status ?? 0;
    return status <= 8;
  }

  bool get _finishEnabled {
    final int status = _detail?.status ?? 0;
    return status == 6 || status == 8;
  }

  static const String _signLockedHint = '报名结束后即可使用签到管理';
  static const String _qrLockedHint = '请先开启签到或签退功能';
  static const String _finishLockedHint = '活动结束后可提交完结报告';

  bool get _qrDisabled {
    final ActivityDetail? detail = _detail;
    if (detail == null) return true;
    return detail.signFlag != '1' && detail.signOutFlag != '1';
  }

  _SignMode get _signMode => _SignMode.of(_detail);

  /// Options follow the attendance standard chosen when creating the activity.
  List<_SignMode> get _signModes {
    final List<_SignMode> modes = switch (_detail?.checkinFlag ?? 1) {
      2 => const <_SignMode>[_SignMode.off, _SignMode.sign],
      3 => const <_SignMode>[_SignMode.off, _SignMode.signOut],
      0 => const <_SignMode>[],
      _ => const <_SignMode>[_SignMode.off, _SignMode.both],
    };
    if (modes.isEmpty) return modes;
    final _SignMode current = _signMode;
    return modes.contains(current) ? modes : <_SignMode>[...modes, current];
  }

  String get _cover {
    final ActivityDetail? detail = _detail;
    if (detail != null) {
      if (detail.activityAvatarImg.isNotEmpty) return detail.activityAvatarImg;
      if (detail.activityAvatarUrl.isNotEmpty) return detail.activityAvatarUrl;
    }
    if (_ossCover.isNotEmpty) return _ossCover;
    return widget.listCover;
  }

  /// Detail payloads may only expose the cover as an OSS file id, which matters
  /// for entries that have no list row to borrow a cover from (todo messages).
  Future<void> _resolveOssCover(ActivityDetail detail) async {
    if (detail.activityAvatarImg.isNotEmpty ||
        detail.activityAvatarUrl.isNotEmpty ||
        widget.listCover.isNotEmpty) {
      return;
    }
    final String avatar = detail.activityAvatar;
    if (avatar.isEmpty) return;
    try {
      final bool remote =
          avatar.startsWith('http://') || avatar.startsWith('https://');
      final String url = remote
          ? avatar
          : await ref.read(ossServiceProvider).resolveUrl(avatar);
      if (!mounted || url.isEmpty) return;
      if (_detail?.activityId != detail.activityId) return;
      setState(() => _ossCover = url);
    } catch (_) {
      // Silent: keep the placeholder cover when the lookup fails.
    }
  }

  Future<void> _changeSign(_SignMode mode) async {
    final ActivityDetail? detail = _detail;
    if (detail == null || _signing || mode == _signMode) return;
    setState(() => _signing = true);
    try {
      final ApiResult result = await _api.signFlagChange(
        activityId: widget.activityId,
        signFlag: mode.signFlag,
        signOutFlag: mode.signOutFlag,
      );
      result.ensureSuccess();
      if (!mounted) return;
      setState(() {
        _detail = detail.copyWith(
          signFlag: mode.signFlag,
          signOutFlag: mode.signOutFlag,
        );
      });
      ToastService.success('操作成功');
    } catch (error) {
      ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _signing = false);
    }
  }

  Future<String> _loadSignQr() async {
    final ApiResult result = await _api.signQrCode(widget.activityId);
    result.ensureSuccess();
    final Map<String, dynamic>? data = (result.payload as Map?)
        ?.cast<String, dynamic>();
    final Map<String, dynamic>? qrMap = (data?['qrMap'] as Map?)
        ?.cast<String, dynamic>();
    final String url = '${qrMap?['url'] ?? ''}';
    if (url.isEmpty) throw Exception('暂未获取到二维码');
    return url;
  }

  /// The whole tile grows into the black QR viewer, matching the activity
  /// card's opening motion.
  Widget _qrEntry({
    required Widget Function(VoidCallback open) closed,
    required WidgetBuilder open,
  }) {
    // The tile sits in a section run, so it must take the run's corner shape
    // instead of its own rounded card.
    return Builder(
      builder: (BuildContext context) {
        final BorderRadius radius = listItemRadiusOf(
          ItemPositionProvider.of(context)?.position,
        );
        return OpenContainer<void>(
          transition: OpenContainerTransition.zoom,
          clipBehavior: Clip.antiAlias,
          closedShape: RoundedSuperellipseBorder(borderRadius: radius),
          openBuilder: (BuildContext context, VoidCallback _) => open(context),
          closedBuilder: (BuildContext context, VoidCallback open) =>
              closed(open),
        );
      },
    );
  }

  String get _signQrAction => switch (_signMode) {
    _SignMode.signOut => '签退',
    _SignMode.both => '签到签退',
    _ => '签到',
  };

  Future<void> _openMembers() async {
    await showCountersignSheet(context, activityId: widget.activityId);
  }

  Future<void> _openMemberManage() async {
    final ActivityDetail? detail = _detail;
    await showMemberManageSheet(
      context,
      activityId: widget.activityId,
      manageable: _canManageMembers,
      adminName: detail?.studentName ?? '',
      adminPhone: detail?.studentPhone ?? '',
      onChanged: _fetchDetail,
    );
  }

  Future<void> _openSignupAudit() async {
    await showSignupAuditSheet(
      context,
      activityId: widget.activityId,
      activityName: _detail?.activityName ?? '',
      onChanged: _fetchDetail,
    );
  }

  Future<void> _openFinishReport() async {
    await showFinishReportSheet(
      context,
      activityId: widget.activityId,
      attachments: _reportAttachments,
      onChanged: _fetchDetail,
      reApply: _detail?.status == 8,
    );
  }

  /// Cultural activities are final once created; volunteer activities can be
  /// edited until they finish. The form limits fields after the first review.
  bool get _canEdit {
    final int status = _detail?.status ?? 0;
    final bool cultural = (_resolvedTab ?? widget.tab) == ActivityTab.sports;
    return !cultural && status >= 1 && status < 10;
  }

  /// Only cultural activities expose cancellation, and only before the
  /// activity is completed.
  bool get _canCancel {
    final int status = _detail?.status ?? 0;
    final bool cultural = (_resolvedTab ?? widget.tab) == ActivityTab.sports;
    return cultural && status >= 1 && status <= 6;
  }

  Future<void> _cancelActivity() async {
    final ActivityDetail? detail = _detail;
    if (detail == null || _cancelling) return;
    final String? reason = await showFloatingDialog<String>(
      context: context,
      child: const _CancelReasonDialog(),
    );
    if (reason == null || !mounted) return;
    setState(() => _cancelling = true);
    try {
      final ApiResult result = await _api.cancelActivity(
        detail.activityId,
        reason: reason,
      );
      result.ensureSuccess();
      if (!mounted) return;
      ToastService.success('活动已取消');
      await _fetchDetail();
    } catch (error) {
      if (mounted) ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _openEditActivity() async {
    final ActivityDetail? detail = _detail;
    final Map<String, dynamic>? raw = _rawDetail;
    final ActivityTab? tab = _resolvedTab ?? widget.tab;
    if (detail == null || raw == null || tab == null) return;
    final ActivityEditForm form = activityEditFormFromDetail(
      raw,
      tab: tab,
      coverUrl: _cover,
    );
    final bool? updated = await BaseNavigator.push<bool>(
      context,
      CreateActivityFormPage(
        kind: tab == ActivityTab.sports
            ? ActivityCreateKind.cultural
            : ActivityCreateKind.volunteer,
        editActivityId: detail.activityId,
        initialSnapshot: form.snapshot,
        initialProcessId: form.processId,
        initialCover: form.cover,
        initialAttachments: form.attachments,
        editRaw: raw,
        limitedEdit: detail.status != 1,
      ),
    );
    if (updated == true && mounted) {
      unawaited(_fetchDetail());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ActivityDetail? detail = _detail;
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final bool pullRefresh = ref.watch(
      settingsProvider.select(
        (SettingsState value) =>
            value.manualRefreshMode == ManualRefreshMode.pull,
      ),
    );
    final Widget scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: _HeroCover(
            cover: _cover,
            cultural: (_resolvedTab ?? widget.tab) == ActivityTab.sports,
          ),
        ),
        if (detail != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              14,
              AppSpacing.page,
              0,
            ),
            sliver: SliverList.list(children: _sections(detail)),
          )
        else
          _stateSliver(),
        const SliverToBoxAdapter(child: SizedBox(height: 44)),
      ],
    );
    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => _fetchDetail(force: force, silent: true),
      child: AppSubpageScaffold(
        title: '活动详情',
        actions: <Widget>[
          if (_canEdit || _canCancel)
            PopupAnchor(
              targetBuilder: (PopupOpen open) => AppBarIconButton(
                icon: const GlyphIcon(AppGlyphs.more),
                tooltip: '更多操作',
                onPressed: open,
              ),
              popupBuilder: (BuildContext popupContext) {
                final bool showSubtitles = AppSubtitleScope.visibleOf(
                  popupContext,
                );
                return PopupMenu(
                  items: <PopupMenuItem>[
                    if (_canEdit)
                      PopupMenuItem(
                        glyph: AppGlyphs.edit,
                        label: '编辑活动',
                        subtitle: showSubtitles ? '修改活动信息' : null,
                        onPressed: _openEditActivity,
                      ),
                    if (_canCancel)
                      PopupMenuItem(
                        glyph: AppGlyphs.delete,
                        label: '取消活动',
                        subtitle: showSubtitles ? '取消后活动将不再展示' : null,
                        danger: true,
                        onPressed: _cancelActivity,
                      ),
                  ],
                );
              },
            ),
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: () => _fetchDetail(),
            ),
        ],
        body: Stack(
          children: <Widget>[
            // The top line carries both refresh and sign-toggle progress,
            // including pull-to-refresh.
            PullToRefresh(
              enabled: pullRefresh,
              onRefresh: _fetchDetail,
              child: scroll,
            ),
            if ((_loading || _signing) && detail != null)
              Positioned(
                left: 0,
                right: 0,
                top: context.appBarInset,
                child: const AppRefreshProgress(),
              ),
          ],
        ),
      ),
    );
  }

  /// Loading, empty and failed states sit right under the half-loaded cover, so
  /// the page never jumps between a bare screen and the finished layout.
  Widget _stateSliver() {
    if (_error.isNotEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 24),
          child: AppErrorState(message: _error, onRetry: _fetchDetail),
        ),
      );
    }
    if (_loading) {
      return const SliverToBoxAdapter(child: _DetailSkeleton());
    }
    return const SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(top: 48),
        child: AppEmpty(title: '暂无活动数据'),
      ),
    );
  }

  List<Widget> _sections(ActivityDetail detail) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool manageable = _canManageMembers;
    final ActivityTab? tab = _resolvedTab ?? widget.tab;

    return <Widget>[
      _HeaderCard(detail: detail, tab: tab, listDuration: widget.listDuration),
      AppSection(
        title: '成员与报名',
        icon: const Icon(LucideIcons.users),
        items: <Widget>[
          AppListRow(
            leading: AppIconBadge(icon: const Icon(LucideIcons.users)),
            title: '活动成员',
            subtitle: manageable
                ? '共 ${detail.memberNum} 人，可添加或移除成员'
                : '共 ${detail.memberNum} 人',
            alwaysShowSubtitle: true,
            trailing: const _Chevron(),
            onTap: _openMemberManage,
          ),
          _qrEntry(
            closed: (VoidCallback open) => AppListRow(
              leading: AppIconBadge(icon: const GlyphIcon(AppGlyphs.qrCode)),
              title: '报名二维码',
              subtitle: '扫码报名参加活动',
              trailing: const _Chevron(outward: true),
              onTap: open,
            ),
            open: (BuildContext context) => QrPreviewPage(
              title: detail.activityName,
              action: '报名',
              data: jsonEncode(<String, Object?>{
                'businessId': widget.activityId,
                'type': 1,
                'content': null,
                'url': '/pages/home/recommendation/eventDetails',
              }),
            ),
          ),
          AppListRow(
            leading: AppIconBadge(icon: const Icon(LucideIcons.clipboardCheck)),
            title: '报名审核',
            subtitle: '审核报名待办',
            trailing: const _Chevron(),
            onTap: _openSignupAudit,
          ),
        ],
      ),
      if (_showSign)
        Opacity(
          opacity: _signEnabled ? 1 : 0.45,
          child: AppSection(
            title: '签到管理',
            icon: const GlyphIcon(AppGlyphs.checkCircle),
            items: <Widget>[
              AppSegmentedTile<_SignMode>(
                leading: const AppIconBadge(icon: Icon(LucideIcons.userCheck)),
                title: '签到签退',
                subtitle: '开启后参与者可扫码签到',
                value: _signMode,
                segments: <(_SignMode, String)>[
                  for (final _SignMode mode in _signModes) (mode, mode.label),
                ],
                onChanged: _signEnabled
                    ? _changeSign
                    : (_) => ToastService.info(_signLockedHint),
              ),
              _qrEntry(
                closed: (VoidCallback open) {
                  final Widget row = AppListRow(
                    leading: AppIconBadge(
                      icon: const GlyphIcon(AppGlyphs.qrCode),
                    ),
                    title: '签到签退二维码',
                    subtitle: '点击预览二维码，供参与者扫码',
                    trailing: const _Chevron(outward: true),
                    onTap: !_signEnabled
                        ? () => ToastService.info(_signLockedHint)
                        : _qrDisabled
                        ? () => ToastService.info(_qrLockedHint)
                        : open,
                  );
                  // Locked by the sign flags only; the section dim covers the
                  // case where sign management itself is not available yet.
                  if (!_signEnabled || !_qrDisabled) return row;
                  return Opacity(opacity: 0.45, child: row);
                },
                open: (BuildContext context) => QrPreviewPage(
                  title: detail.activityName,
                  action: _signQrAction,
                  loader: _loadSignQr,
                ),
              ),
              AppListRow(
                leading: AppIconBadge(icon: const Icon(LucideIcons.userPlus)),
                title: '成员补签',
                subtitle: '为未签到、未签退的成员补签',
                trailing: const _Chevron(),
                onTap: _signEnabled
                    ? _openMembers
                    : () => ToastService.info(_signLockedHint),
              ),
            ],
          ),
        ),
      if (_showFinish)
        Opacity(
          opacity: _finishEnabled ? 1 : 0.45,
          child: AppSection(
            title: '活动结项',
            icon: const Icon(LucideIcons.clipboardCheck),
            items: <Widget>[
              AppListRow(
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.clipboardCheck),
                ),
                title: '活动完结报告',
                subtitle: detail.status == 8
                    ? '完结报告已驳回，可修改后重新提交'
                    : '提交活动总结、经费与附件',
                trailing: const _Chevron(),
                onTap: _finishEnabled
                    ? _openFinishReport
                    : () => ToastService.info(_finishLockedHint),
              ),
            ],
          ),
        ),
      AppSection(
        title: '时间与地点',
        icon: const Icon(LucideIcons.calendarDays),
        items: <Widget>[
          AppListRow(
            leading: AppIconBadge(icon: const Icon(LucideIcons.calendarDays)),
            title: '报名时间',
            subtitle:
                '${detail.registerStartTime} ~\n${detail.registerEndTime}',
            alwaysShowSubtitle: true,
          ),
          AppListRow(
            leading: AppIconBadge(icon: const Icon(LucideIcons.calendarDays)),
            title: '活动时间',
            subtitle:
                '${detail.activityStartTime} ~\n${detail.activityEndTime}',
            alwaysShowSubtitle: true,
          ),
          AppListRow(
            leading: AppIconBadge(icon: const Icon(LucideIcons.mapPin)),
            title: '活动地点',
            subtitle: detail.activityLocation.isEmpty
                ? '—'
                : detail.activityLocation,
            alwaysShowSubtitle: true,
          ),
        ],
      ),
      if (tab == ActivityTab.sports || detail.checkinFlag != 0)
        AppSection(
          title: '活动信息',
          icon: const Icon(LucideIcons.info),
          items: <Widget>[
            if (tab == ActivityTab.sports) ...<Widget>[
              AppListRow(
                leading: AppIconBadge(icon: const Icon(LucideIcons.landmark)),
                title: '活动级别',
                subtitle: detail.degreeLabel,
                alwaysShowSubtitle: true,
              ),
              AppListRow(
                leading: AppIconBadge(icon: const Icon(LucideIcons.userPlus)),
                title: '报名方式',
                subtitle: detail.signUpTypeLabel,
                alwaysShowSubtitle: true,
              ),
              AppListRow(
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.clipboardList),
                ),
                title: '提交作业',
                subtitle: detail.taskFlagLabel,
                alwaysShowSubtitle: true,
              ),
            ],
            AppListRow(
              leading: AppIconBadge(icon: const Icon(LucideIcons.userCheck)),
              title: '考勤标准',
              subtitle: detail.checkinFlagLabel,
              alwaysShowSubtitle: true,
            ),
          ],
        ),
      if (detail.teachers.any((ActivityTeacher t) => t.name.isNotEmpty))
        AppSection(
          title: '指导教师',
          icon: const Icon(LucideIcons.graduationCap),
          items: <Widget>[
            for (final ActivityTeacher teacher in detail.teachers)
              if (teacher.name.isNotEmpty)
                AppListRow(
                  leading: AppIconBadge(
                    icon: const Icon(LucideIcons.graduationCap),
                  ),
                  title: teacher.name,
                  subtitle: teacher.summary.isEmpty ? '—' : teacher.summary,
                  alwaysShowSubtitle: true,
                ),
          ],
        ),
      if (detail.classHours.isNotEmpty)
        AppSection(
          title: '学时明细',
          icon: const GlyphIcon(AppGlyphs.clock),
          items: <Widget>[
            AppSectionRow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final String hour in detail.classHours)
                      AppPill(
                        label: '$hour 学时',
                        background: colors.primaryContainer,
                        foreground: colors.onPrimaryContainer,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      if (detail.content.isNotEmpty || detail.purpose.isNotEmpty)
        AppSection(
          title: '活动简介',
          icon: const GlyphIcon(AppGlyphs.info),
          items: <Widget>[
            AppSectionRow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Text(
                  detail.content.isNotEmpty ? detail.content : detail.purpose,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.75,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
    ];
  }
}

/// Asks for the cancellation reason, matching the H5 client's bottom sheet.
class _CancelReasonDialog extends StatefulWidget {
  const _CancelReasonDialog();

  @override
  State<_CancelReasonDialog> createState() => _CancelReasonDialogState();
}

class _CancelReasonDialogState extends State<_CancelReasonDialog> {
  final TextEditingController _reason = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    final String reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = '取消原因不能为空');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AlertDialog(
      title: '取消活动',
      destructive: true,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('再想想'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('提交')),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '取消后活动将不再展示，且无法恢复。',
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(
              text: '取消原因',
              children: <InlineSpan>[
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: colors.error),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          FilledInputTheme(
            fillColor: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: TextField(
              controller: _reason,
              autofocus: true,
              minLines: 3,
              maxLines: 3,
              maxLength: 300,
              onChanged: (_) {
                if (_error.isNotEmpty) setState(() => _error = '');
              },
              decoration: const InputDecoration(
                hintText: '请输入取消理由',
                isDense: true,
              ),
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error,
                style: TextStyle(fontSize: 12, color: colors.error),
              ),
            ),
        ],
      ),
    );
  }
}

/// Placeholder built from the real card and section components, so the layout
/// before and after loading is identical; only the text is swapped for bars.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        14,
        AppSpacing.page,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SkeletonPill(width: 200, height: 19),
                const SizedBox(height: 10),
                const Row(
                  spacing: 8,
                  children: <Widget>[
                    SkeletonPill(width: 56, height: 22),
                    SkeletonPill(width: 72, height: 22),
                  ],
                ),
                const SizedBox(height: 14),
                const SkeletonPill(width: 150, height: 12),
                const SizedBox(height: 8),
                const SkeletonPill(width: 120, height: 12),
                const SizedBox(height: 16),
                Container(
                  height: 1,
                  color: colors.onSurface.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: <Widget>[
                    Expanded(child: _SkeletonStat()),
                    _SkeletonStatRule(),
                    Expanded(child: _SkeletonStat()),
                    _SkeletonStatRule(),
                    Expanded(child: _SkeletonStat()),
                  ],
                ),
              ],
            ),
          ),
          const AppSection(
            title: '成员与报名',
            icon: Icon(LucideIcons.users),
            items: <Widget>[_SkeletonRow(), _SkeletonRow(), _SkeletonRow()],
          ),
          const AppSection(
            title: '时间与地点',
            icon: Icon(LucideIcons.calendarDays),
            items: <Widget>[_SkeletonRow(), _SkeletonRow(), _SkeletonRow()],
          ),
        ],
      ),
    );
  }
}

class _SkeletonStat extends StatelessWidget {
  const _SkeletonStat();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: <Widget>[
        SkeletonPill(width: 44, height: 18),
        SizedBox(height: 6),
        SkeletonPill(width: 34, height: 10),
      ],
    );
  }
}

class _SkeletonStatRule extends StatelessWidget {
  const _SkeletonStatRule();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: ColorScheme.of(context).onSurface.withValues(alpha: 0.07),
    );
  }
}

/// Same metrics as [AppListRow]: 16 side padding, 34 badge, 16 title gap.
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: <Widget>[
          SkeletonPill(width: 34, height: 34),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonPill(width: 108, height: 12),
                SizedBox(height: 7),
                SkeletonPill(width: 160, height: 10),
              ],
            ),
          ),
          SizedBox(width: 12),
          SkeletonPill(width: 14, height: 14),
        ],
      ),
    );
  }
}

/// Cover fading into the page: the bar stays legible on bright photos and the
/// glass card below reads as a pane lifted off the image.
class _HeroCover extends StatelessWidget {
  const _HeroCover({required this.cover, required this.cultural});

  final String cover;
  final bool cultural;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return SizedBox(
      height: 240,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _ActivityCover(url: cover, cultural: cultural),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  colors.scrim.withValues(alpha: 0.20),
                  colors.scrim.withValues(alpha: 0.05),
                  SurfaceLevel.page.colorOf(colors),
                ],
                stops: const <double>[0, 0.55, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Identity card under the cover: name, tags and the three headline numbers.
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.detail,
    required this.tab,
    required this.listDuration,
  });

  final ActivityDetail detail;
  final ActivityTab? tab;
  final String listDuration;

  /// Sports details may omit the duration, so fall back to the row value or
  /// the class-hour entries (both equal the credit shown in the list).
  String _credit() {
    final List<String> candidates = <String>[
      listDuration,
      detail.duration,
      ...detail.classHours,
    ];
    for (final String raw in candidates) {
      final String value = raw.trim();
      if (value.isEmpty) continue;
      final double? number = double.tryParse(value);
      if (number != null && number == 0) continue;
      return value;
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final int? limit = detail.limitPeople;
    final String people =
        '${detail.memberNum}${limit != null && limit > 0 ? '/$limit' : ''}';
    final String fund = detail.fund.isEmpty ? '—' : detail.fund;
    final bool sports = tab == ActivityTab.sports;
    final String credit = _credit();
    final List<String> owner = <String>[
      if (detail.studentName.isNotEmpty) detail.studentName,
      if (detail.studentPhone.isNotEmpty) detail.studentPhone,
    ];

    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            detail.activityName,
            style: TextStyle(
              fontSize: 19,
              height: 1.3,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              ActivityStatusChip(status: detail.status),
              if (detail.activityClassifyName.isNotEmpty)
                AppPill(
                  label: detail.activityClassifyName,
                  background: colors.surfaceContainerHighest,
                  foreground: colors.onSurfaceVariant,
                ),
            ],
          ),
          if (detail.processName.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              detail.processName,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (detail.maintainerName.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            _MetaLine(
              icon: const Icon(LucideIcons.landmark),
              text: detail.maintainerName,
            ),
          ],
          if (owner.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _MetaLine(
              icon: const GlyphIcon(AppGlyphs.account),
              text: owner.join(' · '),
            ),
          ],
          const SizedBox(height: 16),
          Container(height: 1, color: colors.onSurface.withValues(alpha: 0.06)),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _Stat(label: '参与人数', value: people, unit: '人'),
              ),
              const _StatRule(),
              Expanded(
                child: sports
                    ? _Stat(
                        label: '活动学分',
                        value: credit,
                        unit: credit == '—' ? '' : '分',
                      )
                    : _Stat(
                        label: '活动时长',
                        value: detail.duration.isEmpty ? '—' : detail.duration,
                        unit: detail.duration.isEmpty ? '' : '小时',
                      ),
              ),
              const _StatRule(),
              Expanded(
                child: _Stat(
                  label: '活动经费',
                  value: fund,
                  unit: fund == '—' ? '' : '元',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Row(
      children: <Widget>[
        IconTheme(
          data: IconThemeData(
            size: 15,
            color: colors.primary.withValues(alpha: 0.85),
          ),
          child: icon,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.unit});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            if (unit.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _StatRule extends StatelessWidget {
  const _StatRule();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: ColorScheme.of(context).onSurface.withValues(alpha: 0.07),
    );
  }
}

enum _SignMode {
  off('关闭', '0', '0', GlyphIcon(AppGlyphs.block)),
  sign('签到', '1', '0', Icon(LucideIcons.logIn)),
  signOut('签退', '0', '1', Icon(LucideIcons.logOut)),
  both('签到+签退', '1', '1', GlyphIcon(AppGlyphs.checkCircle));

  const _SignMode(this.label, this.signFlag, this.signOutFlag, this.icon);

  final String label;
  final String signFlag;
  final String signOutFlag;
  final Widget icon;

  static _SignMode of(ActivityDetail? detail) {
    final bool sign = detail?.signFlag == '1';
    final bool signOut = detail?.signOutFlag == '1';
    if (sign && signOut) return _SignMode.both;
    if (sign) return _SignMode.sign;
    if (signOut) return _SignMode.signOut;
    return _SignMode.off;
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({this.outward = false});

  final bool outward;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    if (outward) {
      return GlyphIcon(
        AppGlyphs.openExternal,
        size: 18,
        color: colors.onSurfaceVariant,
      );
    }
    return GlyphIcon(
      Glyphs.chevronForward,
      size: 16,
      color: colors.onSurfaceVariant.withValues(alpha: 0.5),
    );
  }
}

class _ActivityCover extends StatelessWidget {
  const _ActivityCover({required this.url, required this.cultural});

  final String url;
  final bool cultural;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget image = url.isEmpty
        ? Container(
            color: colors.primaryContainer,
            alignment: Alignment.center,
            child: GlyphIcon(
              cultural ? AppGlyphs.palette : AppGlyphs.sparkle,
              size: 26,
              color: colors.onPrimaryContainer.withValues(alpha: 0.7),
            ),
          )
        : AppNetworkImage(url: url, fit: BoxFit.cover, memCacheWidth: 1080);

    return SizedBox.expand(child: image);
  }
}
