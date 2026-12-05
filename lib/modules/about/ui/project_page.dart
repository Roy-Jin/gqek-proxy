import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/services/native_service.dart';
import '../../../core/ui/design/design.dart';
import '../../../core/ui/toast_service.dart';
import '../../update/domain/update_models.dart';
import '../../update/state/update_controller.dart';
import '../../update/ui/update_dialog.dart';

class ProjectPage extends ConsumerStatefulWidget {
  const ProjectPage({super.key});

  @override
  ConsumerState<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends ConsumerState<ProjectPage> {
  static const List<String> _techStack = <String>[
    'Flutter',
    'Dart',
    'Riverpod',
    'prism_ui',
    'Material 3',
  ];

  String _fallbackVersion = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final String version = await NativeService.appVersion();
    if (!mounted) return;
    setState(() => _fallbackVersion = version);
  }

  Future<void> _openExternal(String url) async {
    final bool opened = await NativeService.openExternal(url);
    if (!opened && mounted) ToastService.error('无法打开链接');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final UpdateState updateState = ref.watch(updateProvider);
    final String version = updateState.currentVersion.isEmpty
        ? _fallbackVersion
        : updateState.currentVersion;

    return AppSubpageScaffold(
      title: '关于项目',
      body: AppPageBody(
        // The hero card starts under the floating bar, and the last card clears
        // the system gesture inset, so nothing runs into the safe area.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page + safe.left,
          context.appBarInset + 8,
          AppSpacing.page + safe.right,
          24 + safe.bottom,
        ),
        children: <Widget>[
          AppCard(
            glass: true,
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(
              children: <Widget>[
                _AppMark(),
                const SizedBox(height: 14),
                Text(
                  AppConfig.appName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    AppPill(
                      label: version.isEmpty ? '开发环境' : 'v$version',
                      background: version.isEmpty
                          ? colors.secondaryContainer
                          : colors.successContainer,
                      foreground: version.isEmpty
                          ? colors.onSecondaryContainer
                          : colors.onSuccessContainer,
                    ),
                    if (updateState.hasUpdate)
                      GestureDetector(
                        onTap: () =>
                            maybeCheckForUpdates(context, ref, manual: true),
                        child: AppPill(
                          label: '有新版本',
                          background: colors.errorContainer,
                          foreground: colors.onErrorContainer,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  AppConfig.aboutDescription,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.65,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                TonalButton(
                  label: '检查更新',
                  onPressed: () =>
                      maybeCheckForUpdates(context, ref, manual: true),
                ),
              ],
            ),
          ),

          AppSection(
            title: '技术栈',
            items: <Widget>[
              AppSectionRow(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final String tag in _techStack)
                        AppPill(
                          label: tag,
                          background: colors.surfaceContainerHigh,
                          foreground: colors.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          AppSection(
            title: '更多',
            items: <Widget>[
              AppOpenRow(
                title: '项目源码',
                subtitle: '查看源码、提交记录与版本发布',
                leading: AppIconBadge(
                  icon: const Icon(Icons.folder_open_rounded),
                ),
                trailing: Icon(
                  Icons.arrow_outward_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => _openExternal(AppConfig.repoUrl),
              ),
              AppOpenRow(
                title: '更新日志',
                subtitle: '查看历史版本与更新说明',
                leading: AppIconBadge(icon: const Icon(Icons.history_rounded)),
                trailing: Icon(
                  Icons.arrow_outward_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => _openExternal('${AppConfig.repoUrl}/releases'),
              ),
              AppOpenRow(
                title: '问题反馈',
                subtitle: '在 GitHub 提交 Issues',
                leading: AppIconBadge(
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                trailing: Icon(
                  Icons.arrow_outward_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onTap: () => _openExternal('${AppConfig.repoUrl}/issues'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The app mark: a soft gradient tile with the platform character.
class _AppMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Container(
      width: 76,
      height: 76,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            colors.primary,
            colors.tertiary.withValues(alpha: 0.92),
          ],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Text(
        AppConfig.logoText,
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          color: colors.onPrimary,
        ),
      ),
    );
  }
}
