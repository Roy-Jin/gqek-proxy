import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/theme/app_appearance.dart';
import '../../../core/config/app_config.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/scroll_registry.dart';
import '../../../core/ui/toast_service.dart';
import '../../auth/state/session_controller.dart';
import '../../debug/ui/debug_home_page.dart';
import '../../settings/state/settings_controller.dart';
import '../../settings/ui/appearance_page.dart';
import '../../update/domain/update_models.dart';
import '../../update/state/update_controller.dart';
import '../../update/ui/update_dialog.dart';
import '../state/debug_unlock_controller.dart';
import 'accounts_page.dart';
import 'project_page.dart';

class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});

  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    ScrollRegistry.attach('about', _controller);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    ScrollRegistry.detach('about', _controller);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() {
    return ref.read(sessionProvider.notifier).refreshCurrentUser();
  }

  Future<void> _openStatement() {
    return showFloatingDialog<void>(
      context: context,
      child: const _StatementDialog(),
    );
  }

  String _updateSubtitle(UpdateState update) {
    final String auto = update.settings.autoCheckEnabled ? '自动检查' : '手动检查';
    final String channel = update.settings.prereleaseEnabled ? '含预发布' : '仅正式版';
    final String proxy = update.settings.proxyEnabled ? '加速代理' : '直连下载';
    return '$auto · $channel · $proxy';
  }

  String _refreshSubtitle(SettingsState settings) {
    final String auto = settings.autoRefresh ? '自动刷新' : '仅手动';
    return '$auto · ${settings.manualRefreshMode.label}';
  }

  Future<void> _openRefreshSheet() {
    return showAppSheet<void>(
      context,
      builder: (BuildContext sheetContext) => Consumer(
        builder: (BuildContext context, WidgetRef sheetRef, Widget? _) {
          final SettingsState settings = sheetRef.watch(settingsProvider);
          final SettingsController controller = sheetRef.read(
            settingsProvider.notifier,
          );
          return AppSheetBody(
            title: '刷新选项',
            description: '自动刷新与手动刷新的触发方式',
            children: <Widget>[
              AppSection(
                items: <Widget>[
                  AppSwitchTile(
                    title: '自动刷新',
                    subtitle: '回到应用或页面时自动更新数据；关闭后仅手动刷新数据',
                    value: settings.autoRefresh,
                    onChanged: controller.setAutoRefresh,
                  ),
                  AppSegmentedTile<ManualRefreshMode>(
                    title: '手动刷新方式',
                    subtitle: '下拉刷新：在列表顶部下拉；按钮刷新：点击标题栏刷新按钮',
                    value: settings.manualRefreshMode,
                    segments: <(ManualRefreshMode, String)>[
                      for (final ManualRefreshMode mode
                          in ManualRefreshMode.values)
                        (mode, mode.label),
                    ],
                    onChanged: controller.setManualRefreshMode,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openUpdateSheet() {
    final WidgetRef ref = this.ref;
    return showAppSheet<void>(
      context,
      builder: (BuildContext sheetContext) => Consumer(
        builder: (BuildContext context, WidgetRef sheetRef, Widget? _) {
          final UpdateState update = sheetRef.watch(updateProvider);
          return AppSheetBody(
            title: '更新选项',
            description: update.currentVersion.isEmpty
                ? null
                : '当前版本 v${update.currentVersion}',
            actions: <Widget>[
              TonalButton(
                label: '立即检查',
                // Close the sheet first, then run the check in the shared
                // dialog so progress and the result are both visible.
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  maybeCheckForUpdates(context, ref, manual: true);
                },
              ),
            ],
            children: <Widget>[
              AppSection(
                items: <Widget>[
                  AppSwitchTile(
                    title: '启动时自动检查更新',
                    subtitle: '启动应用时静默检查并后台下载',
                    value: update.settings.autoCheckEnabled,
                    onChanged: (bool value) => sheetRef
                        .read(updateProvider.notifier)
                        .setAutoCheckEnabled(value),
                  ),
                  AppSwitchTile(
                    title: '检测预发布版本',
                    subtitle: '开启后将检查先行测试版本',
                    value: update.settings.prereleaseEnabled,
                    onChanged: (bool value) => sheetRef
                        .read(updateProvider.notifier)
                        .setPrereleaseEnabled(value),
                  ),
                  AppSwitchTile(
                    title: '下载走加速代理',
                    subtitle: '自动检测并选择可用线路，失败时自动切换',
                    value: update.settings.proxyEnabled,
                    onChanged: (bool value) => sheetRef
                        .read(updateProvider.notifier)
                        .setProxyEnabled(value),
                  ),
                  AppTile(
                    leading: const AppIconBadge(
                      icon: Icon(Icons.delete_sweep_outlined),
                    ),
                    title: '清理安装包',
                    subtitle: '删除已下载的更新安装包',
                    onTap: _clearUpdateDownloads,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _clearUpdateDownloads() async {
    if (ref.read(updateProvider).isBusy) {
      ToastService.error('请先取消正在进行的下载');
      return;
    }
    final bool confirmed = await showAppConfirm(
      context,
      title: '清理安装包',
      message: '将删除已下载的更新安装包，下次更新需要重新下载。',
      confirmText: '清理',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    final int removed = await ref
        .read(updateProvider.notifier)
        .clearDownloads();
    ToastService.success(
      removed > 0 ? '已清理 $removed 个安装包' : '没有可清理的安装包',
    );
  }

  Future<void> _resetSettings() async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '恢复全部默认设置',
      message: '将恢复主题外观、启动入口、更新与代理等全部默认设置。'
          '已保存的账号与当前登录状态不会受影响。',
      confirmText: '恢复',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    ref.read(appAppearanceProvider.notifier).reset();
    ref.read(settingsProvider.notifier).reset();
    ref.read(updateProvider.notifier).resetSettings();
    ToastService.success('已恢复全部默认设置');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final AppAppearance appearance = ref.watch(appAppearanceProvider);
    final SystemSeeds seeds =
        ref.watch(systemSeedsProvider).value ?? noSystemSeeds;
    final SettingsState settings = ref.watch(settingsProvider);
    final UpdateState update = ref.watch(updateProvider);
    final bool developerMode = ref.watch(debugUnlockedProvider);
    final bool hasUpdate = ref.watch(hasUpdateProvider);

    return AppPageScaffold(
      title: '关于',
      actions: <Widget>[
        if (update.downloadPhase == DownloadPhase.preparing ||
            update.downloadPhase == DownloadPhase.downloading)
          AppBarIconButton(
            icon: Icons.downloading_rounded,
            tooltip: '下载进度',
            onPressed: () => showUpdateDialog(context),
          ),
        if (update.downloadPhase == DownloadPhase.ready)
          AppBarIconButton(
            icon: Icons.install_mobile_rounded,
            tooltip: '安装更新',
            onPressed: () => showUpdateDialog(context),
          ),
      ],
      body: AppPageBody(
        controller: _controller,
        children: <Widget>[
          AppSection(
            title: '账号',
            items: <Widget>[
              AppOpenRow(
                title: '账号与登录',
                subtitle: '管理账号与退出登录',
                leading: AppIconBadge(icon: const Icon(Icons.badge_outlined)),
                page: const AccountsPage(),
              ),
            ],
          ),
          AppSection(
            title: '设置',
            items: <Widget>[
              AppOpenRow(
                title: '外观主题',
                subtitle:
                    '${appearance.themeMode.label}'
                    ' · ${appearance.useSystemColor && seeds.available ? '系统取色' : appearance.seed.label}'
                    ' · ${appearance.glass.label}',
                leading: AppIconBadge(
                  icon: const Icon(Icons.palette_outlined),
                ),
                page: const AppearancePage(),
              ),
              AppOptionsRow<DefaultEntry>(
                title: '启动入口',
                subtitle: '下次启动应用时生效',
                value: settings.defaultEntry,
                options: DefaultEntry.values,
                textBuilder: (DefaultEntry entry) => entry.label,
                leading: AppIconBadge(
                  icon: const Icon(Icons.play_circle_outline_rounded),
                ),
                onChanged: ref.read(settingsProvider.notifier).setDefaultEntry,
              ),
              AppOpenRow(
                title: '刷新选项',
                subtitle: _refreshSubtitle(settings),
                leading: AppIconBadge(
                  icon: const Icon(Icons.sync_rounded),
                ),
                onTap: _openRefreshSheet,
              ),
              AppOpenRow(
                title: '更新选项',
                subtitle: _updateSubtitle(update),
                leading: AppIconBadge(
                  icon: const Icon(Icons.system_update_alt_rounded),
                ),
                onTap: _openUpdateSheet,
              ),
            ],
          ),
          AppSection(
            title: '应用',
            items: <Widget>[
              AppOpenRow(
                title: AppConfig.statementTitle,
                subtitle: '仅供组织（团队）负责人内部使用',
                leading: AppIconBadge(
                  icon: const Icon(Icons.description_outlined),
                ),
                onTap: _openStatement,
              ),
              // Hidden by default: the about page unlocks it, so it never
              // shows up on a fresh install.
              if (developerMode)
                AppOpenRow(
                  title: '开发者调试',
                  subtitle: '接口调试与运行日志',
                  leading: AppIconBadge(
                    icon: const Icon(Icons.bug_report_outlined),
                  ),
                  page: const DebugHomePage(),
                ),
              AppOpenRow(
                title: '关于项目',
                subtitle: '版本信息、源码与问题反馈',
                leading: AppIconBadge(
                  icon: const Icon(Icons.info_outline_rounded),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: <Widget>[
                    if (hasUpdate)
                      AppPill(
                        label: '有新版本',
                        background: colors.errorContainer,
                        foreground: colors.onErrorContainer,
                      ),
                    GlyphIcon(
                      Glyphs.chevronForward,
                      size: 16,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                  ],
                ),
                page: const ProjectPage(),
              ),
            ],
          ),

          // The danger action sits last, out of the way of everyday rows.
          AppSection(
            title: '其他',
            items: <Widget>[
              AppOpenRow(
                title: '恢复默认设置',
                subtitle: '全部设置恢复出厂值，账号不受影响',
                danger: true,
                leading: AppIconBadge(
                  icon: const Icon(Icons.restore_rounded),
                ),
                onTap: _resetSettings,
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.section),
          Text(
            AppConfig.aboutSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.6,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatementDialog extends ConsumerStatefulWidget {
  const _StatementDialog();

  @override
  ConsumerState<_StatementDialog> createState() => _StatementDialogState();
}

class _StatementDialogState extends ConsumerState<_StatementDialog> {
  static const Duration _holdDuration = Duration(seconds: 5);
  static const Duration _clickSuppress = Duration(milliseconds: 800);

  Timer? _timer;
  DateTime? _suppressUntil;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPress() {
    if (ref.read(debugUnlockedProvider) || _timer != null) return;
    _suppressUntil = null;
    _timer = Timer(_holdDuration, _onHoldComplete);
  }

  void _cancelPress() {
    _timer?.cancel();
    _timer = null;
  }

  void _onHoldComplete() {
    _timer = null;
    if (!mounted) return;
    _suppressUntil = DateTime.now().add(_clickSuppress);
    ref.read(debugUnlockedProvider.notifier).unlock();
    Navigator.of(context).pop();
    ToastService.success('开发者调试已解锁！');
    BaseNavigator.push(context, const DebugHomePage());
  }

  void _confirm() {
    final DateTime? until = _suppressUntil;
    if (until != null && DateTime.now().isBefore(until)) {
      _suppressUntil = null;
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AlertDialog(
      title: AppConfig.statementTitle,
      actions: <Widget>[
        Listener(
          onPointerDown: (PointerDownEvent _) => _startPress(),
          onPointerUp: (PointerUpEvent _) => _cancelPress(),
          onPointerCancel: (PointerCancelEvent _) => _cancelPress(),
          child: TextButton(onPressed: _confirm, child: const Text('知道了')),
        ),
      ],
      child: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification notification) {
          if (notification is ScrollStartNotification) _cancelPress();
          return false;
        },
        child: SingleChildScrollView(
          child: Text(
            AppConfig.statementText,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.65,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
