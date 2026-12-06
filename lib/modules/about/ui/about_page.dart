import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/theme/app_appearance.dart';
import '../../../core/config/app_config.dart';
import '../../../core/ui/app_glyphs.dart';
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
import 'statement_page.dart';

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
                    leading: const AppIconBadge(
                      icon: GlyphIcon(AppGlyphs.sync),
                    ),
                    title: '自动刷新',
                    subtitle: '回到应用或页面时自动更新数据；关闭后仅手动刷新数据',
                    value: settings.autoRefresh,
                    onChanged: controller.setAutoRefresh,
                  ),
                  AppSegmentedTile<ManualRefreshMode>(
                    leading: const AppIconBadge(
                      icon: Icon(LucideIcons.pointer),
                    ),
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
            icon: const GlyphIcon(AppGlyphs.cloudDownload),
            tooltip: '下载进度',
            onPressed: () => showUpdateDialog(context),
          ),
        if (update.downloadPhase == DownloadPhase.ready)
          AppBarIconButton(
            icon: const Icon(LucideIcons.smartphone),
            tooltip: '安装更新',
            onPressed: () => showUpdateDialog(context),
          ),
      ],
      body: AppPageBody(
        controller: _controller,
        children: <Widget>[
          AppSection(
            title: '账号',
            icon: const Icon(LucideIcons.userCog),
            items: <Widget>[
              AppOpenRow(
                title: '账号与登录',
                subtitle: '管理账号与退出登录',
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.idCard),
                ),
                onTap: () => BaseNavigator.push(context, const AccountsPage()),
              ),
            ],
          ),
          AppSection(
            title: '设置',
            icon: const GlyphIcon(AppGlyphs.settings),
            items: <Widget>[
              AppOpenRow(
                title: '外观主题',
                subtitle:
                    '${appearance.themeMode.label}'
                    ' · ${appearance.useSystemColor && seeds.available ? '系统取色' : appearance.seed.label}'
                    ' · ${appearance.glass.label}',
                alwaysShowSubtitle: true,
                leading: AppIconBadge(
                  icon: const GlyphIcon(AppGlyphs.palette),
                ),
                onTap: () =>
                    BaseNavigator.push(context, const AppearancePage()),
              ),
              AppOptionsRow<DefaultEntry>(
                title: '启动入口',
                subtitle: '下次启动应用时生效',
                value: settings.defaultEntry,
                options: DefaultEntry.values,
                textBuilder: (DefaultEntry entry) => entry.label,
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.circlePlay),
                ),
                onChanged: ref.read(settingsProvider.notifier).setDefaultEntry,
              ),
              AppOpenRow(
                title: '刷新选项',
                subtitle: _refreshSubtitle(settings),
                alwaysShowSubtitle: true,
                leading: AppIconBadge(
                  icon: const GlyphIcon(AppGlyphs.sync),
                ),
                onTap: _openRefreshSheet,
              ),
              AppOptionsRow<ThirdPartyLinkMode>(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.openExternal),
                ),
                title: '打开第三方页面',
                subtitle: '第三方页面打开行为',
                options: ThirdPartyLinkMode.values,
                value: settings.thirdPartyLinkMode,
                textBuilder: (ThirdPartyLinkMode mode) => mode.label,
                onChanged: ref
                    .read(settingsProvider.notifier)
                    .setThirdPartyLinkMode,
              ),
            ],
          ),
          AppSection(
            title: '应用',
            icon: const GlyphIcon(AppGlyphs.dashboard),
            items: <Widget>[
              AppOpenRow(
                title: AppConfig.statementTitle,
                subtitle: '软件性质、责任限制与隐私说明',
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.fileText),
                ),
                onTap: () => BaseNavigator.push(context, const StatementPage()),
              ),
              // Hidden by default: the about page unlocks it, so it never
              // shows up on a fresh install.
              if (developerMode)
                AppOpenRow(
                  title: '开发者调试',
                  subtitle: '接口调试与运行日志',
                  leading: AppIconBadge(
                    icon: const Icon(LucideIcons.bug),
                  ),
                  onTap: () =>
                      BaseNavigator.push(context, const DebugHomePage()),
                ),
              AppOpenRow(
                title: '关于项目',
                subtitle: '版本信息、源码与问题反馈',
                leading: AppIconBadge(
                  icon: const GlyphIcon(AppGlyphs.info),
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
                onTap: () => BaseNavigator.push(context, const ProjectPage()),
              ),
            ],
          ),

          // The danger action sits last, out of the way of everyday rows.
          AppSection(
            title: '其他',
            icon: const GlyphIcon(AppGlyphs.more),
            items: <Widget>[
              AppOpenRow(
                title: '恢复默认设置',
                subtitle: '全部设置恢复出厂值，账号不受影响',
                danger: true,
                leading: AppIconBadge(
                  icon: const GlyphIcon(AppGlyphs.reset),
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
