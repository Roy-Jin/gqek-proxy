import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/network/api_result.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/error_message.dart';
import '../../auth/state/session_controller.dart';
import '../data/debug_api.dart';
import 'widgets/debug_widgets.dart';

enum _HealthStatus { idle, checking, ok, fail }

class _HealthRow {
  _HealthRow({required this.name, required this.requiresAuth});

  final String name;
  final bool requiresAuth;
  _HealthStatus status = _HealthStatus.idle;
  String detail = '待检测';
}

class DebugNetworkPage extends ConsumerStatefulWidget {
  const DebugNetworkPage({super.key});

  @override
  ConsumerState<DebugNetworkPage> createState() => _DebugNetworkPageState();
}

class _DebugNetworkPageState extends ConsumerState<DebugNetworkPage> {
  final TextEditingController _path = TextEditingController(
    text: '/system/team/list',
  );
  final TextEditingController _payload = TextEditingController();

  final List<_HealthRow> _rows = <_HealthRow>[
    _HealthRow(name: '验证码接口 /captchaImage（无需登录）', requiresAuth: false),
    _HealthRow(name: '用户信息 /getInfo（需登录）', requiresAuth: true),
  ];

  String _method = 'get';
  bool _running = false;
  bool _requesting = false;
  String _result = '';

  @override
  void dispose() {
    _path.dispose();
    _payload.dispose();
    super.dispose();
  }

  Color _dotColor(ColorScheme colors, _HealthStatus status) {
    return switch (status) {
      _HealthStatus.idle => colors.outline,
      _HealthStatus.checking => colors.warning,
      _HealthStatus.ok => colors.success,
      _HealthStatus.fail => colors.error,
    };
  }

  Future<void> _runAll() async {
    if (_running) return;
    setState(() => _running = true);

    for (final _HealthRow row in _rows) {
      if (row.requiresAuth && ref.read(sessionProvider).token.isEmpty) {
        setState(() {
          row.status = _HealthStatus.idle;
          row.detail = '未登录，跳过';
        });
        continue;
      }
      setState(() {
        row.status = _HealthStatus.checking;
        row.detail = '检测中...';
      });
      final Stopwatch stopwatch = Stopwatch()..start();
      try {
        final ApiResult result = row.requiresAuth
            ? await ref.read(debugApiProvider).probeInfo()
            : await ref.read(debugApiProvider).probeCaptcha();
        final int ms = stopwatch.elapsedMilliseconds;
        final bool passed = result.ok && result.code == 200;
        if (!mounted) return;
        setState(() {
          row.status = passed ? _HealthStatus.ok : _HealthStatus.fail;
          row.detail =
              'HTTP ${result.status} · code ${result.code ?? '?'} · ${ms}ms';
        });
      } catch (error) {
        final int ms = stopwatch.elapsedMilliseconds;
        if (!mounted) return;
        setState(() {
          row.status = _HealthStatus.fail;
          row.detail = '${errorMessage(error)} · ${ms}ms';
        });
      }
    }

    if (mounted) setState(() => _running = false);
  }

  Future<void> _runRequest() async {
    final String path = _path.text.trim();
    if (path.isEmpty) {
      ToastService.error('请输入接口路径');
      return;
    }

    Object? parsed;
    final String rawPayload = _payload.text.trim();
    if (rawPayload.isNotEmpty) {
      try {
        parsed = jsonDecode(rawPayload);
      } catch (_) {
        ToastService.error('参数不是合法 JSON');
        return;
      }
    }

    setState(() {
      _requesting = true;
      _result = '';
    });

    try {
      final ApiResult result = await ref
          .read(debugApiProvider)
          .send(
            method: _method,
            path: path.startsWith('/') ? path : '/$path',
            data: parsed,
          );
      if (!mounted) return;
      setState(() {
        _result = const JsonEncoder.withIndent('  ').convert(result.data);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = '请求失败: ${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);

    return AppSubpageScaffold(
      title: '网络与接口',
      body: DebugModuleBody(
        subtitle: '检测接口连通性，发起自定义 API 请求',
        children: <Widget>[
          Card(
            inert: true,
            padding: const EdgeInsets.all(AppSpacing.card),
            radius: AppRadii.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SectionHeader(
                  title: '接口连通性',
                  trailing: DebugActionButton(
                    label: '开始检测',
                    loading: _running,
                    onPressed: _runAll,
                  ),
                ),
                for (final _HealthRow row in _rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _dotColor(colors, row.status),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            row.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          row.detail,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: row.status == _HealthStatus.fail
                                ? colors.error
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.section),
          Card(
            inert: true,
            padding: const EdgeInsets.all(AppSpacing.card),
            radius: AppRadii.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SectionHeader(title: 'API 调试'),
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 116,
                      child: SegmentedControl<String>(
                        segments: const <(String, String)>[
                          ('get', 'GET'),
                          ('post', 'POST'),
                        ],
                        value: _method,
                        onChanged: (String value) =>
                            setState(() => _method = value),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _path,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: '/system/team/list',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _payload,
                  minLines: 3,
                  maxLines: 5,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    fontFamily: 'monospace',
                  ),
                  decoration: const InputDecoration(hintText: '参数（JSON，可留空）'),
                ),
                const SizedBox(height: 12),
                DebugActionButton(
                  label: '发起请求',
                  loading: _requesting,
                  onPressed: _runRequest,
                ),
                if (_result.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  DebugCodeBlock(text: _result, maxHeight: 320),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
