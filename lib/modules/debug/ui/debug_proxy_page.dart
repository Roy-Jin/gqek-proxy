import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons, IconData;
import 'package:prism_ui/prism_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/proxy_probe.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/toast_service.dart';
import '../../update/domain/update_models.dart';
import '../../update/state/update_controller.dart';
import 'widgets/debug_widgets.dart';

class DebugProxyPage extends ConsumerStatefulWidget {
  const DebugProxyPage({super.key});

  @override
  ConsumerState<DebugProxyPage> createState() => _DebugProxyPageState();
}

class _DebugProxyPageState extends ConsumerState<DebugProxyPage> {
  final Map<String, ProxyProbeResult> _results = <String, ProxyProbeResult>{};
  bool _probing = false;
  bool _probed = false;
  int _round = 0;
  CancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(updateProvider).settings.proxyEnabled) _runProbe();
    });
  }

  @override
  void dispose() {
    _round++;
    _cancelToken?.cancel();
    super.dispose();
  }

  Future<void> _runProbe() async {
    final int round = ++_round;
    _cancelToken?.cancel();
    final CancelToken token = CancelToken();
    _cancelToken = token;

    setState(() {
      _probing = true;
      _probed = false;
      _results.clear();
    });

    final List<String> proxies = ref
        .read(updateProvider)
        .settings
        .orderedProxies;
    final Map<String, ProxyProbeResult> results = <String, ProxyProbeResult>{};

    await Future.wait<void>(
      proxies.map((String proxy) async {
        try {
          final ProxyProbeResult result = await probeProxy(
            proxy,
            AppConfig.probeDownloadUrl,
            cancelToken: token,
          );
          results[proxy] = result;
        } on DioException catch (error) {
          if (CancelToken.isCancel(error)) return;
          results[proxy] = ProxyProbeResult(
            proxy: proxy,
            url: buildProxyUrl(proxy, AppConfig.probeDownloadUrl),
            status: ProxyProbeStatus.unavailable,
            durationMs: 0,
            reason: error.message,
          );
        }
      }),
    );

    if (!mounted || round != _round) return;
    final List<String> ranked = rankProxies(proxies, results);
    setState(() {
      _results
        ..clear()
        ..addAll(results);
      _probing = false;
      _probed = true;
      _cancelToken = null;
    });
    ref.read(updateProvider.notifier).setProxyOrder(ranked);
  }

  void _toggleProxy(bool value) {
    ref.read(updateProvider.notifier).setProxyEnabled(value);
    if (value) {
      _runProbe();
      return;
    }
    _round++;
    _cancelToken?.cancel();
    setState(() {
      _probing = false;
      _probed = false;
      _results.clear();
    });
  }

  void _moveProxy(int index, int delta) {
    final List<String> next = List<String>.of(
      ref.read(updateProvider).settings.orderedProxies,
    );
    final int target = index + delta;
    if (index < 0 ||
        index >= next.length ||
        target < 0 ||
        target >= next.length) {
      return;
    }
    final String moved = next[index];
    next[index] = next[target];
    next[target] = moved;
    ref.read(updateProvider.notifier).setProxyOrder(next);
  }

  void _resetOrder() {
    ref.read(updateProvider.notifier).resetProxyOrder();
    ToastService.success('已恢复默认优先级');
    _runProbe();
  }

  String? _selectedProxy(List<String> proxies) {
    for (final String proxy in proxies) {
      if (_results[proxy]?.status == ProxyProbeStatus.available) return proxy;
    }
    return null;
  }

  String _statusLabel(ProxyProbeStatus status) => switch (status) {
    ProxyProbeStatus.available => '可用',
    ProxyProbeStatus.timeout => '超时',
    ProxyProbeStatus.unavailable => '不可用',
  };

  String _detail(String proxy) {
    final ProxyProbeResult? result = _results[proxy];
    if (result == null) return _probed ? '未检测' : '待检测';
    final List<String> parts = <String>[
      _statusLabel(result.status),
      '${result.durationMs} ms',
    ];
    if (result.receivedBytes > 0) {
      parts.add(_formatSpeed(result.bytesPerSecond));
    }
    if (result.httpStatus != null) parts.add('HTTP ${result.httpStatus}');
    final String? reason = result.reason;
    if (reason != null && reason.isNotEmpty) parts.add(reason);
    return parts.join(' · ');
  }

  Color _detailColor(ColorScheme colors, String proxy) {
    final ProxyProbeResult? result = _results[proxy];
    if (result == null) return colors.onSurfaceVariant;
    return switch (result.status) {
      ProxyProbeStatus.available => colors.success,
      ProxyProbeStatus.timeout => colors.warning,
      ProxyProbeStatus.unavailable => colors.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final UpdateSettings settings = ref.watch(
      updateProvider.select((UpdateState value) => value.settings),
    );
    final List<String> proxies = settings.orderedProxies;
    final String? selected = _selectedProxy(proxies);

    return AppSubpageScaffold(
      title: '下载代理',
      body: DebugModuleBody(
        subtitle: '探测下载加速节点并调整代理优先级',
        children: <Widget>[
          Card(
            inert: true,
            padding: const EdgeInsets.all(AppSpacing.card),
            radius: AppRadii.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SectionHeader(
                  title: '下载加速代理',
                  subtitle: '按可用性与延迟排序，优先使用靠上的节点',
                  trailing: Switch(
                    value: settings.proxyEnabled,
                    onChanged: _toggleProxy,
                  ),
                ),
                if (!settings.proxyEnabled)
                  _ProxyHint(text: '代理已关闭，下载将直连 GitHub')
                else ...<Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _probed
                              ? '本次使用：${selected ?? '无（回退原始链接）'}'
                              : '调整顺序后建议重新检测',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DebugActionButton(
                        label: '重新检测',
                        loading: _probing,
                        onPressed: _runProbe,
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: settings.proxyOrder.isNotEmpty
                            ? _resetOrder
                            : null,
                        style: ButtonStyle.from(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(fontSize: 13),
                        ),
                        child: const Text('重置顺序'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: <Widget>[
                        for (int index = 0; index < proxies.length; index++)
                          _ProxyRow(
                            proxy: proxies[index],
                            index: index,
                            total: proxies.length,
                            selected: proxies[index] == selected,
                            detail: _detail(proxies[index]),
                            detailColor: _detailColor(colors, proxies[index]),
                            onMove: (int delta) => _moveProxy(index, delta),
                          ),
                      ],
                    ),
                  ),
                  if (_probed && selected == null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      '全部代理不可用，下载时将回退为原始链接',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatSpeed(int bytesPerSecond) {
  if (bytesPerSecond <= 0) return '0 KB/s';
  final double kb = bytesPerSecond / 1024;
  if (kb >= 1024) return '${(kb / 1024).toStringAsFixed(1)} MB/s';
  return '${kb.toStringAsFixed(0)} KB/s';
}

class _ProxyRow extends StatelessWidget {
  const _ProxyRow({
    required this.proxy,
    required this.index,
    required this.total,
    required this.selected,
    required this.detail,
    required this.detailColor,
    required this.onMove,
  });

  final String proxy;
  final int index;
  final int total;
  final bool selected;
  final String detail;
  final Color detailColor;
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: selected ? colors.secondaryContainer : null,
        border: index < total - 1
            ? Border(
                bottom: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.45),
                ),
              )
            : null,
      ),
      child: Row(
        children: <Widget>[
          Text(
            '#${index + 1}',
            style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  proxy,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: selected
                        ? colors.onSecondaryContainer
                        : colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(fontSize: 11, color: detailColor),
                ),
              ],
            ),
          ),
          if (selected) ...<Widget>[
            const SizedBox(width: 6),
            StatusChip(
              label: '将使用',
              background: colors.primaryContainer,
              foreground: colors.onPrimaryContainer,
            ),
          ],
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _MoveButton(
                icon: Icons.keyboard_arrow_up_rounded,
                enabled: index > 0,
                onPressed: () => onMove(-1),
              ),
              _MoveButton(
                icon: Icons.keyboard_arrow_down_rounded,
                enabled: index < total - 1,
                onPressed: () => onMove(1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoveButton extends StatelessWidget {
  const _MoveButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      iconSize: 18,
      padding: EdgeInsets.zero,
      style: ButtonStyle.from(
        minimumSize: const Size(30, 24),
        fixedSize: const Size(30, 24),
      ),
    );
  }
}

class _ProxyHint extends StatelessWidget {
  const _ProxyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: ColorScheme.of(context).onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
