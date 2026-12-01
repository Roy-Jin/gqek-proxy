import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';
import '../../../core/crypto/temp_key.dart';
import '../../../core/services/native_service.dart';
import '../../../core/state/refresh_policy.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/page_auto_refresh.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/error_message.dart';
import '../../auth/domain/saved_account.dart';
import '../../auth/state/accounts_controller.dart';
import '../../auth/state/session_controller.dart';
import '../../settings/state/settings_controller.dart';
import '../data/about_api.dart';
import '../domain/team_info.dart';
import 'widgets/about_widgets.dart';

class AccountsPage extends ConsumerStatefulWidget {
  const AccountsPage({super.key});

  @override
  ConsumerState<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<AccountsPage> {
  TeamInfo? _team;
  bool _teamLoading = true;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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
    if (_loadingInFlight) return;
    if (!force &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < pageRefreshThrottle) {
      return;
    }
    _loadingInFlight = true;
    if (mounted && !silent) setState(() => _refreshing = true);
    try {
      await Future.wait<void>(<Future<void>>[
        ref
            .read(sessionProvider.notifier)
            .refreshCurrentUser()
            .catchError((Object _) {}),
        _fetchTeam(),
      ]);
      _lastLoadedAt = DateTime.now();
    } finally {
      _loadingInFlight = false;
      if (mounted && !silent) setState(() => _refreshing = false);
    }
  }

  Future<void> _fetchTeam() async {
    if (mounted && _team == null) {
      setState(() => _teamLoading = true);
    }
    try {
      final TeamInfo? team = await ref.read(aboutApiProvider).fetchTeam();
      if (!mounted) return;
      // A silent refresh that returns the same team skips the rebuild.
      if (_sameTeam(_team, team)) return;
      setState(() => _team = team);
    } catch (error) {
      // Keep the previous team on a failed refresh.
      debugPrint('fetchTeam failed: $error');
    } finally {
      if (mounted && _teamLoading) {
        setState(() => _teamLoading = false);
      }
    }
  }

  static bool _sameTeam(TeamInfo? current, TeamInfo? next) {
    if (current == null || next == null) return identical(current, next);
    return current.teamId == next.teamId &&
        current.teamName == next.teamName &&
        current.teamAvatar == next.teamAvatar &&
        current.memberFlag == next.memberFlag;
  }

  Future<void> _switchTo(AccountSummary summary) async {
    final String currentId = ref.read(sessionProvider).user?.userId ?? '';
    if (summary.userId == currentId || _switchingId.isNotEmpty) return;

    final SavedAccount? account = ref
        .read(accountsProvider.notifier)
        .findByUserId(summary.userId);
    if (account == null) {
      setState(() => _switchError = '这个账号的登录态已丢失，请重新登录一次');
      return;
    }

    setState(() {
      _switchingId = summary.userId;
      _switchError = '';
    });
    try {
      await ref.read(sessionProvider.notifier).switchAccount(account);
      if (!mounted) return;
      Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
      ToastService.success('已切换到 ${summary.userName}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _switchError = '账号切换失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _switchingId = '');
    }
  }

  void _removeAccount(String userId) {
    final String currentId = ref.read(sessionProvider).user?.userId ?? '';
    if (userId == currentId) {
      ToastService.error('不能移除当前登录账号');
      return;
    }
    ref.read(accountsProvider.notifier).forget(userId);
    ToastService.success('已移除保存的账号');
  }

