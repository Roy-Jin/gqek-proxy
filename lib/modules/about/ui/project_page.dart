import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/services/cache_service.dart';
import '../../../core/services/native_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/user_avatar.dart';
import '../../../core/utils/error_message.dart';
import '../../debug/ui/debug_home_page.dart';
import '../../settings/state/settings_controller.dart';
import '../../update/domain/update_models.dart';
import '../../update/state/update_controller.dart';
import '../../update/ui/changelog_page.dart';
import '../../update/ui/update_dialog.dart';
import '../state/debug_unlock_controller.dart';

class ProjectPage extends ConsumerStatefulWidget {
  const ProjectPage({super.key});

  @override
  ConsumerState<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends ConsumerState<ProjectPage> {
  static const List<String> _techStack = <String>[
    'Flutter',
    'Dart',
    'Riverpod',
    'prism_ui',
    'Material 3',
  ];

  static const List<_Contributor> _contributors = <_Contributor>[
    _Contributor(
      role: '辅助开发',
      name: '小鱼',
      handle: '@deepseek-harness',
      avatarUrl: 'assets/images/contributors/dsh.webp',
      url: 'https://space.bilibili.com/3546980789782529',
    ),
    _Contributor(login: 'kai880716-maker', role: '软件测试'),
  ];

  String _fallbackVersion = '';
  int _cacheBytes = -1;
  bool _sharing = false;

  static const int _developerTapTarget = 10;
  static const Duration _developerTapTimeout = Duration(seconds: 2);
  static const Duration _cacheRefreshInterval = Duration(seconds: 5);
  int _logoTaps = 0;
  Timer? _logoTapTimer;
  Timer? _cacheTimer;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    unawaited(_loadCacheSize());
    _cacheTimer = Timer.periodic(
      _cacheRefreshInterval,
      (_) => _loadCacheSize(),
    );
  }

  @override
  void dispose() {
    _logoTapTimer?.cancel();
    _cacheTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final String version = await NativeService.appVersion();
    if (!mounted) return;
    setState(() => _fallbackVersion = version);
  }

  /// The cache grows while the page is open (images, file copies), so the size
  /// is polled and only repaints when it actually changed.
  Future<void> _loadCacheSize() async {
    final int bytes =
        await CacheService.size() + ref.read(appStorageProvider).cacheSize();
    if (!mounted || bytes == _cacheBytes) return;
    setState(() => _cacheBytes = bytes);
  }

  Future<void> _clearCache() async {
    final bool confirmed = await showAppConfirm(
      context,
      title: '清理缓存',
      message: '将删除已缓存的图片、临时文件和页面列表缓存，不会影响账号、设置和表单数据。',
      confirmText: '清理',
    );
    if (!confirmed || !mounted) return;
    final int appCacheBytes = ref.read(appStorageProvider).cacheSize();
    final int freed = await CacheService.clear();
    await ref.read(appStorageProvider).clearAllCaches();
    if (!mounted) return;
    setState(() => _cacheBytes = 0);
    final int total = freed + appCacheBytes;
    ToastService.success(
      total > 0 ? '已清理 ${CacheService.formatSize(total)} 缓存' : '没有可清理的缓存',
    );
  }

