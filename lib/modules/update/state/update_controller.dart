import 'dart:async';
import 'dart:io' as io;

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/proxy_probe.dart';
import '../../../core/services/download_snapshot.dart';
import '../../../core/services/native_service.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/error_message.dart';
import '../data/update_api.dart';
import '../domain/update_models.dart';

final NotifierProvider<UpdateController, UpdateState> updateProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

/// Public GitHub profiles, keyed by login.
final githubProfileProvider =
    FutureProvider.family<GitHubProfile, String>(
      (Ref ref, String login) =>
          ref.watch(updateApiProvider).fetchUserProfile(login),
    );

/// One download line: a proxy URL or the original GitHub URL as a fallback.
class _DownloadCandidate {
  const _DownloadCandidate({required this.url, required this.proxy});

  final String url;

  /// Proxy prefix used for this line; empty for a direct connection.
  final String proxy;
}

class UpdateController extends Notifier<UpdateState> {
  static const Duration _probeTimeout = Duration(seconds: 3);
  static const Duration _probeBudget = Duration(milliseconds: 3200);
  static const Duration _pollInterval = Duration(milliseconds: 500);

  /// How long a line may stay silent before switching to the next one.
  static const Duration _startupTimeout = Duration(seconds: 10);

  /// How long a line may stall after it started receiving bytes.
  static const Duration _stallTimeout = Duration(seconds: 15);

  /// Grace period for the native downloader to expose its row.
  static const Duration _snapshotGrace = Duration(seconds: 3);

  UpdateApi get _api => ref.read(updateApiProvider);

  AppStorage get _storage => ref.read(appStorageProvider);

  CancelToken? _prepareToken;
  Timer? _pollTimer;
  List<String>? _abisCache;
  bool _disposed = false;

  List<_DownloadCandidate> _candidates = const <_DownloadCandidate>[];
  int _candidateIndex = 0;
  _DownloadCandidate? _activeCandidate;
  ReleaseInfo? _activeRelease;
  bool _giteeFallbackTried = false;
  DateTime? _attemptStartedAt;
  DateTime? _lastProgressAt;
  int _lastProgressBytes = -1;
  bool _switchingLine = false;
  bool _pollBusy = false;
  int _attemptGeneration = 0;

  /// How often the background-return check is allowed to hit the network.
  static const Duration _autoCheckInterval = Duration(minutes: 30);

  /// Version whose ready prompt was already delivered in this session.
  String _readyPromptedVersion = '';

  /// Set while a package restored at startup waits for the startup lookup.
  bool _restoredReadyAwaitingCheck = false;

  /// Last time any check ran; guards the throttled auto check.
  DateTime? _lastCheckAt;

  /// Version of the package currently waiting to be installed.
  String get _pendingVersion {
    if (state.downloadedVersion.isNotEmpty) return state.downloadedVersion;
    return state.release?.version ?? '';
  }

