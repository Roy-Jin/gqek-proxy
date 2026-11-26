import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../core/services/native_service.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import 'widgets/debug_widgets.dart';

class DebugBridgePage extends StatefulWidget {
  const DebugBridgePage({super.key});

  @override
  State<DebugBridgePage> createState() => _DebugBridgePageState();
}

class _DebugBridgePageState extends State<DebugBridgePage> {
  static const List<String> _capabilities = <String>[
    'appVersion',
    'appBuild',
    'openExternal',
    'copyText',
  ];

  String _version = '';
  String _buildNumber = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    String version = '';
    String build = '';
    try {
      version = await NativeService.appVersion();
      build = await NativeService.appBuild();
    } catch (_) {
      // Version lookup may fail outside a packaged app.
    }
    if (!mounted) return;
    setState(() {
      _version = version;
      _buildNumber = build;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);

    return AppSubpageScaffold(
      title: '原生桥接',
      body: DebugModuleBody(
        subtitle: '检查原生能力与应用版本',
        children: <Widget>[
          Card(
            inert: true,
            padding: const EdgeInsets.all(AppSpacing.card),
            radius: AppRadii.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SectionHeader(
                  title: '原生能力',
                  trailing: DebugActionButton(
                    label: '刷新',
                    icon: Icons.refresh_rounded,
                    loading: _loading,
                    onPressed: _refresh,
                  ),
                ),
                DebugInfoRow(
                  label: '桥接环境',
                  value: '已连接（Flutter 原生能力，${_capabilities.length} 个方法）',
                ),
                DebugInfoRow(
                  label: '应用版本',
                  value: _version.isEmpty ? '无法获取应用版本' : _version,
                ),
                DebugInfoRow(
                  label: '构建号',
                  value: _buildNumber.isEmpty ? '无法获取' : _buildNumber,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final String name in _capabilities)
                      AppPill(
                        label: '✓ $name',
                        background: colors.successContainer,
                        foreground: colors.onSuccessContainer,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
