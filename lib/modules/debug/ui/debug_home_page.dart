import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import 'debug_account_page.dart';
import 'debug_bridge_page.dart';
import 'debug_log_page.dart';
import 'debug_network_page.dart';
import 'debug_proxy_page.dart';
import 'debug_storage_page.dart';

class DebugHomePage extends StatelessWidget {
  const DebugHomePage({super.key});

  static final List<_DebugEntry> _entries = <_DebugEntry>[
    _DebugEntry(
      label: '账号与密钥',
      description: '查看当前账号信息，复制密钥或生成临时密钥',
      icon: const GlyphIcon(AppGlyphs.account),
      builder: () => const DebugAccountPage(),
    ),
    _DebugEntry(
      label: '网络与接口',
      description: '检测接口连通性，发起自定义 API 请求',
      icon: const GlyphIcon(AppGlyphs.wifi),
      builder: () => const DebugNetworkPage(),
    ),
    _DebugEntry(
      label: '运行日志',
      description: '查看应用日志记录并管理开关',
      icon: const Icon(LucideIcons.history),
      builder: () => const DebugLogPage(),
    ),
    _DebugEntry(
      label: '原生桥接',
      description: '检查原生能力与应用版本',
      icon: const GlyphIcon(AppGlyphs.info),
      builder: () => const DebugBridgePage(),
    ),
    _DebugEntry(
      label: '下载代理',
      description: '探测下载加速节点并调整代理优先级',
      icon: const GlyphIcon(AppGlyphs.cloudDownload),
      builder: () => const DebugProxyPage(),
    ),
    _DebugEntry(
      label: '本地存储',
      description: '查看和清理本地存储数据',
      icon: const Icon(LucideIcons.database),
      builder: () => const DebugStoragePage(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return AppSubpageScaffold(
      title: '调试',
      body: AppPageBody(
        children: <Widget>[
          AppCard(
            glass: true,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Row(
              children: <Widget>[
                const AppIconBadge(
                  icon: Icon(LucideIcons.terminal),
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        '开发者调试',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '诊断工具与调试入口',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: ColorScheme.of(context).onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AppSection(
            title: '工具',
            icon: const GlyphIcon(AppGlyphs.tools),
            items: <Widget>[
              for (final _DebugEntry entry in _entries)
                AppListRow(
                  leading: AppIconBadge(icon: entry.icon),
                  title: entry.label,
                  subtitle: entry.description,
                  trailing: GlyphIcon(
                    Glyphs.chevronForward,
                    size: 16,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  onTap: () =>
                      BaseNavigator.push<void>(context, entry.builder()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DebugEntry {
  const _DebugEntry({
    required this.label,
    required this.description,
    required this.icon,
    required this.builder,
  });

  final String label;
  final String description;
  final Widget icon;
  final Widget Function() builder;
}
