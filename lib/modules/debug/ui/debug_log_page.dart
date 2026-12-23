import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/services/native_service.dart';
import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/prism_widgets.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/app_logger.dart';
import 'widgets/debug_widgets.dart';

class DebugLogPage extends StatefulWidget {
  const DebugLogPage({super.key});

  @override
  State<DebugLogPage> createState() => _DebugLogPageState();
}

class _DebugLogPageState extends State<DebugLogPage> {
  @override
  void initState() {
    super.initState();
    AppLogger.instance.addListener(_onLogsChanged);
  }

  @override
  void dispose() {
    AppLogger.instance.removeListener(_onLogsChanged);
    super.dispose();
  }

  void _onLogsChanged() {
    if (mounted) setState(() {});
  }

  void _toggleRecording(bool value) {
    AppLogger.instance.setRecording(value);
  }

  void _clearLogs() {
    AppLogger.instance.clear();
    ToastService.success('日志已清空');
  }

  Future<void> _copyLogs() async {
    final List<LogEntry> entries = AppLogger.instance.entries;
    if (entries.isEmpty) {
      ToastService.error('暂无日志可复制');
      return;
    }
    final String text = entries
        .map(
          (LogEntry entry) => '${entry.clock} [${entry.tag}] ${entry.message}',
        )
        .join('\n');
    try {
      await NativeService.copyText(text);
      ToastService.success('日志已复制到剪贴板');
    } catch (_) {
      ToastService.error('复制失败，请重试');
    }
  }

  Color _tagColor(ColorScheme colors, LogEntry entry) {
    final String tag = entry.tag.toLowerCase();
    final String message = entry.message.toLowerCase();
    if (tag.contains('error') || message.contains('error')) return colors.error;
    if (tag.contains('warn') || message.contains('warn')) {
      return colors.warning;
    }
    if (tag == 'http') return colors.primary;
    return colors.onSurfaceVariant;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final AppLogger logger = AppLogger.instance;
    final List<LogEntry> entries = logger.entries;

    return AppSubpageScaffold(
      title: '运行日志',
      actions: <Widget>[
        IconButton(
          tooltip: '复制日志',
          onPressed: _copyLogs,
          icon: const GlyphIcon(AppGlyphs.copy),
        ),
      ],
      body: DebugModuleBody(
        subtitle: '查看应用日志记录并管理开关',
        children: <Widget>[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SectionHeader(
                  title: '日志',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '记录日志',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Transform.scale(
                        scale: 0.85,
                        child: Switch(
                          value: logger.recording,
                          onChanged: _toggleRecording,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!logger.recording)
                  _Hint(text: '日志记录未开启')
                else if (entries.isEmpty)
                  _Hint(text: '暂无日志')
                else
                  Container(
                    height: 380,
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: entries.length,
                      itemBuilder: (BuildContext context, int index) {
                        final LogEntry entry =
                            entries[entries.length - 1 - index];
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: colors.outlineVariant.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Text(
                                    entry.clock,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontFamily: 'monospace',
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    entry.tag.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _tagColor(colors, entry),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                entry.message,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.45,
                                  color: colors.onSurface,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    label: '清空',
                    tone: AppButtonTone.danger,
                    height: 32,
                    onPressed: _clearLogs,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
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
