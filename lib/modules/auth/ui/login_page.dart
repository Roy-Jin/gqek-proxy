import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/crypto/temp_key.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/toast_service.dart';
import '../data/auth_api.dart';
import '../domain/saved_account.dart';
import '../state/accounts_controller.dart';
import '../state/session_controller.dart';

enum _LoginMode { key, account }

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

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
      ref.read(sessionProvider.notifier).loginWithToken(token, method: 'key');
      ref.read(sessionProvider.notifier).refreshCurrentUser();
      ToastService.success('登录成功，欢迎回来');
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
      final String token = await ref
          .read(authApiProvider)
          .login(
            username: username,
            password: password,
            code: code,
            uuid: _captchaUuid,
            schoolId: AppConfig.defaultSchoolId,
          );
      ref
          .read(sessionProvider.notifier)
          .loginWithToken(token, method: 'account');
      ref.read(sessionProvider.notifier).refreshCurrentUser();
      ToastService.success('登录成功，欢迎回来');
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

  void _openSavedAccounts() {
    final List<SavedAccount> accounts = ref.read(accountsProvider);
    if (accounts.isEmpty) return;
    showAppSheet<void>(
      context,
      builder: (BuildContext ctx) => AppSheetBody(
        title: '切换已保存的账号',
        description: '点一下即可用保存的登录态进入，不需要重新输密码。',
        children: <Widget>[
          for (final SavedAccount account in accounts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SavedAccountRow(
                account: account,
                onTap: () => _switchTo(ctx, account),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _switchTo(
    BuildContext sheetContext,
    SavedAccount account,
  ) async {
    try {
      await ref.read(sessionProvider.notifier).switchAccount(account);
      if (sheetContext.mounted) Navigator.maybePop(sheetContext);
      ToastService.success('已切换到 ${account.user.userName}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMsg = '账号切换失败：${_message(error)}');
    }
  }

  void _cancelAddAccount() {
    ref.read(sessionProvider.notifier).cancelAddAccount();
  }

  @override
  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final List<SavedAccount> saved = ref.watch(accountsProvider);
    final SessionState session = ref.watch(sessionProvider);
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bool adding = session.addingAccount;

    return Surface(
      color: SurfaceLevel.page.colorOf(colors),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboardInset),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                20,
                AppSpacing.page,
                AppSpacing.section,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // While adding an account the only way out is spelled out
                    // once, here, instead of as a banner plus a footer link.
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: adding
                          ? TextButton(
                              onPressed: _cancelAddAccount,
                              child: const Text('取消'),
                            )
                          : const SizedBox(height: 26),
                    ),
                    const Center(child: _LoginMark()),
                    const SizedBox(height: 16),
                    Text(
                      adding ? '添加账号' : AppConfig.appName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _buildFormCard(),
                    if (_errorMsg.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        _errorMsg,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: colors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _loading
                          ? null
                          : (_mode == _LoginMode.account
                                ? _submit
                                : _submitToken),
                      child: _loading
                          ? const ActivityIndicator(size: 20)
                          : Text(_mode == _LoginMode.account ? '登 录' : '进入'),
                    ),
                    if (_mode == _LoginMode.key || saved.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            if (_mode == _LoginMode.key)
                              TextButton(
                                onPressed: _loading ? null : _pasteToken,
                                child: const Text('粘贴密钥'),
                              ),
                            if (saved.isNotEmpty)
                              TextButton(
                                onPressed: _openSavedAccounts,
                                child: Text('切换账号 ${saved.length}'),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormCard() {
    return AppCard(
      glass: true,
      padding: const EdgeInsets.all(16),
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
          const SizedBox(height: 14),
          if (_mode == _LoginMode.account)
            _buildAccountForm()
          else
            _buildKeyForm(),
        ],
      ),
    );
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
              icon: Icon(
                _passwordVisible
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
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

class _LoginMark extends StatelessWidget {
  const _LoginMark();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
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
            color: colors.primary.withValues(alpha: 0.32),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        '青',
        style: TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w800,
          height: 1,
          color: colors.onPrimary,
        ),
      ),
    );
  }
}

class _SavedAccountRow extends StatelessWidget {
  const _SavedAccountRow({required this.account, required this.onTap});

  final SavedAccount account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          AppIconBadge(icon: const Icon(Icons.person_outline_rounded)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  account.user.userName.isEmpty ? '未提供' : account.user.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'ID：${account.user.userId.isEmpty ? '未提供' : account.user.userId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: colors.onSurfaceVariant,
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
