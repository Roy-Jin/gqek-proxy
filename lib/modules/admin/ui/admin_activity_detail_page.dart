import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/services/oss_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/pull_to_refresh.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/app_dialogs.dart';
import '../../../core/ui/widgets/app_states.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/json_read.dart';
import '../../activity/domain/activity_models.dart';
import '../../activity/ui/widgets/activity_detail_hero.dart';
import '../../settings/state/settings_controller.dart';
import '../data/admin_activity_api.dart';
import '../domain/admin_models.dart';
import 'admin_activity_form_page.dart';
import 'widgets/admin_finish_report_sheet.dart';
import 'widgets/admin_info_tabs.dart';
import 'widgets/admin_member_tabs.dart';
import 'widgets/admin_section_sheet.dart';
import 'widgets/admin_widgets.dart';

class AdminActivityDetailPage extends ConsumerStatefulWidget {
  const AdminActivityDetailPage({
    super.key,
    required this.kind,
    required this.activityId,
    this.listCover = '',
    this.listDuration = '',
    this.auditId,
    this.auditResult = '',
  });

  final AdminActivityKind kind;
  final String activityId;
  final String listCover;
  final String listDuration;
  final String? auditId;
  final String auditResult;

  @override
  ConsumerState<AdminActivityDetailPage> createState() =>
      _AdminActivityDetailPageState();
}