  @override
  UpdateState build() {
    ref.onDispose(() {
      _disposed = true;
      _stopPolling();
    });
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.updateSettingsKey);
    final UpdateSettings settings = UpdateSettings.fromJson(json);
    // Fill in what the native side already knows: the installed version and
    // any download that survived the previous session.
    Future<void>.microtask(_restoreState);
    return UpdateState(settings: settings);
  }

  void setAutoCheckEnabled(bool value) {
    _applySettings(state.settings.copyWith(autoCheckEnabled: value));
  }

  void setPrereleaseEnabled(bool value) {
    _applySettings(state.settings.copyWith(prereleaseEnabled: value));
  }

  void setProxyEnabled(bool value) {
    _applySettings(state.settings.copyWith(proxyEnabled: value));
  }

  void setProxyOrder(List<String> value) {
    _applySettings(state.settings.copyWith(proxyOrder: value));
  }

  void resetProxyOrder() {
    _applySettings(state.settings.copyWith(proxyOrder: const <String>[]));
  }

  /// Back to factory values, used by "restore all default settings".
  void resetSettings() {
    _applySettings(const UpdateSettings());
  }

  /// Looks up the newest release. [autoDownload] is true for the startup
  /// check only, which silently downloads a detected update; a manual check
  /// leaves the download to the dialog's "立即下载" action.
  Future<void> check({bool autoDownload = false}) async {
    if (state.phase == UpdatePhase.checking) return;
    if (state.downloadPhase == DownloadPhase.installing) return;
    state = state.copyWith(
      phase: UpdatePhase.checking,
      error: '',
      downloadError: '',
    );
    try {
      final String version = await NativeService.appVersion();
      if (version.isEmpty) {
        state = state.copyWith(
          phase: UpdatePhase.error,
          currentVersion: '',
          error: '无法获取应用版本',
        );
        return;
      }

      final List<String> abis = await _deviceAbis();
      final ReleaseInfo release = await _api.fetchLatest(
        includePrerelease: state.settings.prereleaseEnabled,
      );
      // Only a completed lookup consumes the throttle; a failed attempt retries
      // on the next resume instead of staying silent for the whole window.
      _lastCheckAt = DateTime.now();
      final ReleaseAsset? asset = await _pickAsset(release);
      final bool newer = compareVersions(release.version, version) > 0;

      if (!newer) {
        _attemptGeneration++;
        _resetAttempt();
        state = state.copyWith(
          currentVersion: version,
          release: release,
          asset: asset,
          clearAsset: asset == null,
          deviceAbi: abis.isEmpty ? '' : abis.first,
          totalBytes: asset?.size ?? 0,
          phase: UpdatePhase.upToDate,
          downloadPhase: DownloadPhase.idle,
          clearProgress: true,
          downloadedBytes: 0,
          fileName: '',
          downloadedVersion: '',
          readyPrompt: false,
        );
        return;
      }

      state = state.copyWith(
        currentVersion: version,
        release: release,
        asset: asset,
        clearAsset: asset == null,
        deviceAbi: abis.isEmpty ? '' : abis.first,
        totalBytes: asset?.size ?? 0,
        phase: UpdatePhase.available,
      );
      await _syncDownload(release, asset, autoDownload: autoDownload);
    } catch (error) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        error: errorMessage(error),
      );
    } finally {
      // A package restored at startup is announced once the lookup resolved.
      // An error must still prompt, otherwise the ready APK would be lost.
      if (_restoredReadyAwaitingCheck) {
        _restoredReadyAwaitingCheck = false;
        if (state.downloadPhase == DownloadPhase.ready &&
            !state.readyPrompt &&
            state.downloadedVersion != _readyPromptedVersion) {
          state = state.copyWith(readyPrompt: true);
        }
      }
    }
  }

  /// Download link for sharing the newest release. Honors the prerelease
  /// setting, prefers the package for this platform (the Windows installer on
  /// desktop, the APK matching the device ABI on Android), and routes the link
  /// through the fastest working proxy when acceleration is enabled (direct
  /// GitHub URL as the fallback).
  Future<String> shareLink() async {
    final ReleaseInfo release = await _api.fetchLatest(
      includePrerelease: state.settings.prereleaseEnabled,
    );
    final ReleaseAsset? asset = await _pickAsset(release);
    if (asset == null) {
      if (release.pageUrl.isEmpty) throw ApiException('未找到可分享的下载链接');
      return release.pageUrl;
    }
    if (release.source == ReleaseSource.gitee ||
        !state.settings.proxyEnabled) {
      return asset.url;
    }
    final CancelToken token = CancelToken();
    try {
      final List<_DownloadCandidate> candidates = await _buildCandidates(
        asset,
        release,
        token,
      );
      // Usable proxies come first, then the direct URL.
      return candidates.isEmpty ? asset.url : candidates.first.url;
    } finally {
      token.cancel();
    }
  }

  /// Re-checks when the app returns from the background. Throttled; it never
  /// disturbs an ongoing download, and a finished package is only replaced when
  /// a newer release exists so the user lands on the latest version directly.
  Future<void> autoCheckIfDue() async {
    if (!state.settings.autoCheckEnabled) return;
    if (state.phase == UpdatePhase.checking || state.isBusy) return;
    final DateTime? last = _lastCheckAt;
    if (last != null && DateTime.now().difference(last) < _autoCheckInterval) {
      return;
    }
    await check(autoDownload: true);
  }

  /// Entry point when the app comes back from the background. The native
  /// downloader keeps working while the UI is suspended, so sync with it first
  /// and announce a finished package before running the throttled check. A
  /// failed automatic download is retried right away instead of waiting for
  /// the throttle window.
  Future<void> onAppResume() async {
    await _syncBackgroundDownload();
    if (state.downloadPhase == DownloadPhase.failed &&
        state.settings.autoCheckEnabled) {
      await check(autoDownload: true);
      return;
    }
    await autoCheckIfDue();
  }

  /// Aligns the UI with a task that kept running in the background.
  Future<void> _syncBackgroundDownload() async {
    if (_disposed) return;
    // The controller is already driving this transfer; leave it alone.
    if (_prepareToken != null ||
        _pollBusy ||
        _switchingLine ||
        state.downloadPhase == DownloadPhase.installing) {
      return;
    }
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (_disposed || snapshot.fileName.isEmpty) return;

    if (snapshot.isSuccess) {
      _attemptGeneration++;
      _resetAttempt();
      // The installer may have replaced the app while the UI was suspended.
      final String installed = await NativeService.appVersion();
      if (_disposed) return;
      if (installed.isNotEmpty && installed != state.currentVersion) {
        state = state.copyWith(currentVersion: installed);
      }
      if (installed.isNotEmpty &&
          snapshot.version.isNotEmpty &&
          compareVersions(snapshot.version, installed) <= 0) {
        // The package was already installed; drop the leftover file.
        await NativeService.clearUpdateDownloads();
        if (state.downloadPhase == DownloadPhase.ready) {
          state = state.copyWith(
            downloadPhase: DownloadPhase.idle,
            clearProgress: true,
            downloadedBytes: 0,
            fileName: '',
            downloadedVersion: '',
            readyPrompt: false,
          );
        }
        return;
      }
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadProgress: 1,
        downloadedBytes: snapshot.total,
        totalBytes: snapshot.total,
        // Every return to the foreground re-offers a package that has not been
        // installed yet; dismissing only silences the current session.
        readyPrompt: true,
      );
      return;
    }

    if (!snapshot.isActive) return;
    if (state.downloadPhase == DownloadPhase.downloading &&
        state.fileName == snapshot.fileName) {
      // The existing poll loop still owns this task; just refresh progress.
      state = state.copyWith(
        downloadProgress: snapshot.progress,
        downloadedBytes: snapshot.downloaded,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
      );
      if (_pollTimer == null) {
        _beginAttemptWindow();
        _startPolling(_attemptGeneration, snapshot.fileName, snapshot.version);
      }
      return;
    }
    _attemptGeneration++;
    _beginAttemptWindow();
    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      fileName: snapshot.fileName,
      downloadedVersion: snapshot.version,
      downloadProgress: snapshot.progress,
      downloadedBytes: snapshot.downloaded,
      totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
      downloadError: '',
    );
    _startPolling(_attemptGeneration, snapshot.fileName, snapshot.version);
  }

  /// Download start shared by the automatic path and a manual retry.
  Future<void> download() async {
    final ReleaseInfo? release = state.release;
    if (release == null || state.isBusy) {
      return;
    }
    final ReleaseAsset? asset = state.asset;
    if (asset == null || asset.url.isEmpty) {
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        downloadError: '该版本未提供可用的安装包',
      );
      return;
    }
    await _startDownload(release, asset);
  }

  /// Opens the system installer for the downloaded package.
  Future<void> install() async {
    final String fileName = state.fileName.isNotEmpty
        ? state.fileName
        : (state.asset?.name ?? '');
    if (fileName.isEmpty || state.downloadPhase == DownloadPhase.installing) {
      return;
    }
    state = state.copyWith(downloadPhase: DownloadPhase.installing);
    final String? failure = await NativeService.installUpdate(fileName);
    if (failure == null) {
      ToastService.info('已启动安装程序，请按提示完成更新');
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        readyPrompt: false,
      );
      return;
    }
    if (failure == 'file_not_found') {
      // Drop the stale native record so the missing APK is not offered again.
      await NativeService.clearUpdateDownloads();
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        clearProgress: true,
        downloadedBytes: 0,
        fileName: '',
        downloadedVersion: '',
        downloadError: '安装包已失效，请重新下载',
      );
      return;
    }
    state = state.copyWith(
      downloadPhase: DownloadPhase.failed,
      downloadError: failure == 'permission_required'
          ? '请允许“安装未知应用”后重新点击安装'
          : failure == 'elevation_cancelled'
          ? '已取消管理员权限确认，请重新点击安装'
          : '无法启动安装程序：$failure',
    );
  }

  /// Stops the running download and returns to the re-downloadable state.
  Future<void> cancelDownload() async {
    final DownloadPhase phase = state.downloadPhase;
    if (phase != DownloadPhase.downloading &&
        phase != DownloadPhase.preparing) {
      return;
    }
    // A restored download has no release metadata; re-check so the dialog can
    // offer a fresh download instead of going blank.
    final bool needsRelease = state.release == null;
    _prepareToken?.cancel();
    _prepareToken = null;
    _attemptGeneration++;
    _resetAttempt();
    await NativeService.cancelUpdateDownload();
    if (_disposed) return;
    state = state.copyWith(
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: state.asset?.size ?? 0,
      fileName: '',
      downloadedVersion: '',
      downloadError: '',
      readyPrompt: false,
    );
    ToastService.info('已取消下载');
    if (needsRelease) unawaited(check());
  }

  /// Dialog close: only closes the prompt. A running download keeps going in
  /// the background and is not cancelled here.
  void dismiss() {
    if (state.downloadPhase == DownloadPhase.ready) {
      _readyPromptedVersion = _pendingVersion;
    }
    state = state.copyWith(readyPrompt: false);
  }

  /// Marks the install prompt as delivered so it does not pop up again.
  void markReadyPromptShown() {
    if (!state.readyPrompt) return;
    _readyPromptedVersion = _pendingVersion;
    state = state.copyWith(readyPrompt: false);
  }

  /// Delete leftover APKs. Returns the number removed, or -1 while busy.
  Future<int> clearDownloads() async {
    if (state.isBusy) return -1;
    _attemptGeneration++;
    _resetAttempt();
    await NativeService.cancelUpdateDownload();
    final int removed = await NativeService.clearUpdateDownloads();
    state = state.copyWith(
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: state.asset?.size ?? 0,
      fileName: '',
      downloadedVersion: '',
      downloadError: '',
      readyPrompt: false,
    );
    return removed;
  }

  Future<void> _restoreState() async {
    final String version = await NativeService.appVersion();
    if (_disposed) return;
    if (version.isNotEmpty && state.currentVersion.isEmpty) {
      state = state.copyWith(currentVersion: version);
    }
    await _restoreDownload();
  }

  Future<void> _restoreDownload() async {
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (_disposed || snapshot.fileName.isEmpty) return;
    if (snapshot.isActive) {
      // Unknown line after a restart: poll but do not rotate candidates.
      _attemptGeneration++;
      _resetAttempt();
      _beginAttemptWindow();
      state = state.copyWith(
        downloadPhase: DownloadPhase.downloading,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadedBytes: snapshot.downloaded,
        totalBytes: snapshot.total,
      );
      _startPolling(_attemptGeneration, snapshot.fileName, snapshot.version);
      return;
    }
    if (snapshot.isSuccess) {
      final String installed = state.currentVersion;
      if (installed.isNotEmpty &&
          snapshot.version.isNotEmpty &&
          compareVersions(snapshot.version, installed) <= 0) {
        // The package was already installed; drop the leftover file.
        await NativeService.clearUpdateDownloads();
        return;
      }
      final bool defer = _deferRestoredPrompt();
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadProgress: 1,
        downloadedBytes: snapshot.total,
        totalBytes: snapshot.total,
        readyPrompt:
            state.readyPrompt ||
            (!defer && snapshot.version != _readyPromptedVersion),
      );
    }
  }

  /// True when a restored package should wait for the startup lookup, which is
  /// either running or about to start. A finished or failed lookup announces
  /// immediately instead.
  bool _deferRestoredPrompt() {
    if (!state.settings.autoCheckEnabled) return false;
    final UpdatePhase phase = state.phase;
    if (phase != UpdatePhase.idle && phase != UpdatePhase.checking) {
      return false;
    }
    if (state.downloadPhase != DownloadPhase.idle) return false;
    _restoredReadyAwaitingCheck = true;
    return true;
  }

  /// Aligns the UI with what the native downloader already holds. Only the
  /// automatic path starts a fresh download on its own.
  Future<void> _syncDownload(
    ReleaseInfo release,
    ReleaseAsset? asset, {
    required bool autoDownload,
  }) async {
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (_disposed) return;
    final bool sameVersion =
        snapshot.fileName.isNotEmpty && snapshot.version == release.version;

    if (sameVersion && snapshot.isSuccess) {
      _attemptGeneration++;
      _resetAttempt();
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadProgress: 1,
        downloadedBytes: snapshot.total > 0
            ? snapshot.total
            : state.downloadedBytes,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
        downloadError: '',
        readyPrompt: release.version != _readyPromptedVersion,
      );
      return;
    }

    if (sameVersion && snapshot.isActive) {
      // Unknown line after a restart: poll but do not rotate candidates.
      _attemptGeneration++;
      _resetAttempt();
      _beginAttemptWindow();
      state = state.copyWith(
        downloadPhase: DownloadPhase.downloading,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadedBytes: snapshot.downloaded,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
        downloadError: '',
      );
      _startPolling(_attemptGeneration, snapshot.fileName, snapshot.version);
      return;
    }

    if (!autoDownload) {
      _attemptGeneration++;
      _resetAttempt();
      if (snapshot.isActive) await NativeService.cancelUpdateDownload();
      state = state.copyWith(
        downloadPhase: DownloadPhase.idle,
        clearProgress: true,
        downloadedBytes: 0,
        fileName: '',
        downloadedVersion: '',
        downloadError: '',
        readyPrompt: false,
      );
      return;
    }

    if (asset == null || asset.url.isEmpty) {
      _attemptGeneration++;
      _resetAttempt();
      state = state.copyWith(
        downloadPhase: DownloadPhase.idle,
        clearProgress: true,
        downloadedBytes: 0,
      );
      return;
    }
    await _startDownload(release, asset);
  }

  Future<void> _startDownload(ReleaseInfo release, ReleaseAsset asset) async {
    if (_prepareToken != null) return;
    final CancelToken token = CancelToken();
    _prepareToken = token;
    _resetAttempt();
    _activeRelease = release;
    final int generation = ++_attemptGeneration;
    state = state.copyWith(
      downloadPhase: DownloadPhase.preparing,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: asset.size,
      fileName: asset.name,
      downloadedVersion: release.version,
      downloadError: '',
      readyPrompt: false,
    );

    try {
      final List<_DownloadCandidate> candidates = await _buildCandidates(
        asset,
        release,
        token,
      );
      if (token.isCancelled || _isStale(generation)) return;
      if (candidates.isEmpty) {
        state = state.copyWith(
          downloadPhase: DownloadPhase.failed,
          downloadError: '该版本未提供可用的安装包',
        );
        return;
      }
      _candidates = candidates;
      _candidateIndex = 0;
      await _beginCandidate(generation, token);
    } finally {
      if (identical(_prepareToken, token)) _prepareToken = null;
    }
  }

  /// Queues the current candidate in the native downloader and starts polling.
  Future<void> _beginCandidate(int generation, [CancelToken? token]) async {
    if (_isStale(generation) || _candidates.isEmpty) return;
    final ReleaseAsset? asset = state.asset;
    if (asset == null) {
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        downloadError: '该版本未提供可用的安装包',
      );
      return;
    }

    final _DownloadCandidate candidate = _candidates[_candidateIndex];
    _activeCandidate = candidate;
    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: asset.size,
      downloadError: '',
    );

    final String version = state.downloadedVersion;
    final StartDownloadResult result = await NativeService.startUpdateDownload(
      url: candidate.url,
      fileName: asset.name,
      version: version,
    );
    final bool cancelled = token?.isCancelled ?? false;
    if (cancelled || _isStale(generation)) {
      if (result.isStarted) await NativeService.cancelUpdateDownload();
      return;
    }
    if (!result.isStarted) {
      await _nextCandidate(generation, error: result.error);
      return;
    }

    _beginAttemptWindow();
    _startPolling(generation, asset.name, version);
    // Ask for the completion-notification permission after queueing, so the
    // system dialog cannot interfere with starting the download.
    await NativeService.requestNotificationPermission();
  }

  /// Switches to the next line; fails only after every candidate was tried.
  Future<void> _nextCandidate(int generation, {String error = ''}) async {
    if (_switchingLine || _isStale(generation)) return;
    _switchingLine = true;
    try {
      _stopPolling();
      await NativeService.cancelUpdateDownload();
      if (_isStale(generation)) return;

      if (_candidateIndex + 1 >= _candidates.length) {
        if (await _appendGiteeFallback(generation)) {
          if (_isStale(generation)) return;
          _candidateIndex++;
          await _beginCandidate(generation);
          return;
        }
        if (_isStale(generation)) return;
        final String message;
        if (_candidates.isEmpty) {
          message = '下载失败，请检查网络后重试';
        } else if (error.isNotEmpty) {
          message = '无法启动下载：$error';
        } else {
          message = '所有下载线路均不可用，请检查网络后重试';
        }
        state = state.copyWith(
          downloadPhase: DownloadPhase.failed,
          downloadError: message,
        );
        return;
      }
      _candidateIndex++;
      await _beginCandidate(generation);
    } finally {
      _switchingLine = false;
    }
  }

  void _startPolling(int generation, String fileName, String version) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (Timer _) {
      unawaited(_pollOnce(generation, fileName, version));
    });
  }

  Future<void> _pollOnce(
    int generation,
    String fileName,
    String version,
  ) async {
    if (_pollBusy) return;
    _pollBusy = true;
    try {
      await _handlePoll(generation, fileName, version);
    } finally {
      _pollBusy = false;
    }
  }

  Future<void> _handlePoll(
    int generation,
    String fileName,
    String version,
  ) async {
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (_isStale(generation)) return;
    // A cancel clears the phase; drop progress that arrives afterwards.
    if (state.downloadPhase != DownloadPhase.downloading) {
      _stopPolling();
      return;
    }

    if (snapshot.fileName.isNotEmpty && snapshot.fileName != fileName) {
      _stopPolling();
      return;
    }

    if (snapshot.isSuccess) {
      _rememberWinner(_activeCandidate);
      _resetAttempt();
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        downloadProgress: 1,
        downloadedBytes: snapshot.total > 0
            ? snapshot.total
            : state.downloadedBytes,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
        fileName: fileName,
        downloadedVersion: version,
        downloadError: '',
        // A freshly finished download always gets announced.
        readyPrompt: true,
      );
      return;
    }

    if (snapshot.status == DownloadSnapshot.failed) {
      unawaited(_nextCandidate(generation));
      return;
    }

    final DateTime now = DateTime.now();
    final bool foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    // Time spent in the background must not count against a line: the system
    // throttles the app while the native download keeps running.
    if (!foreground) _beginAttemptWindow();
    final DateTime startedAt = _attemptStartedAt ?? now;
    final int downloaded = snapshot.downloaded;

    if (snapshot.status == DownloadSnapshot.paused) {
      // The system pauses transfers waiting for a network and resumes them on
      // its own, so a pause is neither a stall nor a dead line.
      _trackProgress(downloaded, now);
      state = state.copyWith(
        downloadPhase: DownloadPhase.downloading,
        downloadedBytes: downloaded,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
      );
      return;
    }

    // The native row may briefly be missing right after enqueueing; a hidden
    // download also drops its row when it finishes, so wait before judging.
    if (snapshot.status < 0) {
      if (foreground && now.difference(startedAt) >= _snapshotGrace) {
        unawaited(_nextCandidate(generation));
      }
      return;
    }

    _trackProgress(downloaded, now);
    final DateTime anchor = _lastProgressAt ?? startedAt;
    final Duration idle = now.difference(anchor);
    final Duration limit = downloaded > 0 ? _stallTimeout : _startupTimeout;
    if (foreground && idle >= limit) {
      // The line accepted the request but never delivered the package.
      unawaited(_nextCandidate(generation));
      return;
    }

    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      downloadProgress: snapshot.progress,
      downloadedBytes: downloaded,
      totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
    );
  }

  void _trackProgress(int downloaded, DateTime now) {
    if (downloaded > _lastProgressBytes) {
      _lastProgressBytes = downloaded;
      if (downloaded > 0) _lastProgressAt = now;
    }
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<List<String>> _deviceAbis() async {
    final List<String>? cached = _abisCache;
    if (cached != null) return cached;
    final List<String> abis = await NativeService.supportedAbis();
    _abisCache = abis;
    return abis;
  }

  /// Picks the installable package for this platform: the Windows setup exe on
  /// desktop, the APK matching the device ABI on Android.
  Future<ReleaseAsset?> _pickAsset(ReleaseInfo release) async {
    if (io.Platform.isWindows) return release.assetForWindows();
    return release.assetForAbi(await _deviceAbis());
  }

  void _applySettings(UpdateSettings settings) {
    state = state.copyWith(settings: settings);
    _storage.writeJson(AppStorage.updateSettingsKey, settings.toJson());
  }

  /// Builds the line order. With acceleration enabled the order is Gitee mirror,
  /// GitHub proxies (fastest usable first, then timeouts), and the direct GitHub
  /// URL last. Without acceleration only the direct URL is used. Gitee assets
  /// always download directly.
  Future<List<_DownloadCandidate>> _buildCandidates(
    ReleaseAsset asset,
    ReleaseInfo release,
    CancelToken token,
  ) async {
    final _DownloadCandidate direct = _DownloadCandidate(
      url: asset.url,
      proxy: '',
    );
    if (release.source == ReleaseSource.gitee) {
      return <_DownloadCandidate>[direct];
    }
    final UpdateSettings settings = state.settings;
    if (!settings.proxyEnabled) return <_DownloadCandidate>[direct];

    final Future<ReleaseAsset?> giteeFuture = _resolveGiteeAsset(release, asset);
    final List<_DownloadCandidate> proxies = <_DownloadCandidate>[];
    for (final String proxy in settings.orderedProxies) {
      if (_isInsecure(proxy, asset.url)) continue;
      proxies.add(
        _DownloadCandidate(
          url: buildProxyUrl(proxy, asset.url),
          proxy: proxy,
        ),
      );
    }

    List<_DownloadCandidate> proxyCandidates = const <_DownloadCandidate>[];
    if (proxies.isNotEmpty) {
      final Map<String, ProxyProbeResult> results =
          <String, ProxyProbeResult>{};
      final CancelToken probeToken = CancelToken();
      try {
        await Future.wait<void>(
          proxies.map((_DownloadCandidate candidate) async {
            try {
              results[candidate.proxy] = await probeProxy(
                candidate.proxy,
                asset.url,
                timeout: _probeTimeout,
                cancelToken: probeToken,
              );
            } on DioException catch (error) {
              if (CancelToken.isCancel(error)) return;
              results[candidate.proxy] = ProxyProbeResult(
                proxy: candidate.proxy,
                url: candidate.url,
                status: ProxyProbeStatus.unavailable,
                durationMs: 0,
                reason: error.message,
              );
            }
          }),
        ).timeout(_probeBudget);
      } on TimeoutException {
        // Keep whatever finished within the budget; the rest rank as unknown.
      } finally {
        probeToken.cancel();
      }
      if (token.isCancelled) return const <_DownloadCandidate>[];

      final List<_DownloadCandidate> usable =
          proxies.where((_DownloadCandidate c) {
            return results[c.proxy]?.status == ProxyProbeStatus.available;
          }).toList()..sort((_DownloadCandidate a, _DownloadCandidate b) {
            final int speedA = results[a.proxy]?.bytesPerSecond ?? 0;
            final int speedB = results[b.proxy]?.bytesPerSecond ?? 0;
            return speedB.compareTo(speedA);
          });
      final List<_DownloadCandidate> slow = proxies
          .where((_DownloadCandidate c) {
            final ProxyProbeStatus? status = results[c.proxy]?.status;
            return status == null || status == ProxyProbeStatus.timeout;
          })
          .toList(growable: false);
      proxyCandidates = <_DownloadCandidate>[...usable, ...slow];
    }

    final ReleaseAsset? giteeAsset = await giteeFuture;
    if (token.isCancelled) return const <_DownloadCandidate>[];
    final List<_DownloadCandidate> candidates = <_DownloadCandidate>[];
    if (giteeAsset != null && giteeAsset.url.isNotEmpty) {
      _giteeFallbackTried = true;
      candidates.add(_DownloadCandidate(url: giteeAsset.url, proxy: ''));
    }
    return <_DownloadCandidate>[...candidates, ...proxyCandidates, direct];
  }

  Future<ReleaseAsset?> _resolveGiteeAsset(
    ReleaseInfo release,
    ReleaseAsset asset,
  ) async {
    try {
      return await _api.fetchGiteeAsset(tag: release.tag, name: asset.name);
    } catch (_) {
      return null;
    }
  }

  /// Appends the Gitee mirror asset as the last resort once every GitHub line
  /// has failed.
  Future<bool> _appendGiteeFallback(int generation) async {
    if (_giteeFallbackTried) return false;
    _giteeFallbackTried = true;
    final ReleaseInfo? release = _activeRelease;
    final ReleaseAsset? asset = state.asset;
    if (release == null || asset == null) return false;
    if (release.source == ReleaseSource.gitee) return false;

    final ReleaseAsset? fallback = await _resolveGiteeAsset(release, asset);
    if (fallback == null || fallback.url.isEmpty || _isStale(generation)) {
      return false;
    }
    _candidates = <_DownloadCandidate>[
      ..._candidates,
      _DownloadCandidate(url: fallback.url, proxy: ''),
    ];
    return true;
  }

  /// Promotes the proxy that actually finished a download.
  void _rememberWinner(_DownloadCandidate? candidate) {
    final String proxy = candidate?.proxy ?? '';
    if (proxy.isEmpty) return;
    final List<String> current = state.settings.orderedProxies;
    if (current.isNotEmpty && current.first == proxy) return;
    final List<String> next = <String>[
      proxy,
      ...current.where((String item) => item != proxy),
    ];
    _applySettings(state.settings.copyWith(proxyOrder: next));
  }

  void _beginAttemptWindow() {
    _attemptStartedAt = DateTime.now();
    _lastProgressAt = null;
    _lastProgressBytes = -1;
  }

  bool _isStale(int generation) =>
      _disposed || generation != _attemptGeneration;

  void _resetAttempt() {
    _stopPolling();
    _candidates = const <_DownloadCandidate>[];
    _candidateIndex = 0;
    _activeCandidate = null;
    _activeRelease = null;
    _giteeFallbackTried = false;
    _attemptStartedAt = null;
    _lastProgressAt = null;
    _lastProgressBytes = -1;
    _switchingLine = false;
  }

  /// HTTPS targets cannot load an http:// proxy on Android as well.
  static bool _isInsecure(String proxy, String targetUrl) {
    final String scheme = Uri.tryParse(targetUrl)?.scheme ?? '';
    return scheme == 'https' && proxy.startsWith('http://');
  }
}

/// Small wrapper so the about page can show the badge without extra state.
final Provider<bool> hasUpdateProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(updateProvider.select((UpdateState value) => value.hasUpdate)),
);
