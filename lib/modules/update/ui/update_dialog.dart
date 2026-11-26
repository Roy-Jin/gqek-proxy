import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icon, Icons;
import 'package:prism_ui/prism_ui.dart';

import '../domain/update_models.dart';
import '../state/update_controller.dart';
import 'widgets/release_notes_view.dart';

/// Startup/manual entry: runs the check and opens the dialog when needed.
///
/// Automatic checks read the newest stable release only, so a prerelease never
/// pops up on its own. A dismissed version does not reopen the dialog, and
/// auto check off only refreshes the badge.
Future<void> maybeCheckForUpdates(
  BuildContext context,
  WidgetRef ref, {
  bool manual = false,
}) async {
  final UpdateController controller = ref.read(updateProvider.notifier);
  if (manual) {
    unawaited(_present(context, ref, manual: true));
    return;
  }

  final bool autoCheck = ref.read(updateProvider).settings.autoCheckEnabled;
  await controller.check();
  if (!context.mounted) return;

  final UpdateState state = ref.read(updateProvider);
  final ReleaseInfo? release = state.release;
  if (autoCheck &&
      state.phase == UpdatePhase.available &&
      release != null &&
      state.dismissedVersion != release.version) {
    unawaited(_present(context, ref, manual: false));
  }
}

Future<void> _present(
  BuildContext context,
  WidgetRef ref, {
  required bool manual,
}) {
  if (manual) {
    Future<void>.microtask(
      () => ref.read(updateProvider.notifier).check(includePrerelease: true),
    );
  }
  return showFloatingDialog<void>(
    context: context,
    child: const UpdateDialog(),
  );
}

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateState state = ref.watch(updateProvider);
    final UpdateController controller = ref.read(updateProvider.notifier);

    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) controller.dismiss();
      },
      child: AlertDialog(
        title: state.phase == UpdatePhase.available ? '发现新版本' : '检查更新',
        child: _buildContent(context, state, controller),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    UpdateState state,
    UpdateController controller,
  ) {
    final ColorScheme colors = ColorScheme.of(context);
    switch (state.phase) {
      case UpdatePhase.idle:
        return const SizedBox.shrink();
      case UpdatePhase.checking:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              ActivityIndicator(size: 18, color: colors.primary),
              const SizedBox(width: 10),
              Text(
                '正在检查更新...',
                style: TextStyle(
                  fontSize: 13.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      case UpdatePhase.error:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              state.error,
              style: TextStyle(
                fontSize: 13,
                height: 1.55,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _close(context),
                    child: const Text('关闭'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => controller.check(includePrerelease: true),
                    child: const Text('重试'),
                  ),
                ),
              ],
            ),
          ],
        );
      case UpdatePhase.upToDate:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                color: colors.onPrimaryContainer,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '已是最新版本',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '当前版本 v${state.currentVersion}',
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _close(context),
                child: const Text('知道了'),
              ),
            ),
          ],
        );
      case UpdatePhase.available:
        final ReleaseInfo? release = state.release;
        if (release == null) return const SizedBox.shrink();
        return _AvailableContent(release: release, state: state);
    }
  }

  void _close(BuildContext context) {
    Navigator.maybePop(context);
  }
}

class _AvailableContent extends ConsumerWidget {
  const _AvailableContent({required this.release, required this.state});

  final ReleaseInfo release;
  final UpdateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme colors = ColorScheme.of(context);
    final UpdateController controller = ref.read(updateProvider.notifier);
    final bool busy = state.isBusy;
    final String notes = release.notes.trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: <Widget>[
              _VersionRow(
                label: '当前版本',
                value: 'v${state.currentVersion}',
                valueColor: colors.onSurface,
              ),
              const SizedBox(height: 7),
              _VersionRow(
                label: '最新版本',
                value: 'v${release.displayVersion}',
                valueColor: colors.primary,
                bold: true,
                trailing: state.isPrerelease
                    ? _Tag(
                        label: '预发布',
                        background: colors.tertiaryContainer,
                        foreground: colors.onTertiaryContainer,
                      )
                    : null,
              ),
              const SizedBox(height: 7),
              _VersionRow(
                label: '适配安装包',
                value: _assetLabel(state),
                valueColor: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
        if (notes.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Text(
            '更新说明',
            style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: ReleaseNotesView(data: notes),
            ),
          ),
        ],
        if (state.downloadPhase != DownloadPhase.idle) ...<Widget>[
          const SizedBox(height: 14),
          _DownloadStatus(state: state),
        ],
        const SizedBox(height: 18),
        _actions(context, controller, busy),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    UpdateController controller,
    bool busy,
  ) {
    final bool hasAsset = state.asset != null;

    switch (state.downloadPhase) {
      case DownloadPhase.downloading:
        return OutlinedButton(
          onPressed: controller.cancelDownload,
          child: const Text('取消下载'),
        );
      case DownloadPhase.installing:
        return const SizedBox(
          height: 40,
          child: Center(child: Text('正在打开安装程序...')),
        );
      case DownloadPhase.failed:
        final bool retryInstall = state.downloadProgress == 1;
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.maybePop(context),
                child: const Text('关闭'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: retryInstall
                    ? controller.retryInstall
                    : controller.downloadAndInstall,
                child: Text(retryInstall ? '重新安装' : '重试'),
              ),
            ),
          ],
        );
      case DownloadPhase.idle:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : () => Navigator.maybePop(context),
                child: const Text('稍后'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: busy || !hasAsset
                    ? null
                    : controller.downloadAndInstall,
                child: Text(hasAsset ? '立即更新' : '暂无安装包'),
              ),
            ),
          ],
        );
    }
  }

  String _assetLabel(UpdateState state) {
    final ReleaseAsset? asset = state.asset;
    if (asset == null) return '该版本未提供安装包';
    final String name = asset.name.toLowerCase();
    final String chip = name.contains('universal')
        ? '通用包'
        : (state.deviceAbi.isEmpty ? '安装包' : state.deviceAbi);
    if (asset.size <= 0) return chip;
    return '$chip · ${_formatSize(asset.size)}';
  }
}

class _DownloadStatus extends StatelessWidget {
  const _DownloadStatus({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool failed = state.downloadPhase == DownloadPhase.failed;
    final double? progress = state.downloadProgress;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              failed ? '下载未完成' : '正在下载安装包',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              _statusText(state, progress),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: failed ? colors.error : colors.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: failed && progress == null ? 0 : progress,
          minHeight: 6,
          backgroundColor: colors.surfaceContainerHighest,
        ),
        if (failed && state.downloadError.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            state.downloadError,
            style: TextStyle(fontSize: 12, height: 1.5, color: colors.error),
          ),
        ],
      ],
    );
  }

  String _statusText(UpdateState state, double? progress) {
    if (state.downloadPhase == DownloadPhase.failed) return '失败';
    if (progress == null) return _formatSize(state.downloadedBytes);
    return '${(progress * 100).round()}%';
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.label,
    required this.value,
    required this.valueColor,
    this.bold = false,
    this.trailing,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool bold;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final Widget? extra = trailing;
    return Row(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
            color: valueColor,
          ),
        ),
        if (extra != null) ...<Widget>[const SizedBox(width: 6), extra],
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

String _formatSize(int bytes) {
  if (bytes <= 0) return '0 MB';
  final double mb = bytes / 1024 / 1024;
  if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}
