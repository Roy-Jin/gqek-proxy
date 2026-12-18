import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/crypto/temp_key.dart';
import '../../../core/network/api_backend.dart';
import '../../../core/services/native_service.dart';
import '../../../core/services/oss_service.dart';
import '../../../core/state/refresh_policy.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/team_avatar.dart';
import '../../../core/ui/widgets/user_avatar.dart';
import '../../../core/utils/error_message.dart';
import '../../auth/domain/saved_account.dart';
import '../../auth/domain/school_option.dart';
import '../../auth/state/accounts_controller.dart';
import '../../auth/state/school_controller.dart';
import '../../auth/state/session_controller.dart';
import '../../auth/ui/login_page.dart';
import '../../settings/state/settings_controller.dart';
import '../data/about_api.dart';
import '../domain/org_info.dart';
import '../domain/team_info.dart';
import 'widgets/about_widgets.dart';

class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});

  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  static const String _teamsCache = 'about-teams';
  static const String _orgsCache = 'about-orgs';

  List<TeamInfo> _teams = const <TeamInfo>[];
  List<OrgInfo> _orgs = const <OrgInfo>[];
  String _avatarUrl = '';
  String _avatarOssId = '';
  Map<String, String> _savedAvatarUrls = const <String, String>{};
  String _savedAvatarKey = '';
  bool _teamLoading = true;
  bool _orgLoading = true;
  bool _refreshing = false;
  bool _loadingInFlight = false;
  DateTime? _lastLoadedAt;
  String _switchingId = '';
  String _switchError = '';
  String _tempKey = '';
  String _tempKeyExpiry = '';
  bool _loggingOut = false;
  Timer? _tempKeyTimer;

  @override
  void initState() {
    super.initState();
    // Paint the last known lists first; _load then replaces them atomically.
    _restoreCache();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _restoreCache() {
    _teams = _readCache(_teamsCache, TeamInfo.fromJson);
    _orgs = _readCache(_orgsCache, OrgInfo.fromJson);
    _teamLoading = _teams.isEmpty;
    _orgLoading = _orgs.isEmpty;
    _restoreAvatars();
  }

  /// Avatars come from the shared OSS URL cache, so cached ones paint at once.
  void _restoreAvatars() {
    final OssService oss = ref.read(ossServiceProvider);
    final String avatar = ref.read(sessionProvider).user?.avatar ?? '';
    final String cached = _isRemoteAvatar(avatar)
        ? avatar
        : oss.cachedUrl(avatar);
    _avatarOssId = cached.isEmpty ? '' : avatar;
    _avatarUrl = cached;
    final List<String> ids = <String>[
      for (final AccountSummary summary in ref.read(accountSummariesProvider))
        if (summary.avatar.isNotEmpty && !_isRemoteAvatar(summary.avatar))
          summary.avatar,
    ];
    final Map<String, String> byId = oss.cachedUrls(ids);
    _savedAvatarUrls = <String, String>{
      for (final AccountSummary summary in ref.read(accountSummariesProvider))
        if (byId[summary.avatar] != null) summary.key: byId[summary.avatar]!,
    };
  }

  List<T> _readCache<T>(
    String feature,
    T Function(Map<String, dynamic>) parse,
  ) {
    final String userId = ref.read(sessionProvider).cacheScope;
    final Object? items = ref
        .read(appStorageProvider)
        .readCache(userId, feature)?['items'];
    if (items is! List) return <T>[];
    return items
        .whereType<Map>()
        .map((Map item) => parse(item.cast<String, dynamic>()))
        .toList(growable: false);
  }

  void _writeCache(String feature, List<Object?> items) {
    final String userId = ref.read(sessionProvider).cacheScope;
    unawaited(
      ref.read(appStorageProvider).writeCache(
        userId,
        feature,
        <String, Object?>{'items': items},
      ),
    );
  }

  @override
  void dispose() {
    _tempKeyTimer?.cancel();
    super.dispose();
  }

  /// Atomic refresh: the current rows stay until both requests finish.
  /// [force] is false for automatic triggers, which reuse data fetched within
  /// [pageRefreshThrottle]. [silent] skips the progress state so an automatic
  /// refresh only rebuilds when the data changes.
  Future<void> _load({bool force = true, bool silent = false}) async {
    if (!mounted) return;
    if (_loadingInFlight) return;
    if (!force &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < pageRefreshThrottle) {
      return;
    }
    _loadingInFlight = true;
    if (mounted && !silent) setState(() => _refreshing = true);
    try {
      final bool admin = ref.read(sessionProvider).isAdmin;
      await Future.wait<void>(<Future<void>>[
        ref
            .read(sessionProvider.notifier)
            .refreshCurrentUser()
            .catchError((Object _) {}),
        if (!admin) _fetchTeams(),
        if (!admin) _fetchOrgs(),
      ]);
      await _fetchAvatar();
      await _fetchSavedAvatars();
      _lastLoadedAt = DateTime.now();
    } finally {
      _loadingInFlight = false;
      if (mounted && !silent) setState(() => _refreshing = false);
    }
  }

  Future<void> _fetchTeams() async {
    if (mounted && _teams.isEmpty) {
      setState(() => _teamLoading = true);
    }
    try {
      final List<TeamInfo> teams = await ref
          .read(aboutApiProvider)
          .fetchTeams();
      if (!mounted) return;
      // A silent refresh that returns the same teams skips the rebuild.
      if (_sameTeams(_teams, teams)) return;
      setState(() => _teams = teams);
      _writeCache(_teamsCache, <Object?>[
        for (final TeamInfo team in teams) team.toJson(),
      ]);
    } catch (error) {
      // Keep the previous teams on a failed refresh.
      debugPrint('fetchTeams failed: $error');
    } finally {
      if (mounted && _teamLoading) {
        setState(() => _teamLoading = false);
      }
    }
  }

  static bool _sameTeams(List<TeamInfo> current, List<TeamInfo> next) {
    if (current.length != next.length) return false;
    for (int index = 0; index < current.length; index++) {
      final TeamInfo a = current[index];
      final TeamInfo b = next[index];
      if (a.teamId != b.teamId ||
          a.teamName != b.teamName ||
          a.teamAvatar != b.teamAvatar ||
          a.memberFlag != b.memberFlag) {
        return false;
      }
    }
    return true;
  }

  Future<void> _fetchOrgs() async {
    final SessionState session = ref.read(sessionProvider);
    final String userId = session.user?.userId ?? '';
    final String schoolId = SchoolSelection.resolveSchoolId(
      session.user?.schoolId ?? '',
      ref.read(selectedSchoolProvider).schoolId,
    );
    if (userId.isEmpty) return;
    if (mounted && _orgs.isEmpty) {
      setState(() => _orgLoading = true);
    }
    try {
      final List<OrgInfo> orgs = await ref
          .read(aboutApiProvider)
          .fetchMyOrgs(userId: userId, schoolId: schoolId);
      if (!mounted) return;
      if (_sameOrgs(_orgs, orgs)) return;
      setState(() => _orgs = orgs);
      _writeCache(_orgsCache, <Object?>[
        for (final OrgInfo org in orgs) org.toJson(),
      ]);
    } catch (error) {
      // Keep the previous organisations on a failed refresh.
      debugPrint('fetchMyOrgs failed: $error');
    } finally {
      if (mounted && _orgLoading) {
        setState(() => _orgLoading = false);
      }
    }
  }

  static bool _sameOrgs(List<OrgInfo> current, List<OrgInfo> next) {
    if (current.length != next.length) return false;
    for (int index = 0; index < current.length; index++) {
      final OrgInfo a = current[index];
      final OrgInfo b = next[index];
      if (a.deptId != b.deptId ||
          a.deptName != b.deptName ||
          a.avatarUrl != b.avatarUrl ||
          a.identity != b.identity ||
          a.identityName != b.identityName) {
        return false;
      }
    }
    return true;
  }

  /// The profile avatar from `getInfo` is an OSS id; resolve it once per id.
  Future<void> _fetchAvatar() async {
    if (!mounted) return;
    final String avatar = ref.read(sessionProvider).user?.avatar ?? '';
    if (avatar == _avatarOssId) return;
    if (avatar.isEmpty) {
      setState(() {
        _avatarOssId = '';
        _avatarUrl = '';
      });
      return;
    }
    try {
      final String url = _isRemoteAvatar(avatar)
          ? avatar
          : await ref.read(ossServiceProvider).resolveUrl(avatar);
      if (!mounted) return;
      setState(() {
        _avatarOssId = avatar;
        _avatarUrl = url;
      });
    } catch (error) {
      // Keep the initial fallback when the lookup fails.
      debugPrint('avatar resolve failed: $error');
    }
  }

  static bool _isRemoteAvatar(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  /// Saved accounts keep OSS ids locally; resolve them per backend.
  Future<void> _fetchSavedAvatars() async {
    if (!mounted) return;
    final List<AccountSummary> summaries = ref
        .read(accountSummariesProvider)
        .where(
          (AccountSummary item) =>
              item.avatar.isNotEmpty && !_isRemoteAvatar(item.avatar),
        )
        .toList(growable: false);
    final String key = summaries
        .map((AccountSummary item) => '${item.key}:${item.avatar}')
        .join(',');
    if (key == _savedAvatarKey) return;
    if (summaries.isEmpty) {
      _savedAvatarKey = key;
      if (_savedAvatarUrls.isNotEmpty) {
        setState(() => _savedAvatarUrls = const <String, String>{});
      }
      return;
    }
    try {
      final Map<String, String> next = <String, String>{};
      for (final AccountSummary summary in summaries) {
        final SavedAccount? account = ref
            .read(accountsProvider.notifier)
            .findByKey(summary.key);
        final Map<String, String> urls = await ref
            .read(ossServiceProvider)
            .resolveUrls(
              <String>[summary.avatar],
              token: account?.token,
              baseUrl: AppConfig.baseUrlFor(summary.backend),
            );
        final String url = urls[summary.avatar] ?? '';
        if (url.isNotEmpty) next[summary.key] = url;
      }
      if (!mounted) return;
      setState(() {
        _savedAvatarKey = key;
        _savedAvatarUrls = next;
      });
    } catch (error) {
      // Keep the initials when the lookup fails.
      debugPrint('saved avatar resolve failed: $error');
    }
  }

  String _summaryAvatarUrl(AccountSummary summary) {
    if (_isRemoteAvatar(summary.avatar)) return summary.avatar;
    return _savedAvatarUrls[summary.key] ?? '';
  }

  Future<void> _switchTo(AccountSummary summary) async {
    final SessionState session = ref.read(sessionProvider);
    final String currentKey =
        '${session.backend.id}:${session.user?.userId ?? ''}';
    if (summary.key == currentKey || _switchingId.isNotEmpty) return;

    final SavedAccount? account = ref
        .read(accountsProvider.notifier)
        .findByKey(summary.key);
    if (account == null) {
      setState(() => _switchError = '这个账号的登录态已丢失，请重新登录一次');
      return;
    }

    setState(() {
      _switchingId = summary.key;
      _switchError = '';
    });
    try {
      await ref.read(sessionProvider.notifier).switchAccount(account);
      if (!mounted) return;
      Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      ToastService.success(
        '已切换到 ${summary.userName}（${summary.nickName}）',
      );
    } on NoMembershipException {
      if (!mounted) return;
      await showAppNotice(
        context,
        title: '无法切换账号',
        message: kNoMembershipMessage,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _switchError = '账号切换失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _switchingId = '');
    }
  }

  Future<void> _removeAccount(AccountSummary summary) async {
    final SessionState session = ref.read(sessionProvider);
    final String currentKey =
        '${session.backend.id}:${session.user?.userId ?? ''}';
    final bool removingCurrent = summary.key == currentKey;
    final bool confirmed = await showAppConfirm(
      context,
      title: '移除账号',
      message: removingCurrent
          ? '将删除当前账号的本地登录状态并退出，之后使用该账号需要重新登录。'
          : '将删除本地保存的登录状态，之后使用该账号需要重新登录。',
      confirmText: '移除',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    ref
        .read(accountsProvider.notifier)
        .forget(summary.userId, summary.backend);

    if (!removingCurrent) {
      ToastService.success('已移除保存的账号');
      return;
    }

    // 移除的是当前账号：优先自动登录第一个已保存账号，否则退回登录页。
    final List<SavedAccount> remaining = ref.read(accountsProvider);
    if (remaining.isNotEmpty) {
      final SavedAccount first = remaining.first;
      setState(() {
        _switchingId = first.key;
        _switchError = '';
      });
      try {
        await ref.read(sessionProvider.notifier).switchAccount(first);
        if (!mounted) return;
        Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
        ToastService.success(
          '已切换到 ${first.user.userName}（${first.user.nickName}）',
        );
      } catch (_) {
        // 第一个账号登录态失效或已无资格时，退回登录页。
        if (!mounted) return;
        ref.read(sessionProvider.notifier).clear();
        if (mounted) {
          Navigator.of(context)
              .popUntil((Route<dynamic> route) => route.isFirst);
        }
      } finally {
        if (mounted) setState(() => _switchingId = '');
      }
    } else {
      ref.read(sessionProvider.notifier).clear();
      ToastService.success('已移除保存的账号');
      if (mounted) {
        Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      }
    }
  }

  void _addAccount() {
    setState(() => _switchError = '');
    // Pushed above the shell so the current account keeps its session while
    // the new one is entered.
    BaseNavigator.push<void>(context, const LoginPage(adding: true));
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    final bool confirmed = await showAppConfirm(
      context,
      title: '退出登录',
      message: '清除当前登录态后，使用该账号登录的所有密钥也会一并退出，且需要重新登录才能继续使用。',
      confirmText: '退出',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _loggingOut = true);
    try {
      await ref.read(sessionProvider.notifier).logout();
      ToastService.success('已安全退出登录');
      if (mounted) {
        Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
      }
    } catch (error) {
      ToastService.error('退出失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Future<void> _createTempKey() async {
    final SessionState session = ref.read(sessionProvider);
    if (session.isAdmin) {
      ToastService.error('后台账号暂不支持生成临时密钥');
      return;
    }
    if (session.loginMethod != 'account' || session.token.isEmpty) {
      ToastService.error('仅账号密码登录的账号可生成临时密钥');
      return;
    }
    final TempKeyInfo info = TempKey.create(session.token);
    _startTempKeyCountdown(info.expiresAt);
    setState(() {
      _tempKey = info.key;
      _tempKeyExpiry = _formatExpiry(info.expiresAt);
    });
    try {
      final bool shared = await NativeService.shareText(
        info.key,
        title: '分享临时密钥',
      );
      if (!shared) {
        ToastService.success('临时密钥已复制，有效期至 $_tempKeyExpiry');
      }
    } catch (_) {
      ToastService.error('分享失败，请手动复制下方密钥');
    }
  }

  void _startTempKeyCountdown(int expiresAtMs) {
    _tempKeyTimer?.cancel();
    final Duration remaining = DateTime.fromMillisecondsSinceEpoch(
      expiresAtMs,
    ).difference(DateTime.now());
    if (remaining.isNegative) return;
    _tempKeyTimer = Timer(remaining, () {
      if (!mounted) return;
      setState(() {
        _tempKey = '';
        _tempKeyExpiry = '';
      });
      ToastService.info('临时密钥已过期');
    });
  }

  static String _formatExpiry(int milliseconds) {
    final DateTime time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
  }

  static String _firstNonEmpty(List<String> candidates) {
    for (final String value in candidates) {
      if (value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final SessionState session = ref.watch(sessionProvider);
    final List<AccountSummary> saved = ref.watch(accountSummariesProvider);
    final String currentKey =
        '${session.backend.id}:${session.user?.userId ?? ''}';

    final String userName = _firstNonEmpty(<String>[
      session.user?.userName ?? '',
      '未提供',
    ]);
    final String nickName = _firstNonEmpty(<String>[
      session.user?.nickName ?? '',
      session.user?.userName ?? '',
      '未提供',
    ]);
    final String userId = _firstNonEmpty(<String>[
      session.user?.userId ?? '',
      '未提供',
    ]);
    final String schoolLabel = _firstNonEmpty(<String>[
      session.user?.schoolName ?? '',
      '未提供',
    ]);
    final bool canCreateTempKey =
        session.loginMethod == 'account' && !session.isAdmin;
    final String loginMethodLabel = session.isAdmin
        ? '后台'
        : session.loginMethod == 'account'
        ? '密码登录'
        : '密钥登录';
    final bool autoRefresh = ref.watch(
      settingsProvider.select((SettingsState value) => value.autoRefresh),
    );
    final bool pullRefresh = ref.watch(
      settingsProvider.select(
        (SettingsState value) =>
            value.manualRefreshMode == ManualRefreshMode.pull,
      ),
    );

    return PageAutoRefresh(
      enabled: autoRefresh,
      onRefresh: (bool force) => _load(force: force, silent: true),
      child: AppSubpageScaffold(
        title: '账号与登录',
        actions: <Widget>[
          if (!pullRefresh)
            AppBarIconButton(
              icon: const GlyphIcon(AppGlyphs.refresh),
              tooltip: '刷新',
              onPressed: () => _load(),
            ),
        ],
        body: Stack(
          children: <Widget>[
            AppPageBody(
              onRefresh: pullRefresh ? () => _load() : null,
              children: <Widget>[
                AppSection(
                  title: '当前账号',
                  icon: GlyphIcon(AppGlyphs.account),
                  items: <Widget>[
                    AccountIdentityCard(
                      userName: nickName,
                      accountLabel: userName,
                      userIdLabel: userId,
                      schoolLabel: schoolLabel,
                      avatarUrl: _avatarUrl,
                      avatarName: nickName,
                      // Only the login method stays on the card.
                      nameTrailing: session.loginMethod.isEmpty && !session.isAdmin
                          ? null
                          : AppPill(
                              label: loginMethodLabel,
                              background: session.isAdmin
                                  ? colors.tertiaryContainer
                                  : colors.secondaryContainer,
                              foreground: session.isAdmin
                                  ? colors.onTertiaryContainer
                                  : colors.onSecondaryContainer,
                            ),
                    ),
                  ],
                ),
                if (!_teamLoading && _teams.isNotEmpty)
                  AppSection(
                    title: '我的团队',
                    icon: const Icon(LucideIcons.users),
                    trailing: Text(
                      '共 ${_teams.length} 个',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    items: <Widget>[
                      for (final TeamInfo team in _teams)
                        AppListRow(
                          leading: TeamAvatar(
                            avatarUrl: team.teamAvatar,
                            teamName: team.teamName,
                            size: 38,
                          ),
                          title: team.teamName.isEmpty
                              ? '未命名团队'
                              : team.teamName,
                          subtitle: 'ID：${team.teamId}',
                          alwaysShowSubtitle: true,
                          trailing: AppPill(
                            label: team.memberFlag == 1 ? '队长' : '队员',
                            background: team.memberFlag == 1
                                ? colors.primaryContainer
                                : colors.tertiaryContainer,
                            foreground: team.memberFlag == 1
                                ? colors.onPrimaryContainer
                                : colors.onTertiaryContainer,
                          ),
                        ),
                    ],
                  ),
                if (!_orgLoading && _orgs.isNotEmpty)
                  AppSection(
                    title: '我的组织',
                    icon: const Icon(LucideIcons.building2),
                    trailing: Text(
                      '共 ${_orgs.length} 个',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    items: <Widget>[
                      for (final OrgInfo org in _orgs)
                        AppListRow(
                          leading: TeamAvatar(
                            avatarUrl: org.avatarUrl,
                            teamName: org.deptName,
                            size: 38,
                          ),
                          title: org.deptName.isEmpty ? '未命名组织' : org.deptName,
                          subtitle: 'ID：${org.deptId}',
                          alwaysShowSubtitle: true,
                          trailing: org.identityName.isEmpty
                              ? null
                              : AppPill(
                                  label: org.identityName,
                                  background: org.identity == 2
                                      ? colors.primaryContainer
                                      : colors.tertiaryContainer,
                                  foreground: org.identity == 2
                                      ? colors.onPrimaryContainer
                                      : colors.onTertiaryContainer,
                                ),
                        ),
                    ],
                  ),
                if (saved.isNotEmpty)
                  AppSection(
                    title: '已保存的账号',
                    icon: const GlyphIcon(AppGlyphs.account),
                    trailing: Text(
                      '共 ${saved.length} 个',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    items: <Widget>[
                      for (final AccountSummary summary in saved)
                        _AccountTile(
                          summary: summary,
                          avatarUrl: _summaryAvatarUrl(summary),
                          isCurrent: summary.key == currentKey,
                          switching: _switchingId == summary.key,
                          switchingAny: _switchingId.isNotEmpty,
                          onTap: () => _switchTo(summary),
                          onRemove: () => _removeAccount(summary),
                        ),
                    ],
                  )
                else ...<Widget>[
                  const AppSectionTitle(
                    title: '已保存的账号',
                    icon: GlyphIcon(AppGlyphs.account),
                  ),
                  const AppStateView(
                    icon: Icon(LucideIcons.users),
                    title: '暂无已保存的账号',
                    description: '登录其他账号后，可在这里一键切换',
                  ),
                ],
                if (_switchError.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: Row(
                      children: <Widget>[
                        GlyphIcon(
                          AppGlyphs.error,
                          size: 16,
                          color: colors.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _switchError,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                AppSection(
                  title: '账号操作',
                  icon: const Icon(LucideIcons.userCog),
                  items: <Widget>[
                    AppListRow(
                      title: '添加账号',
                      subtitle: '添加和管理新的账号',
                      leading: AppIconBadge(
                        icon: const Icon(LucideIcons.userPlus),
                      ),
                      trailing: const _Chevron(),
                      onTap: _addAccount,
                    ),
                    AppListRow(
                      title: _loggingOut ? '正在退出…' : '退出登录',
                      subtitle: '清除当前账号的登录态',
                      danger: true,
                      leading: AppIconBadge(
                        icon: const Icon(LucideIcons.logOut),
                      ),
                      onTap: _loggingOut ? null : _logout,
                    ),
                  ],
                ),
                if (canCreateTempKey)
                  AppSection(
                    title: '临时密钥',
                    icon: const GlyphIcon(AppGlyphs.key),
                    items: <Widget>[
                      AppSectionRow(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.card),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              TonalButton(
                                label: '生成临时密钥',
                                onPressed: _createTempKey,
                              ),
                              if (_tempKey.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: SurfaceLevel.inset.colorOf(colors),
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.sm,
                                    ),
                                  ),
                                  child: SelectableText(
                                    _tempKey,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.5,
                                      fontFamily: 'monospace',
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: <Widget>[
                                    GlyphIcon(
                                      AppGlyphs.clock,
                                      size: 14,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        '有效期至 $_tempKeyExpiry',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (_refreshing)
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
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) {
    return GlyphIcon(
      Glyphs.chevronForward,
      size: 16,
      color: ColorScheme.of(context).onSurfaceVariant.withValues(alpha: 0.5),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.summary,
    required this.avatarUrl,
    required this.isCurrent,
    required this.switching,
    required this.switchingAny,
    required this.onTap,
    required this.onRemove,
  });

  final AccountSummary summary;
  final String avatarUrl;
  final bool isCurrent;
  final bool switching;
  final bool switchingAny;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String name = summary.userName.trim().isEmpty
        ? '未提供'
        : summary.userName.trim();
    final String id = summary.userId.trim().isEmpty
        ? '未提供'
        : summary.userId.trim();

    return ContextMenuRegion(
      menuItems: switchingAny
          ? null
          : <PopupMenuItem>[
              PopupMenuItem(
                glyph: AppGlyphs.delete,
                label: '移除账号',
                danger: true,
                onPressed: onRemove,
              ),
            ],
      child: AppListRow(
        onTap: switchingAny ? null : (isCurrent ? () {} : onTap),
        leading: UserAvatar(
          url: avatarUrl,
          name: summary.nickName.isEmpty ? summary.userName : summary.nickName,
          size: 40,
        ),
        title: name,
        subtitle: 'ID：$id',
        alwaysShowSubtitle: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: <Widget>[
            if (summary.backend == ApiBackend.admin)
              AppPill(
                label: '后台',
                background: colors.tertiaryContainer,
                foreground: colors.onTertiaryContainer,
              ),
            if (isCurrent)
              AppPill(
                label: '当前',
                background: colors.primaryContainer,
                foreground: colors.onPrimaryContainer,
              )
            else if (switching)
              const ActivityIndicator(size: 18),
          ],
        ),
      ),
    );
  }
}