class _AdminActivityDetailPageState
    extends ConsumerState<AdminActivityDetailPage> {
  Map<String, dynamic>? _raw;
  bool _loading = true;
  String _error = '';
  bool _auditing = false;
  String _ossCover = '';
  final ScrollController _scroll = ScrollController();

  AdminActivityApi get _api => ref.read(adminActivityApiProvider);

  bool get _volunteer => widget.kind == AdminActivityKind.volunteer;

  static String _sectionTitle(String key) {
    return switch (key) {
      'members' => '报名列表',
      'performance' => '成绩管理',
      'finish' => '完结报告',
      'deleted' => '已删除成员',
      'trajectory' => '审核轨迹',
      _ => '基本信息',
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _auditEnabled =>
      widget.auditResult == '0' &&
      widget.auditId != null &&
      widget.auditId!.isNotEmpty;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final ApiResult response = await _api.detail(
        volunteer: _volunteer,
        activityId: widget.activityId,
      );
      response.ensureSuccess();
      final Map<String, dynamic>? data = adminPayloadMap(response);
      if (!mounted) return;
      setState(() {
        _raw = data;
        _loading = false;
      });
      unawaited(_resolveOssCover(data));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = errorMessage(error);
        _loading = false;
      });
    }
  }

  /// Covers may arrive as a direct URL or only as an OSS file id.
  String _coverOf(Map<String, dynamic> raw) {
    final String img = jsonText(raw['activityAvatarImg']);
    if (img.isNotEmpty) return img;
    final String url = jsonText(raw['activityAvatarUrl']);
    if (url.isNotEmpty) return url;
    if (_ossCover.isNotEmpty) return _ossCover;
    return widget.listCover;
  }

  Future<void> _resolveOssCover(Map<String, dynamic>? raw) async {
    if (raw == null) return;
    if (jsonText(raw['activityAvatarImg']).isNotEmpty ||
        jsonText(raw['activityAvatarUrl']).isNotEmpty) {
      return;
    }
    final String avatar = jsonText(raw['activityAvatar']);
    if (avatar.isEmpty) return;
    try {
      final bool remote =
          avatar.startsWith('http://') || avatar.startsWith('https://');
      final String url = remote
          ? avatar
          : await ref.read(ossServiceProvider).resolveUrl(avatar);
      if (!mounted || url.isEmpty) return;
      if (jsonText(_raw?['activityId']) != jsonText(raw['activityId'])) return;
      setState(() => _ossCover = url);
    } catch (_) {
      // Keep the placeholder cover when the lookup fails.
    }
  }

  List<String> _visibleTabs(Map<String, dynamic> raw) {
    final int status = jsonInt(raw['status']);
    final bool history = jsonText(raw['historyFlag']) == '1';
    final List<String> tabs = <String>['basic'];
    if (status >= 3 && status <= 10) tabs.add('members');
    final bool showPerformance = _volunteer
        ? (status == 10 && !history)
        : (status >= 6 && status <= 10 && !history);
    if (showPerformance) tabs.add('performance');
    if (status >= 7 && status <= 10 && !history) tabs.add('finish');
    if (status >= 3 && status <= 10 && !history) tabs.add('deleted');
    return tabs;
  }

  bool _canFinish(Map<String, dynamic> raw) {
    final String userId = adminUserId(ref);
    return adminBool(raw['schoolAdministrator']) ||
        jsonText(raw['createBy']) == userId ||
        jsonText(raw['studentId']) == userId;
  }

  Future<void> _submitFinish({required bool reApply}) async {
    final bool? done = await showAdminFinishReportSheet(
      context,
      activityId: widget.activityId,
      reApply: reApply,
    );
    if (done == true) {
      if (mounted) ToastService.success(reApply ? '完结报告已重新提交' : '完结报告已提交');
      await _load();
    }
  }

  bool _canEdit(Map<String, dynamic> raw) {
    final int status = jsonInt(raw['status']);
    return jsonText(raw['historyFlag']) != '1' &&
        !const <int>{10, 99, 98}.contains(status);
  }

  List<_DetailAction> _actions(Map<String, dynamic> raw) {
    final AdminActivityRow row = AdminActivityRow.fromJson(raw);
    final int status = row.status;
    final bool canEdit = _canEdit(raw);
    final bool canDelete = status == 98 || status == 99;
    final bool canCancel = _volunteer
        ? !const <int>{10, 98, 99}.contains(status)
        : (status >= 1 && status <= 9);
    final bool canSuggest =
        !_volunteer && const <int>{2, 3, 4, 5}.contains(status);
    final bool canSubmit = _canFinish(raw) && (status == 6 || status == 8);
    return <_DetailAction>[
      if (canEdit)
        _DetailAction(
          glyph: AppGlyphs.edit,
          label: '编辑活动',
          subtitle: '修改活动信息',
          primary: true,
          onPressed: () => _openForm(edit: true),
        ),
      _DetailAction(
        glyph: AppGlyphs.copy,
        label: '复制活动',
        subtitle: '以当前活动为模板新建',
        onPressed: () => _openForm(copyRaw: raw),
      ),
      if (canSuggest)
        _DetailAction(
          glyph: AppGlyphs.star,
          label: row.suggestFlag == '0' ? '设为推荐' : '取消推荐',
          subtitle: row.suggestFlag == '0' ? '在首页展示该活动' : '不再推荐该活动',
          onPressed: _toggleSuggest,
        ),
      if (canSubmit)
        _DetailAction(
          glyph: AppGlyphs.checkCircle,
          label: status == 8 ? '重新提交报告' : '提交完结报告',
          subtitle: '提交活动结项材料',
          primary: true,
          onPressed: () => _submitFinish(reApply: status == 8),
        ),
      if (canCancel)
        _DetailAction(
          glyph: AppGlyphs.block,
          label: '取消活动',
          subtitle: '取消后活动将不再展示',
          danger: true,
          onPressed: _cancelActivity,
        ),
      if (canDelete)
        _DetailAction(
          glyph: AppGlyphs.delete,
          label: '删除活动',
          subtitle: '删除后不可恢复',
          danger: true,
          onPressed: _deleteActivity,
        ),
    ];
  }

  List<PopupMenuItem> _moreActions(
    Map<String, dynamic> raw,
    bool showSubtitles,
  ) {
    return <PopupMenuItem>[
      for (final _DetailAction action in _actions(raw))
        PopupMenuItem(
          glyph: action.glyph,
          label: action.label,
          subtitle: showSubtitles ? action.subtitle : null,
          danger: action.danger,
          onPressed: action.onPressed,
        ),
    ];
  }

  Future<void> _openForm({
    bool edit = false,
    Map<String, dynamic>? copyRaw,
  }) async {
    await BaseNavigator.push<bool>(
      context,
      edit
          ? AdminActivityFormPage(
              kind: widget.kind,
              editActivityId: widget.activityId,
              detailRaw: _raw,
            )
          : AdminActivityFormPage(kind: widget.kind, copyRaw: copyRaw),
    );
    if (mounted) await _load();
  }

  Future<void> _toggleSuggest() async {
    try {
      final ApiResult result = await _api.toggleSuggest(widget.activityId);
      result.ensureSuccess();
      if (!mounted) return;
      ToastService.success('操作成功');
      await _load();
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _cancelActivity() async {
    final String? reason = await showAdminInputDialog(
      context,
      title: '取消活动',
      message: '取消原因必填，最多 300 字',
      hint: '请输入取消原因',
      maxLines: 3,
      maxLength: 300,
      confirmText: '确认取消',
    );
    if (reason == null || !mounted) return;
    if (reason.isEmpty) {
      ToastService.error('请填写取消原因');
      return;
    }
    try {
      final ApiResult result = await _api.cancelActivity(
        volunteer: _volunteer,
        activityId: widget.activityId,
        reason: reason,
      );
      result.ensureSuccess();
      if (!mounted) return;
      ToastService.success('活动已取消');
      await _load();
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _deleteActivity() async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '删除活动',
      message: '确定删除该活动吗？删除后不可恢复。',
      confirmText: '删除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final ApiResult result = await _api.deleteActivity(
        volunteer: _volunteer,
        activityId: widget.activityId,
      );
      result.ensureSuccess();
      if (!mounted) return;
      ToastService.success('活动已删除');
      Navigator.of(context).pop(true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    }
  }

  Future<void> _audit() async {
    final String? auditId = widget.auditId;
    if (auditId == null || auditId.isEmpty || _auditing) return;
    final ({String status, String option})? choice =
        await showAdminAuditDialog(
          context,
          title: '审核活动',
          message: '请选择审核结果',
        );
    if (choice == null || !mounted) return;
    setState(() => _auditing = true);
    try {
      final ApiResult result = await _api.audit(
        auditId: auditId,
        auditStatus: choice.status,
        auditOption: choice.option.trim(),
      );
      result.ensureSuccess();
      if (!mounted) return;
      final bool approved = choice.status == '1';
      await showResultDialog(
        context,
        title: approved ? '已通过' : '已驳回',
        message: '已处理 1 项活动审核',
        okText: '完成',
        tone: DialogTone.success,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      ToastService.error(errorMessage(error));
    } finally {
      if (mounted) setState(() => _auditing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final bool pullRefresh = ref.watch(
      settingsProvider.select(
        (SettingsState value) =>
            value.manualRefreshMode == ManualRefreshMode.pull,
      ),
    );
    final Map<String, dynamic>? raw = _raw;
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final Widget content = _loading && raw == null
        ? const Center(child: ActivityIndicator())
        : _error.isNotEmpty && raw == null
        ? SingleChildScrollView(
            padding: const EdgeInsets.only(top: 40),
            child: AppErrorState(message: _error, onRetry: _load),
          )
        : raw == null
        ? const Padding(
            padding: EdgeInsets.only(top: 40),
            child: AppStateView(
              icon: GlyphIcon(AppGlyphs.clock, size: 30),
              title: '暂无活动详情',
            ),
          )
        : _buildLoaded(raw);
    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => _load(),
      child: AppSubpageScaffold(
        title: '${widget.kind.label}详情',
        actions: <Widget>[
          if (raw != null && _moreActions(raw, false).isNotEmpty)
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
                return PopupMenu(items: _moreActions(raw, showSubtitles));
              },
            ),
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: _load,
            ),
        ],
        body: Stack(
          children: <Widget>[
            PullToRefresh(
              enabled: pullRefresh,
              onRefresh: _load,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  safe.left,
                  0,
                  safe.right,
                  safe.bottom,
                ),
                child: content,
              ),
            ),
            if (_loading && raw != null)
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

  Widget _buildLoaded(Map<String, dynamic> raw) {
    final ActivityDetail detail = ActivityDetail.fromJson(raw);
    final bool auditEnabled = _auditEnabled;
    final List<String> sections = _visibleTabs(raw);
    final List<String> management = sections
        .where((String key) => key != 'basic')
        .toList(growable: false);
    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ActivityHeroCover(cover: _coverOf(raw), cultural: !_volunteer),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              14,
              AppSpacing.page,
              0,
            ),
            child: ActivityHeaderCard(
              detail: detail,
              sports: !_volunteer,
              listDuration: widget.listDuration,
              hostOverride: jsonText(raw['provinceFlag']) == '1' ? '省团委' : null,
            ),
          ),
        ),
        if (auditEnabled) SliverToBoxAdapter(child: _buildAuditCard()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              18,
              AppSpacing.page,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppSection(
                  title: '活动信息',
                  icon: const GlyphIcon(AppGlyphs.info, size: 16),
                  items: <Widget>[
                    AppOpenRow(
                      title: '基本信息',
                      subtitle: '活动内容、时间地点与报名条件',
                      leading: const AppIconBadge(
                        icon: GlyphIcon(AppGlyphs.info),
                      ),
                      onTap: () => _openSection('basic', raw),
                    ),
                  ],
                ),
                AppSection(
                  title: '审核记录',
                  icon: const GlyphIcon(AppGlyphs.clock, size: 16),
                  items: <Widget>[
                    AppOpenRow(
                      title: '审核轨迹',
                      subtitle: '查看活动各节点的审核记录',
                      leading: const AppIconBadge(
                        icon: GlyphIcon(AppGlyphs.clock),
                      ),
                      onTap: () => _openSection('trajectory', raw),
                    ),
                  ],
                ),
                if (management.isNotEmpty)
                  AppSection(
                    title: '活动管理',
                    icon: const GlyphIcon(AppGlyphs.appsList, size: 16),
                    items: <Widget>[
                      for (final String key in management)
                        _sectionRow(key, raw),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _sectionRow(String key, Map<String, dynamic> raw) {
    final ({Glyph glyph, String subtitle}) meta = switch (key) {
      'members' => (glyph: AppGlyphs.profiles, subtitle: '查看与管理活动报名成员'),
      'performance' => (glyph: AppGlyphs.certificate, subtitle: '查看与维护成员成绩'),
      'finish' => (glyph: AppGlyphs.requests, subtitle: '查看活动总结与提交材料'),
      'deleted' => (glyph: AppGlyphs.delete, subtitle: '查看活动移出或删除的成员'),
      _ => (glyph: AppGlyphs.info, subtitle: ''),
    };
    return AppOpenRow(
      title: _sectionTitle(key),
      subtitle: meta.subtitle,
      leading: AppIconBadge(icon: GlyphIcon(meta.glyph)),
      onTap: () => _openSection(key, raw),
    );
  }

  Future<void> _openSection(String key, Map<String, dynamic> raw) async {
    final bool pinned =
        key == 'members' || key == 'performance' || key == 'deleted';
    await showAppSheet<void>(
      context,
      builder: (BuildContext sheetContext) => AdminSectionSheet(
        title: _sectionTitle(key),
        pinned: pinned,
        child: _buildSection(key, raw),
      ),
    );
    if (mounted) await _load();
  }

  Widget _buildAuditCard() {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        12,
        AppSpacing.page,
        0,
      ),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const GlyphIcon(AppGlyphs.settings, size: 16),
                const SizedBox(width: 8),
                Text(
                  '审核操作',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                AppButton(
                  label: '审核活动',
                  height: 40,
                  loading: _auditing,
                  onPressed: _auditing ? null : _audit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String key, Map<String, dynamic> raw) {
    final int status = jsonInt(raw['status']);
    final bool history = jsonText(raw['historyFlag']) == '1';
    final String schoolId = adminSchoolId(ref);
    final String currentUserId = adminUserId(ref);
    final bool schoolAdmin = adminBool(raw['schoolAdministrator']);
    switch (key) {
      case 'basic':
        return AdminBasicInfoTab(raw: raw, embedded: true);
      case 'trajectory':
        return AdminTrajectoryTab(
          raw: raw,
          historyFlag: jsonText(raw['historyFlag']) == '1',
          embedded: true,
        );
      case 'members':
        return AdminMembersTab(
          volunteer: _volunteer,
          activityId: widget.activityId,
          status: status,
          historyFlag: history,
          schoolId: schoolId,
          currentUserId: currentUserId,
          schoolAdministrator: schoolAdmin,
          embedded: true,
        );
      case 'performance':
        return AdminPerformanceTab(
          activityId: widget.activityId,
          schoolId: schoolId,
          activityStatus: status,
          scoreFlag: jsonText(raw['scoreFlag']),
          historyFlag: history,
          onChanged: _load,
          embedded: true,
        );
      case 'finish':
        return AdminFinishReportTab(
          activityId: widget.activityId,
          embedded: true,
        );
      case 'deleted':
        return AdminDeletedMembersTab(
          activityId: widget.activityId,
          activityStatus: status,
          embedded: true,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _DetailAction {
  const _DetailAction({
    required this.glyph,
    required this.label,
    required this.subtitle,
    required this.onPressed,
    this.danger = false,
    this.primary = false,
  });

  final Glyph glyph;
  final String label;
  final String subtitle;
  final VoidCallback onPressed;
  final bool danger;
  final bool primary;
}