  /// Shares the newest download link through the system share sheet; the
  /// update controller applies the prerelease and proxy-acceleration settings.
  /// A floating progress dialog mirrors the update check while the link is
  /// resolved.
  Future<void> _shareApp() async {
    if (_sharing) return;
    _sharing = true;
    final ColorScheme colors = ColorScheme.of(context);
    bool loadingOpen = true;
    unawaited(
      showFloatingDialog<void>(
        context: context,
        dismissible: false,
        child: AlertDialog(
          title: '分享本软件',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ActivityIndicator(size: 18, color: colors.primary),
                const SizedBox(width: 10),
                Text(
                  '正在获取分享链接...',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ).whenComplete(() => loadingOpen = false),
    );
    try {
      final String url = await ref.read(updateProvider.notifier).shareLink();
      final bool shared = await NativeService.shareText(
        url,
        title: '分享本软件',
      );
      if (loadingOpen && mounted) Navigator.of(context).pop();
      if (!shared) ToastService.success('下载链接已复制');
    } catch (error) {
      if (loadingOpen && mounted) Navigator.of(context).pop();
      ToastService.error(errorMessage(error));
    } finally {
      _sharing = false;
    }
  }

  void _handleLogoTap() {
    if (ref.read(debugUnlockedProvider)) {
      BaseNavigator.push(context, const DebugHomePage());
      return;
    }
    _logoTapTimer?.cancel();
    _logoTaps++;
    if (_logoTaps >= _developerTapTarget) {
      _logoTaps = 0;
      ref.read(debugUnlockedProvider.notifier).unlock();
      ToastService.success('开发者调试已解锁！');
      BaseNavigator.push(context, const DebugHomePage());
      return;
    }
    _logoTapTimer = Timer(_developerTapTimeout, () => _logoTaps = 0);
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

  Future<void> _openExternal(String url) async {
    final bool opened = await NativeService.openExternal(
      url,
      useSystemBrowser:
          ref.read(settingsProvider).thirdPartyLinkMode ==
          ThirdPartyLinkMode.systemBrowser,
    );
    if (!opened && mounted) ToastService.error('无法打开链接');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final UpdateState updateState = ref.watch(updateProvider);
    final GitHubProfile? developer = ref
        .watch(githubProfileProvider(AppConfig.updateRepoOwner))
        .value;
    final List<GitHubProfile?> contributorProfiles = <GitHubProfile?>[
      for (final _Contributor contributor in _contributors)
        contributor.login.isEmpty
            ? null
            : ref.watch(githubProfileProvider(contributor.login)).value,
    ];
    final String version = updateState.currentVersion.isEmpty
        ? _fallbackVersion
        : updateState.currentVersion;

    return AppSubpageScaffold(
      title: '关于项目',
      actions: <Widget>[
        AppBarIconButton(
          icon: const Icon(LucideIcons.share2),
          tooltip: '分享本软件',
          onPressed: _shareApp,
        ),
      ],
      body: AppPageBody(
        // The hero card starts under the floating bar, and the last card clears
        // the system gesture inset, so nothing runs into the safe area.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page + safe.left,
          context.appBarInset + 8,
          AppSpacing.page + safe.right,
          24 + safe.bottom,
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _handleLogoTap,
                  child: _AppMark(),
                ),
                const SizedBox(height: 14),
                Text(
                  AppConfig.appName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    AppPill(
                      label: version.isEmpty ? '开发环境' : 'v$version',
                      background: version.isEmpty
                          ? colors.secondaryContainer
                          : colors.successContainer,
                      foreground: version.isEmpty
                          ? colors.onSecondaryContainer
                          : colors.onSuccessContainer,
                    ),
                    AppPill(
                      label: 'GPL-3.0',
                      background: colors.surfaceContainerHigh,
                      foreground: colors.onSurfaceVariant,
                    ),
                    if (updateState.hasUpdate)
                      GestureDetector(
                        onTap: () =>
                            maybeCheckForUpdates(context, ref, manual: true),
                        child: AppPill(
                          label: '有新版本',
                          background: colors.errorContainer,
                          foreground: colors.onErrorContainer,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  AppConfig.aboutDescription,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.65,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                TonalButton(
                  label: '检查更新',
                  onPressed: () =>
                      maybeCheckForUpdates(context, ref, manual: true),
                ),
              ],
            ),
          ),

          AppSection(
            title: '更新',
            icon: const GlyphIcon(AppGlyphs.autoCheckUpdate),
            items: <Widget>[
              AppSwitchTile(
                leading: const AppIconBadge(
                  icon: Icon(LucideIcons.rocket),
                ),
                title: '自动检查更新',
                subtitle: '启动应用或回到前台时静默检查并后台下载',
                value: updateState.settings.autoCheckEnabled,
                onChanged: ref
                    .read(updateProvider.notifier)
                    .setAutoCheckEnabled,
              ),
              AppSwitchTile(
                leading: const AppIconBadge(
                  icon: Icon(LucideIcons.flaskConical),
                ),
                title: '检测预发布版本',
                subtitle: '开启后将检查先行测试版本',
                value: updateState.settings.prereleaseEnabled,
                onChanged: ref
                    .read(updateProvider.notifier)
                    .setPrereleaseEnabled,
              ),
              AppSwitchTile(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.speed),
                ),
                title: '下载走加速代理',
                subtitle: '自动检测并选择可用线路，失败时自动切换',
                value: updateState.settings.proxyEnabled,
                onChanged: ref.read(updateProvider.notifier).setProxyEnabled,
              ),
            ],
          ),

          AppSection(
            title: '存储',
            icon: const GlyphIcon(AppGlyphs.memory),
            items: <Widget>[
              AppTile(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.clearAll),
                ),
                title: '清理安装包',
                subtitle: '删除已下载的更新安装包',
                onTap: _clearUpdateDownloads,
              ),
              AppTile(
                leading: const AppIconBadge(
                  icon: GlyphIcon(AppGlyphs.broom),
                ),
                title: '清理缓存',
                subtitle: _cacheBytes < 0
                    ? '清除图片等临时文件，不影响账号与设置'
                    : _cacheBytes == 0
                    ? '没有可清理的缓存'
                    : '当前缓存 ${CacheService.formatSize(_cacheBytes)}，点击清理',
                alwaysShowSubtitle: true,
                onTap: _clearCache,
              ),
            ],
          ),

          AppSection(
            title: '开发者&贡献者',
            icon: const Icon(LucideIcons.users),
            items: <Widget>[
              AppSectionRow(
                child: _DeveloperRow(
                  profile: developer,
                  role: '软件开发',
                  onOpen: _openExternal,
                ),
              ),
              for (int index = 0; index < _contributors.length; index++)
                AppSectionRow(
                  child: _DeveloperRow(
                    profile: contributorProfiles[index],
                    role: _contributors[index].role,
                    name: _contributors[index].name,
                    handle: _contributors[index].handle,
                    avatarUrl: _contributors[index].avatarUrl,
                    url: _contributors[index].url,
                    onOpen: _openExternal,
                  ),
                ),
            ],
          ),

          AppSection(
            title: '技术栈',
            icon: const GlyphIcon(AppGlyphs.layers),
            items: <Widget>[
              AppSectionRow(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final String tag in _techStack)
                        AppPill(
                          label: tag,
                          background: colors.surfaceContainerHigh,
                          foreground: colors.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          AppSection(
            title: '更多',
            icon: const GlyphIcon(AppGlyphs.link),
            items: <Widget>[
              AppOpenRow(
                title: '项目源码',
                subtitle: '查看源码、提交记录与版本发布',
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.folderOpen),
                ),
                trailing: GlyphIcon(
                  AppGlyphs.openExternal,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => _openExternal(AppConfig.repoUrl),
              ),
              AppOpenRow(
                title: '更新日志',
                subtitle: '查看历史版本与更新说明',
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.history),
                ),
                onTap: () => BaseNavigator.push(context, const ChangelogPage()),
              ),
              AppOpenRow(
                title: '问题反馈',
                subtitle: '在 GitHub 提交 Issues',
                leading: AppIconBadge(
                  icon: const Icon(LucideIcons.messageCircle),
                ),
                trailing: GlyphIcon(
                  AppGlyphs.openExternal,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => _openExternal('${AppConfig.repoUrl}/issues'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The app mark: a soft gradient tile with the platform character.
class _AppMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      width: 76,
      height: 76,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            colors.primary,
            colors.tertiary.withValues(alpha: 0.92),
          ],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Text(
        AppConfig.logoText,
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          color: colors.onPrimary,
        ),
      ),
    );
  }
}

class _Contributor {
  const _Contributor({
    this.login = '',
    required this.role,
    this.name,
    this.handle,
    this.avatarUrl,
    this.url,
  });

  /// GitHub login; empty for custom entries.
  final String login;
  final String role;

  /// Custom fields used when the contributor is not looked up on GitHub.
  final String? name;
  final String? handle;
  final String? avatarUrl;
  final String? url;
}

class _DeveloperRow extends StatelessWidget {
  const _DeveloperRow({
    required this.role,
    required this.onOpen,
    this.profile,
    this.name,
    this.handle,
    this.avatarUrl,
    this.url,
  });

  final String role;
  final ValueChanged<String> onOpen;

  /// Null while loading or when the GitHub request failed.
  final GitHubProfile? profile;

  /// Optional overrides for contributors that are not GitHub accounts.
  final String? name;
  final String? handle;
  final String? avatarUrl;
  final String? url;

  void _open() {
    final String? customUrl = url;
    if (customUrl != null && customUrl.isNotEmpty) {
      onOpen(customUrl);
      return;
    }
    onOpen(
      profile?.htmlUrl.isNotEmpty == true
          ? profile!.htmlUrl
          : AppConfig.ownerProfileUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String login = profile?.login.isNotEmpty == true
        ? profile!.login
        : AppConfig.updateRepoOwner;
    final String displayName = name ?? profile?.displayName ?? login;
    final String displayHandle = handle ?? '@$login';
    final bool showHandle = handle != null
        ? handle!.isNotEmpty
        : login.toLowerCase() != displayName.toLowerCase();
    final String avatar = avatarUrl ?? profile?.avatarUrl ?? '';
    final String bio = profile?.bio.trim() ?? '';
    final bool isCustom = url != null && url!.isNotEmpty;
    final String meta = isCustom
        ? role
        : profile == null
        ? '$role · 点击打开 GitHub 主页'
        : '$role · ${profile!.publicRepos} 仓库 · ${profile!.followers} 关注者';
    final ItemPosition? position = ItemPositionProvider.of(context)?.position;

    return PressSurface(
      fill: const Color(0x00000000),
      shape: RoundedSuperellipseBorder(
        borderRadius: listItemRadiusOf(position),
      ),
      onPressed: _open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: <Widget>[
            UserAvatar(
              url: avatar,
              name: displayName,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (showHandle) ...<Widget>[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            displayHandle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (bio.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      bio,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GlyphIcon(
              AppGlyphs.openExternal,
              size: 16,
              color: colors.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