  void _addAccount() {
    setState(() => _switchError = '');
    ref.read(sessionProvider.notifier).beginAddAccount();
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    final bool confirmed = await showAppConfirm(
      context,
      title: '退出登录',
      message: '退出后需要重新登录才能继续使用，确定要退出当前账号吗？',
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
      await NativeService.copyText(info.key);
      ToastService.success('临时密钥已复制，有效期至 $_tempKeyExpiry');
    } catch (_) {
      ToastService.error('复制失败，请手动复制下方密钥');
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
    final String currentUserId = session.user?.userId ?? '';

    final String userName = _firstNonEmpty(<String>[
      session.user?.userName ?? '',
      '未提供',
    ]);
    final String schoolLabel = _firstNonEmpty(<String>[
      session.user?.schoolName ?? '',
      '未提供',
    ]);
    final String teamNameLabel = _teamLoading
        ? '团队信息加载中…'
        : _firstNonEmpty(<String>[
            _team?.teamName ?? '',
            session.user?.orgName ?? '',
            '未加入团队',
          ]);
    final bool isTeamLeader = (_team?.memberFlag ?? 0) == 1;
    final String teamRole = _team == null ? '' : (isTeamLeader ? '队长' : '队员');
    final bool canCreateTempKey = session.loginMethod == 'account';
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
        title: '账号',
        actions: <Widget>[
          if (!pullRefresh)
            AppBarIconButton(
              icon: Icons.refresh_rounded,
              tooltip: '刷新',
              onPressed: () => _load(),
            ),
        ],
        body: Stack(
          children: <Widget>[
            AppPageBody(
              onRefresh: pullRefresh ? () => _load(silent: true) : null,
              children: <Widget>[
                const AppSectionTitle(title: '当前账号'),
                AccountIdentityCard(
                  userName: userName,
                  teamLabel: teamNameLabel,
                  schoolLabel: schoolLabel,
                  avatarUrl: _team?.teamAvatar ?? '',
                  teamName: _team?.teamName ?? '',
                  // The two tags stay a Wrap, exactly as this page had them.
                  tags: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      if (!_teamLoading && teamRole.isNotEmpty)
                        AppPill(
                          label: teamRole,
                          background: isTeamLeader
                              ? colors.primaryContainer
                              : colors.tertiaryContainer,
                          foreground: isTeamLeader
                              ? colors.onPrimaryContainer
                              : colors.onTertiaryContainer,
                        ),
                      if (session.loginMethod.isNotEmpty)
                        AppPill(
                          label: session.loginMethod == 'account' ? '密码登录' : '密钥登录',
                          background: colors.secondaryContainer,
                          foreground: colors.onSecondaryContainer,
                        ),
                    ],
                  ),
                ),
                if (saved.isNotEmpty)
                  AppSection(
                    title: '已保存的账号',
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
                          isCurrent: summary.userId == currentUserId,
                          switching: _switchingId == summary.userId,
                          switchingAny: _switchingId.isNotEmpty,
                          onTap: () => _switchTo(summary),
                          onRemove: () => _removeAccount(summary.userId),
                        ),
                    ],
                  )
                else ...<Widget>[
                  const AppSectionTitle(title: '已保存的账号'),
                  const AppStateView(
                    icon: Icon(Icons.people_outline_rounded),
                    title: '暂无已保存的账号',
                    description: '登录其他账号后，可在这里一键切换',
                  ),
                ],
                if (_switchError.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.error_outline_rounded,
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
                  items: <Widget>[
                    AppTile(
                      title: '添加账号',
                      subtitle: '添加和管理新的账号',
                      leading: AppIconBadge(
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                      ),
                      trailing: const _Chevron(),
                      onTap: _addAccount,
                    ),
                    AppTile(
                      title: _loggingOut ? '正在退出…' : '退出登录',
                      subtitle: '清除当前账号的登录态',
                      danger: true,
                      leading: AppIconBadge(icon: const Icon(Icons.logout_rounded)),
                      onTap: _loggingOut ? null : _logout,
                    ),
                  ],
                ),
                if (canCreateTempKey)
                  AppSection(
                    title: '临时密钥',
                    items: <Widget>[
                      Padding(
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
                                  Icon(
                                    Icons.schedule_rounded,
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
                    ],
                  ),
              ],
            ),
            if (!pullRefresh && _refreshing)
              Positioned(
                left: 0,
                right: 0,
                top: context.appBarInset,
                child: const SizedBox(
                  height: 2,
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: Color(0x00000000),
                  ),
                ),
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
    return Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: ColorScheme.of(context).onSurfaceVariant,
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.summary,
    required this.isCurrent,
    required this.switching,
    required this.switchingAny,
    required this.onTap,
    required this.onRemove,
  });

  final AccountSummary summary;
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

    return AppTile(
      onTap: isCurrent || switchingAny ? null : onTap,
      leading: AppIconBadge(
        icon: isCurrent
            ? const Icon(Icons.check_rounded)
            : const Icon(Icons.person_outline_rounded),
      ),
      title: name,
      subtitle: 'ID：$id',
      trailing: isCurrent
          ? AppPill(
              label: '当前',
              background: colors.primaryContainer,
              foreground: colors.onPrimaryContainer,
            )
          : switching
          ? const ActivityIndicator(size: 18)
          : TextButton(
              onPressed: switchingAny ? null : onRemove,
              style: ButtonStyle.from(foregroundColor: colors.error),
              child: const Text('移除'),
            ),
    );
  }
}
