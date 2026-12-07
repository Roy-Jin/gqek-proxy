import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../core/ui/app_glyphs.dart';
import '../../../core/ui/design/design.dart';
import '../domain/update_models.dart';
import '../state/update_controller.dart';
import 'widgets/release_notes_view.dart';

/// True while an update dialog is on screen, so the completion prompt does not
/// stack a second copy on top.
bool _updateDialogOpen = false;

/// Cancelling is irreversible for the current transfer, so it asks first.
Future<void> _confirmCancelDownload(
  BuildContext context,
  UpdateController controller,
) async {
  final bool confirmed = await showAppConfirm(
    context,
    title: '取消下载',
    message: '取消后本次下载进度将丢失，需要重新下载安装包。',
    confirmText: '取消下载',
    cancelText: '继续下载',
    danger: true,
  );
  if (!confirmed) return;
  await controller.cancelDownload();
}

/// Startup/manual entry. The automatic path runs only when "启动时自动检查更新"
/// is on: it downloads any update silently and never opens a dialog on
/// detection — the ready prompt appears once the APK has finished downloading.
/// A manual check never starts the download; the dialog offers "立即下载".
Future<void> maybeCheckForUpdates(
  BuildContext context,
  WidgetRef ref, {
  bool manual = false,
}) async {
  if (manual) {
    unawaited(showUpdateDialog(context, check: true));
    return;
  }
  if (!ref.read(updateProvider).settings.autoCheckEnabled) return;

  await ref.read(updateProvider.notifier).check(autoDownload: true);
}

/// Opens the shared update dialog. [check] also starts a fresh lookup, used by
/// the manual "检查更新" entry so progress and results live in one dialog.
Future<void> showUpdateDialog(
  BuildContext context, {
  bool check = false,
}) async {
  if (_updateDialogOpen) return;
  _updateDialogOpen = true;
  if (check) {
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    Future<void>.microtask(
      () => container.read(updateProvider.notifier).check(),
    );
  }
  try {
    await showFloatingDialog<void>(
      context: context,
      child: const UpdateDialog(),
    );
  } finally {
    _updateDialogOpen = false;
  }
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
        title: _titleFor(state),
        child: _buildContent(context, state, controller),
      ),
    );
  }

  String _titleFor(UpdateState state) {
    if (state.downloadPhase == DownloadPhase.ready) return '新版本已准备好';
    if (state.downloadPhase == DownloadPhase.preparing) return '正在准备下载';
    if (state.downloadPhase == DownloadPhase.downloading) return '正在下载更新';
    if (state.phase != UpdatePhase.available) return '检查更新';
    return '发现新版本';
  }

  Widget _buildContent(
    BuildContext context,
    UpdateState state,
    UpdateController controller,
  ) {
    final ColorScheme colors = ColorScheme.of(context);
    switch (state.phase) {
      case UpdatePhase.idle:
        // A download restored from an earlier session has no release yet, but
        // its progress still needs a surface.
        if (state.downloadPhase != DownloadPhase.idle) {
          return _ProgressContent(state: state);
        }
        return const SizedBox.shrink();
      case UpdatePhase.checking:
        // Keep an ongoing download or a ready APK visible while re-checking.
        if (state.downloadPhase != DownloadPhase.idle) {
          return _progressView(state);
        }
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
        // A failed check must not hide a package that is already downloaded.
        if (state.downloadPhase != DownloadPhase.idle) {
          return _progressView(state);
        }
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
                    onPressed: controller.check,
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
              child: GlyphIcon(
                AppGlyphs.check,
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

  /// Download-focused view, with release details when they are known.
  Widget _progressView(UpdateState state) {
    final ReleaseInfo? release = state.release;
    if (release == null) return _ProgressContent(state: state);
    return _AvailableContent(release: release, state: state);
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
    final String notes = _dialogNotes(release.notes);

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
            ],
          ),
        ),
        if (notes.isNotEmpty)
          _ReleaseNotesSection(notes: notes),
        if (state.downloadPhase != DownloadPhase.idle) ...<Widget>[
          const SizedBox(height: 14),
          _DownloadStatus(state: state),
        ],
        const SizedBox(height: 18),
        _actions(context, controller),
      ],
    );
  }

  Widget _actions(BuildContext context, UpdateController controller) {
    final bool hasAsset = state.asset != null;
    void close() => Navigator.maybePop(context);

    switch (state.downloadPhase) {
      case DownloadPhase.preparing:
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: controller.cancelDownload,
            child: const Text('取消'),
          ),
        );
      case DownloadPhase.downloading:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: () => _confirmCancelDownload(context, controller),
                child: const Text('取消下载'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: close,
                child: const Text('后台下载'),
              ),
            ),
          ],
        );
      case DownloadPhase.ready:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: close,
                child: const Text('稍后更新'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: controller.install,
                child: const Text('立即安装'),
              ),
            ),
          ],
        );
      case DownloadPhase.installing:
        return const SizedBox(
          height: 40,
          child: Center(child: Text('正在打开安装程序...')),
        );
      case DownloadPhase.failed:
        final bool downloaded =
            state.downloadProgress == 1 && state.fileName.isNotEmpty;
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: close,
                child: const Text('关闭'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: downloaded ? controller.install : controller.download,
                child: Text(downloaded ? '重新安装' : '重试'),
              ),
            ),
          ],
        );
      case DownloadPhase.idle:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: close,
                child: const Text('暂不更新'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: hasAsset ? controller.download : null,
                child: Text(hasAsset ? '立即下载' : '暂无安装包'),
              ),
            ),
          ],
        );
    }
  }
}

