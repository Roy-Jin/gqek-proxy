import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/widgets/app_states.dart';
import '../../../core/ui/toast_service.dart';
import '../../auth/state/session_controller.dart';
import 'widgets/debug_widgets.dart';

class DebugStoragePage extends ConsumerStatefulWidget {
  const DebugStoragePage({super.key});

  @override
  ConsumerState<DebugStoragePage> createState() => _DebugStoragePageState();
}

class _DebugStoragePageState extends ConsumerState<DebugStoragePage> {
  static const Map<String, String> _descriptions = <String, String>{
    AppStorage.globalKey: '登录会话（清除后将退出登录）',
    AppStorage.accountsKey: '已保存账号',
    AppStorage.settingsKey: '应用设置',
    AppStorage.updateSettingsKey: '更新与代理设置',
    AppStorage.themeKey: '主题偏好',
  };

  List<_StorageEntry> _readEntries(SharedPreferences prefs) {
    final List<String> keys = prefs.getKeys().toList()..sort();
    return keys
        .map((String key) {
          final Object? value = prefs.get(key);
          final int chars = value is String
              ? value.length
              : '${value ?? ''}'.length;
          return _StorageEntry(
            key: key,
            description: _descriptions[key] ?? '页面自定义数据',
            size: _formatSize(chars),
          );
        })
        .toList(growable: false);
  }

  String _formatSize(int chars) {
    final int bytes = chars * 2;
    if (bytes < 1024) return '$bytes B';
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  Future<bool> _confirmClear(String key) async {
    final bool? result = await showFloatingDialog<bool>(
      context: context,
      child: Builder(
        builder: (BuildContext dialogContext) => AlertDialog(
          title: '清除存储',
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('清除'),
            ),
          ],
          destructive: true,
          child: Text('确定清除 $key 吗？此操作不可撤销。'),
        ),
      ),
    );
    return result ?? false;
  }

  Future<void> _clear(String key) async {
    final bool confirmed = await _confirmClear(key);
    if (!confirmed) return;
    if (!mounted) return;

    if (key == AppStorage.globalKey) {
      ref.read(sessionProvider.notifier).clear();
    }
    await ref.read(appStorageProvider).remove(key);
    if (!mounted) return;
    setState(() {});
    ToastService.success(key == AppStorage.globalKey ? '已清除登录状态' : '已清除：$key');
  }

  @override
  Widget build(BuildContext context) {
    final SharedPreferences prefs = ref.watch(sharedPreferencesProvider);
    final List<_StorageEntry> entries = _readEntries(prefs);

    return AppSubpageScaffold(
      title: '本地存储',
      body: DebugModuleBody(
        subtitle: '查看和清理本地存储数据',
        children: <Widget>[
          Card(
            inert: true,
            padding: const EdgeInsets.all(AppSpacing.card),
            radius: AppRadii.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SectionHeader(
                  title: '本地存储',
                  trailing: TextButton(
                    onPressed: () => setState(() {}),
                    style: ButtonStyle.from(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                    child: const Text('刷新'),
                  ),
                ),
                if (entries.isEmpty)
                  const AppEmpty(title: '暂无存储记录')
                else
                  for (
                    int index = 0;
                    index < entries.length;
                    index++
                  ) ...<Widget>[
                    if (index > 0) Divider(height: 1, thickness: 1),
                    _StorageRow(
                      entry: entries[index],
                      onClear: () => _clear(entries[index].key),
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

class _StorageEntry {
  const _StorageEntry({
    required this.key,
    required this.description,
    required this.size,
  });

  final String key;
  final String description;
  final String size;
}

class _StorageRow extends StatelessWidget {
  const _StorageRow({required this.entry, required this.onClear});

  final _StorageEntry entry;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.key,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: colors.onSurface),
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.description} · ${entry.size}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onClear,
            style: ButtonStyle.from(
              foregroundColor: colors.error,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 13),
            ),
            child: const Text('清除'),
          ),
        ],
      ),
    );
  }
}
