import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/crypto/temp_key.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/services/oss_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/ui/widgets/user_avatar.dart';
import '../../about/ui/project_page.dart';
import '../data/auth_api.dart';
import '../domain/saved_account.dart';
import '../domain/user_brief.dart';
import '../domain/user_scope.dart';
import '../state/accounts_controller.dart';
import '../state/session_controller.dart';

enum _LoginMode { key, account }

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, this.adding = false});

  /// True when pushed above the shell to add another account; the current
  /// session stays signed in until the new one succeeds.
  final bool adding;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  _LoginMode _mode = _LoginMode.key;
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _manualToken = TextEditingController();

  String _captchaImage = '';
  String _captchaUuid = '';
  bool _captchaLoading = false;
  bool _loading = false;
  String _errorMsg = '';
  bool _passwordVisible = false;
  String _switchingId = '';
  String _switchError = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchCaptcha());
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _code.dispose();
    _manualToken.dispose();
    super.dispose();
  }

  void _setMode(_LoginMode mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _errorMsg = '';
      _switchError = '';
    });
  }

  Future<void> _pasteToken() async {
    try {
      final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      final String text = (data?.text ?? '').trim();
      if (!mounted) return;
      if (text.isEmpty) {
        setState(() => _errorMsg = '剪贴板为空');
        return;
      }
      _manualToken.text = text;
      setState(() => _errorMsg = '');
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMsg = '读取剪贴板失败，请检查浏览器权限后重试');
    }
  }

  String? _resolveToken() {
    final String raw = _manualToken.text.trim();
    if (raw.isEmpty) return null;
    if (!TempKey.isTempKey(raw)) return raw;
    final TempKeyParseResult parsed = TempKey.parse(raw);
    if (!parsed.ok) {
      setState(() => _errorMsg = parsed.message);
      return null;
    }
    return parsed.token;
  }

  Future<void> _submitToken() async {
    final String? token = _resolveToken();
    if (token == null) {
      if (_errorMsg.isEmpty) setState(() => _errorMsg = '请输入密钥');
      return;
    }
    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      // Validate before leaving the login page so a dead key cannot slip in.
      final AuthApi api = ref.read(authApiProvider);
      final UserBrief user = await api.getInfo(token: token);
      final UserScope scope = await api.fetchScope(
        userId: user.userId,
        schoolId: user.schoolId,
        token: token,
      );
      if (!scope.hasMembership) {
        throw NoMembershipException();
      }
      if (!mounted) return;
      ref
          .read(sessionProvider.notifier)
          .loginWithUser(user, token: token, method: 'key', scope: scope);
      _cacheAvatar(user.avatar);
      ToastService.success('登录成功，欢迎回来');
      _closeIfAdding();
    } on NoMembershipException {
      if (!mounted) return;
      await _showNoMembership();
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMsg = _message(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchCaptcha() async {
    if (_captchaLoading) return;
    setState(() {
      _captchaLoading = true;
      _captchaImage = '';
    });
    try {
      final CaptchaData data = await ref
          .read(authApiProvider)
          .getCaptchaImage();
      if (!mounted) return;
      setState(() {
        _captchaImage = data.image;
        _captchaUuid = data.uuid;
        _code.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMsg = '验证码加载失败：${_message(error)}');
    } finally {
      if (mounted) setState(() => _captchaLoading = false);
    }
  }

  Future<void> _submit() async {
    final String username = _username.text.trim();
    final String password = _password.text.trim();
    final String code = _code.text.trim();
    if (username.isEmpty || password.isEmpty || code.isEmpty) {
      setState(() => _errorMsg = '请填写账号、密码和验证码');
      return;
    }

    setState(() {
      _loading = true;
      _errorMsg = '';
    });
    try {
      final AuthApi api = ref.read(authApiProvider);
      final String token = await api.login(
        username: username,
        password: password,
        code: code,
        uuid: _captchaUuid,
        schoolId: AppConfig.defaultSchoolId,
      );
      // Resolve the profile and membership before committing the session, so
      // an account with no team and no organisation admin rights never
      // reaches the app.
      final UserBrief user = await api.getInfo(token: token);
      final UserScope scope = await api.fetchScope(
        userId: user.userId,
        schoolId: user.schoolId,
        token: token,
      );
      if (!scope.hasMembership) {
        // Invalidate the freshly issued token; a failed call must not block.
        unawaited(api.logout(token: token).catchError((Object _) {}));
        throw NoMembershipException();
      }
      if (!mounted) return;
      ref
          .read(sessionProvider.notifier)
          .loginWithUser(user, token: token, method: 'account', scope: scope);
      _cacheAvatar(user.avatar);
      ToastService.success('登录成功，欢迎回来');
      _closeIfAdding();
    } on NoMembershipException {
      if (!mounted) return;
      _code.clear();
      _fetchCaptcha();
      await _showNoMembership();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMsg = _message(error);
        _code.clear();
      });
      _fetchCaptcha();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _message(Object error) =>
      error is ApiException ? error.message : error.toString();

  Future<void> _showNoMembership({String title = '无法登录'}) {
    return showAppNotice(context, title: title, message: kNoMembershipMessage);
  }

  /// Persists the avatar URL while the token is valid, so the saved account
  /// keeps its picture on the signed-out page.
  void _cacheAvatar(String avatar) {
    if (avatar.isEmpty) return;
    if (avatar.startsWith('http://') || avatar.startsWith('https://')) return;
    unawaited(ref.read(ossServiceProvider).resolveUrls(<String>[avatar]));
  }

  /// Leaves the add-account page once the new session is committed; the shell
  /// below has already rebuilt around the new account.
  void _closeIfAdding() {
    if (!widget.adding) return;
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  Future<void> _switchTo(SavedAccount account) async {
    if (_switchingId.isNotEmpty) return;
    setState(() {
      _switchingId = account.user.userId;
      _switchError = '';
    });
    try {
      await ref.read(sessionProvider.notifier).switchAccount(account);
      if (!mounted) return;
      ToastService.success('已切换到 ${account.user.userName}');
    } on NoMembershipException {
      if (!mounted) return;
      await _showNoMembership(title: '无法切换账号');
    } catch (error) {
      if (!mounted) return;
      setState(() => _switchError = '账号切换失败：${_message(error)}');
    } finally {
      if (mounted) setState(() => _switchingId = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<SavedAccount> saved = ref.watch(accountsProvider);
    final bool adding = widget.adding;
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return AppPageScaffold(
      title: '',
      actions: <Widget>[
        AppBarIconButton(
          icon: const GlyphIcon(AppGlyphs.info),
          tooltip: '关于项目',
          onPressed: () =>
              BaseNavigator.push<void>(context, const ProjectPage()),
        ),
      ],
      body: Stack(
        children: <Widget>[
          const Positioned.fill(child: IgnorePointer(child: _LoginBackdrop())),
          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page + safe.left,
                safe.top + 12,
                AppSpacing.page + safe.right,
                AppSpacing.section + safe.bottom,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Center(child: _LoginMark()),
                    const SizedBox(height: 18),
                    Text(
                      adding ? '添加账号' : AppConfig.appName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      adding ? '添加后可在「关于 → 账号」中一键切换' : '组织（团队）负责人专用 · 第二课堂管理',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.section),
                    _buildFormCard(),
                    if (!adding && saved.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.section),
                      _buildSavedAccounts(saved),
                    ],
                    const SizedBox(height: AppSpacing.section),
                    Text(
                      '登录态仅保存在本机，不会上传到任何第三方服务',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return AppCard(
      glass: true,
      radius: AppRadii.lg,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SegmentedControl<_LoginMode>(
            segments: const <(_LoginMode, String)>[
              (_LoginMode.key, '密钥登录'),
              (_LoginMode.account, '账号登录'),
            ],
            value: _mode,
            onChanged: _setMode,
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: AppMotion.base,
            curve: AppMotion.standard,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: AppMotion.base,
              switchInCurve: AppMotion.standard,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (Widget child, Animation<double> animation) {
                final Animation<Offset> offset = Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: offset, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<_LoginMode>(_mode),
                child: _mode == _LoginMode.account
                    ? _buildAccountForm()
                    : _buildKeyForm(),
              ),
            ),
          ),
          if (_errorMsg.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            _ErrorBanner(message: _errorMsg),
          ],
          const SizedBox(height: 18),
          _buildActions(),
        ],
      ),
    );
  }

  Widget _buildActions() {
    if (_mode == _LoginMode.key) {
      return Row(
        children: <Widget>[
          SizedBox(
            height: 50,
            child: AppButton(
              label: '粘贴',
              tone: AppButtonTone.neutral,
              height: 50,
              icon: const GlyphIcon(AppGlyphs.paste, size: 18),
              onPressed: _loading ? null : _pasteToken,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 50,
              child: AppButton(
                label: '进入',
                height: 50,
                loading: _loading,
                onPressed: _loading ? null : _submitToken,
              ),
            ),
          ),
        ],
      );
    }
    return SizedBox(
      height: 50,
      child: AppButton(
        label: '登录',
        height: 50,
        loading: _loading,
        onPressed: _loading ? null : _submit,
      ),
    );
  }

  Widget _buildSavedAccounts(List<SavedAccount> saved) {
    final bool switching = _switchingId.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 46,
          child: AppButton(
            label: switching ? '正在切换账号…' : '已保存账号（${saved.length}）',
            tone: AppButtonTone.neutral,
            height: 46,
            icon: switching
                ? const ActivityIndicator(size: 16)
                : const Icon(LucideIcons.users, size: 18),
            onPressed: switching ? null : () => _openSavedAccounts(saved),
          ),
        ),
        if (_switchError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _ErrorBanner(message: _switchError),
        ],
      ],
    );
  }

  /// Opens the saved accounts in a sheet so the page stays a single button.
  Future<void> _openSavedAccounts(List<SavedAccount> saved) async {
    final SavedAccount? account = await showAppSheet<SavedAccount>(
      context,
      builder: (BuildContext sheetContext) =>
          _SavedAccountsSheet(accounts: saved),
    );
    if (account == null || !mounted) return;
    await _switchTo(account);
  }

  Widget _buildKeyForm() {
    return TextField(
      controller: _manualToken,
      minLines: 3,
      maxLines: 4,
      style: const TextStyle(fontSize: 13.5, height: 1.5),
      decoration: const InputDecoration(hintText: '粘贴密钥（无需 Bearer 前缀）'),
    );
  }

  Widget _buildAccountForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _username,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          autofillHints: const <String>[AutofillHints.username],
          decoration: const InputDecoration(hintText: '请输入账号'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _password,
          obscureText: !_passwordVisible,
          textInputAction: TextInputAction.next,
          autofillHints: const <String>[AutofillHints.password],
          decoration: InputDecoration(
            hintText: '请输入密码',
            suffixIcon: IconButton(
              tooltip: _passwordVisible ? '隐藏密码' : '显示密码',
              onPressed: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
              icon: GlyphIcon(
                _passwordVisible ? AppGlyphs.eyeOff : AppGlyphs.eye,
                size: 19,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(hintText: '请输入验证码'),
              ),
            ),
            const SizedBox(width: 10),
            _CaptchaBox(
              image: _captchaImage,
              loading: _captchaLoading,
              onTap: _fetchCaptcha,
            ),
          ],
        ),
      ],
    );
  }
}