/// Release notes cut down to the change list: the install-package table and
/// checksum notes are noise inside the update dialog.
String _dialogNotes(String notes) {
  final List<String> lines = notes.trim().split('\n');
  final int cut = lines.indexWhere(
    (String line) => line.trim().startsWith('## 安装包'),
  );
  final String body = cut < 0 ? notes : lines.take(cut).join('\n');
  return body.trim();
}

/// Collapsible release notes; kept closed so the dialog stays compact.
class _ReleaseNotesSection extends StatefulWidget {
  const _ReleaseNotesSection({required this.notes});

  final String notes;

  @override
  State<_ReleaseNotesSection> createState() => _ReleaseNotesSectionState();
}

class _ReleaseNotesSectionState extends State<_ReleaseNotesSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PressSurface(
            fill: const Color(0x00000000),
            shape: AppShape.all(AppRadii.sm),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: <Widget>[
                Text(
                  '更新说明',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  _expanded ? '收起' : '展开',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: GlyphIcon(
                    AppGlyphs.chevronDown,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(
                constraints: const BoxConstraints(maxHeight: 180),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: ReleaseNotesView(data: widget.notes),
                ),
              ),
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }
}

/// Progress-only surface for a download restored without release metadata.
class _ProgressContent extends ConsumerWidget {
  const _ProgressContent({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme colors = ColorScheme.of(context);
    final UpdateController controller = ref.read(updateProvider.notifier);
    final String version = state.downloadedVersion;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (version.isNotEmpty) ...<Widget>[
          Text(
            '版本 v$version',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 12),
        ],
        _DownloadStatus(state: state),
        const SizedBox(height: 18),
        _actions(context, controller),
      ],
    );
  }

  Widget _actions(BuildContext context, UpdateController controller) {
    void close() => Navigator.maybePop(context);

    switch (state.downloadPhase) {
      case DownloadPhase.ready:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: close,
                child: const Text('稍后更新'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: controller.install,
                child: const Text('立即安装'),
              ),
            ),
          ],
        );
      case DownloadPhase.installing:
        return const SizedBox(
          height: 40,
          child: Center(child: Text('正在打开安装程序...')),
        );
      case DownloadPhase.failed:
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: close,
            child: const Text('关闭'),
          ),
        );
      case DownloadPhase.preparing:
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: controller.cancelDownload,
            child: const Text('取消'),
          ),
        );
      case DownloadPhase.downloading:
        return Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: () => _confirmCancelDownload(context, controller),
                child: const Text('取消下载'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: close,
                child: const Text('后台下载'),
              ),
            ),
          ],
        );
      case DownloadPhase.idle:
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: close,
            child: const Text('后台下载'),
          ),
        );
    }
  }
}

class _DownloadStatus extends StatelessWidget {
  const _DownloadStatus({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final DownloadPhase phase = state.downloadPhase;
    final bool failed = phase == DownloadPhase.failed;
    final bool ready = phase == DownloadPhase.ready;
    final bool preparing = phase == DownloadPhase.preparing;
    final double? progress = state.downloadProgress;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              preparing
                  ? '正在选择下载线路'
                  : failed
                  ? '下载未完成'
                  : (ready ? '安装包已下载完成' : '正在后台下载安装包'),
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              _statusText(state, progress, ready),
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
          value: preparing ? null : (failed && progress == null ? 0 : progress),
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

  String _statusText(UpdateState state, double? progress, bool ready) {
    if (state.downloadPhase == DownloadPhase.preparing) return '准备中';
    if (ready) return '已完成';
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
