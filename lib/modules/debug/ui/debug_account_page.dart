import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/crypto/temp_key.dart';
import '../../../core/services/native_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/toast_service.dart';
import '../../auth/domain/saved_account.dart';
import '../../auth/state/accounts_controller.dart';
import '../../auth/state/session_controller.dart';
import 'widgets/debug_widgets.dart';

class DebugAccountPage extends ConsumerStatefulWidget {
  const DebugAccountPage({super.key});

  @override
  ConsumerState<DebugAccountPage> createState() => _DebugAccountPageState();
}

class _DebugAccountPageState extends ConsumerState<DebugAccountPage> {
  String _tempKey = '';
  String _tempKeyExpiry = '';

  String _text(String? value) {
    final String trimmed = (value ?? '').trim();
    return trimmed.isEmpty ? '未提供' : trimmed;
  }

  String _formatExpiry(int ms) {
    final DateTime time = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}';
  }

  Future<bool> _copy(String text) async {
    try {
      await NativeService.copyText(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _exportKey() async {
    final String key = ref.read(sessionProvider).token;
    if (key.isEmpty) {
      ToastService.error('暂无密钥可导出');
      return;
    }
    if (await _copy(key)) {
      ToastService.success('密钥已复制到剪贴板');
    } else {
      ToastService.error('复制失败，请手动复制');
    }
  }

  Future<void> _shareTempKey() async {
    final String token = ref.read(sessionProvider).token;
    if (token.isEmpty) {
      ToastService.error('暂无密钥可分享');
      return;
    }
    final TempKeyInfo info = TempKey.create(token);
    final String expiry = _formatExpiry(info.expiresAt);
    setState(() {
      _tempKey = info.key;
      _tempKeyExpiry = expiry;
    });
    try {
      final bool shared = await NativeService.shareText(
        info.key,
        title: '分享临时密钥',
      );
      if (!shared) {
        ToastService.success('临时密钥已复制，有效期至 $expiry');
      }
    } catch (_) {
      ToastService.error('分享失败，请手动复制下方密钥');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final SessionState session = ref.watch(sessionProvider);
    final List<SavedAccount> accounts = ref.watch(accountsProvider);

    return AppSubpageScaffold(
      title: '账号与密钥',
      body: DebugModuleBody(
        subtitle: '查看当前账号信息，复制密钥或生成临时密钥',
        children: <Widget>[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SectionHeader(title: '当前账号'),
                DebugInfoRow(label: '姓名', value: _text(session.user?.nickName)),
                DebugInfoRow(label: '学号', value: _text(session.user?.userName)),
                DebugInfoRow(label: 'ID', value: _text(session.user?.userId)),
                DebugInfoRow(
                  label: '班级',
                  value: _text(session.user?.className),
                ),
                DebugInfoRow(
                  label: '学校',
                  value: _text(session.user?.schoolName),
                ),
                DebugInfoRow(
                  label: '登录状态',
                  value: session.token.isNotEmpty ? '已登录' : '未登录',
                ),
                DebugInfoRow(label: '已保存账号', value: '${accounts.length} 个'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    DebugActionButton(
                      label: '复制当前密钥',
                      icon: AppGlyphs.copy,
                      onPressed: _exportKey,
                    ),
                    DebugActionButton(
                      label: '生成临时密钥（10 分钟）',
                      icon: AppGlyphs.key,
                      onPressed: _shareTempKey,
                    ),
                  ],
                ),
                if (_tempKey.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  DebugCodeBlock(maxHeight: 140, text: _tempKey),
                  const SizedBox(height: 6),
                  Text(
                    '该密钥有效期至 $_tempKeyExpiry',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