class _LoginBackdrop extends StatelessWidget {
  const _LoginBackdrop();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool dark = colors.brightness == Brightness.dark;
    return Stack(
      children: <Widget>[
        Positioned(
          top: -180,
          left: -120,
          right: -120,
          child: Container(
            height: 440,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: <Color>[
                  colors.primary.withValues(alpha: dark ? 0.32 : 0.16),
                  colors.primary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -170,
          right: -110,
          child: Container(
            width: 340,
            height: 340,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  colors.tertiary.withValues(alpha: dark ? 0.2 : 0.1),
                  colors.tertiary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LoginMark extends StatelessWidget {
  const _LoginMark();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: <Color>[
            colors.primary.withValues(alpha: 0.2),
            colors.primary.withValues(alpha: 0),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              colors.primary,
              Color.lerp(colors.primary, colors.tertiary, 0.8)!,
            ],
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.34),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          '青',
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            height: 1,
            color: colors.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// Saved accounts with avatars resolved from their persisted OSS ids.
class _SavedAccountsSheet extends ConsumerStatefulWidget {
  const _SavedAccountsSheet({required this.accounts});

  final List<SavedAccount> accounts;

  @override
  ConsumerState<_SavedAccountsSheet> createState() =>
      _SavedAccountsSheetState();
}

class _SavedAccountsSheetState extends ConsumerState<_SavedAccountsSheet> {
  Map<String, String> _avatars = const <String, String>{};

  static bool _isRemote(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  @override
  void initState() {
    super.initState();
    _resolveAvatars();
  }

  Future<void> _resolveAvatars() async {
    final Map<String, String> urls = <String, String>{};
    for (final SavedAccount account in widget.accounts) {
      final String avatar = account.user.avatar;
      if (avatar.isEmpty || _isRemote(avatar)) continue;
      try {
        // This page runs signed out, so each account authenticates its own
        // lookup with the token it was saved with.
        urls.addAll(
          await ref.read(ossServiceProvider).resolveUrls(<String>[
            avatar,
          ], token: account.token),
        );
      } catch (_) {
        // Keep the nick name initial when the lookup fails.
      }
    }
    if (!mounted || urls.isEmpty) return;
    setState(() => _avatars = urls);
  }

  String _avatarUrlOf(SavedAccount account) {
    final String avatar = account.user.avatar;
    if (_isRemote(avatar)) return avatar;
    return _avatars[avatar] ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return AppSheetBody(
      title: '已保存账号',
      description: '选择一个账号直接切换，无需重新登录',
      children: <Widget>[
        AppSection(
          items: <Widget>[
            for (final SavedAccount item in widget.accounts)
              AppListRow(
                leading: UserAvatar(
                  url: _avatarUrlOf(item),
                  name: item.user.nickName.isEmpty
                      ? item.user.userName
                      : item.user.nickName,
                ),
                title: item.user.userName.isEmpty ? '未提供' : item.user.userName,
                subtitle:
                    'ID：${item.user.userId.isEmpty ? '未提供' : item.user.userId}',
                alwaysShowSubtitle: true,
                onTap: () => Navigator.of(context).pop(item),
              ),
          ],
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GlyphIcon(AppGlyphs.error, size: 18, color: colors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: colors.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptchaBox extends StatelessWidget {
  const _CaptchaBox({
    required this.image,
    required this.loading,
    required this.onTap,
  });

  final String image;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final String encoded = image.contains(',') ? image.split(',').last : image;
    return Tooltip(
      message: '点击刷新验证码',
      child: GestureDetector(
        onTap: loading ? null : onTap,
        child: Surface(
          color: colors.surfaceContainerHigh,
          shape: AppShape.all(AppRadii.sm),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 118,
            height: 54,
            child: Center(
              child: loading || encoded.isEmpty
                  ? ActivityIndicator(size: 20, color: colors.primary)
                  : Image.memory(
                      base64Decode(encoded),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
