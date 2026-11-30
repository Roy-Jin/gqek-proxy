import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/services/native_service.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/ui/toast_service.dart';
import '../../../core/utils/error_message.dart';
import '../data/update_api.dart';
import '../domain/update_models.dart';

final NotifierProvider<UpdateController, UpdateState> updateProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

class UpdateController extends Notifier<UpdateState> {
  static const Duration _probeTimeout = Duration(milliseconds: 4000);
  static const Duration _pollInterval = Duration(milliseconds: 500);

  static final Dio _probeDio = Dio(
    BaseOptions(
      connectTimeout: _probeTimeout,
      sendTimeout: _probeTimeout,
      receiveTimeout: _probeTimeout,
      validateStatus: (int? _) => true,
    ),
  );

  UpdateApi get _api => ref.read(updateApiProvider);

  AppStorage get _storage => ref.read(appStorageProvider);

  CancelToken? _prepareToken;
  Timer? _pollTimer;
  List<String>? _abisCache;
  bool _disposed = false;

  /// Version whose ready prompt was already delivered in this session.
  String _readyPromptedVersion = '';

  /// Version of the APK currently waiting to be installed.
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
      final ReleaseAsset? asset = release.assetForAbi(abis);
      final bool newer = compareVersions(release.version, version) > 0;

      if (!newer) {
        _stopPolling();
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
    }
  }

  /// Download start shared by the automatic path and a manual retry.
  Future<void> download() async {
    final ReleaseInfo? release = state.release;
    if (release == null || state.downloadPhase == DownloadPhase.downloading) {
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
    await _startDownload(asset, release.version);
  }

  /// Opens the system installer for the downloaded APK.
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
          : '无法启动安装程序：$failure',
    );
  }

  /// Stops the running download and returns to the re-downloadable state.
  Future<void> cancelDownload() async {
    if (state.downloadPhase != DownloadPhase.downloading) return;
    // A restored download has no release metadata; re-check so the dialog can
    // offer a fresh download instead of going blank.
    final bool needsRelease = state.release == null;
    _prepareToken?.cancel();
    _prepareToken = null;
    _stopPolling();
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
    _stopPolling();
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
      state = state.copyWith(
        downloadPhase: DownloadPhase.downloading,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadedBytes: snapshot.downloaded,
        totalBytes: snapshot.total,
      );
      _startPolling(snapshot.fileName, snapshot.version);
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
      state = state.copyWith(
        downloadPhase: DownloadPhase.ready,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadProgress: 1,
        downloadedBytes: snapshot.total,
        // A finished APK from an earlier session is always announced.
        readyPrompt: true,
        totalBytes: snapshot.total,
      );
    }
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
      _stopPolling();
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
      state = state.copyWith(
        downloadPhase: DownloadPhase.downloading,
        fileName: snapshot.fileName,
        downloadedVersion: snapshot.version,
        downloadedBytes: snapshot.downloaded,
        totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
        downloadError: '',
      );
      _startPolling(snapshot.fileName, snapshot.version);
      return;
    }

    if (!autoDownload) {
      _stopPolling();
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
      state = state.copyWith(
        downloadPhase: DownloadPhase.idle,
        clearProgress: true,
        downloadedBytes: 0,
      );
      return;
    }
    await _startDownload(asset, release.version);
  }

  Future<void> _startDownload(ReleaseAsset asset, String version) async {
    if (_prepareToken != null) return;
    final CancelToken token = CancelToken();
    _prepareToken = token;
    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: asset.size,
      fileName: asset.name,
      downloadedVersion: version,
      downloadError: '',
      readyPrompt: false,
    );

    try {
      final String url = await _resolveDownloadUrl(
        asset.url,
        state.settings,
        token,
      );
      if (token.isCancelled) return;

      final StartDownloadResult result = await NativeService.startUpdateDownload(
        url: url,
        fileName: asset.name,
        version: version,
      );
      if (token.isCancelled) {
        if (result.isStarted) await NativeService.cancelUpdateDownload();
        return;
      }
      if (!result.isStarted) {
        state = state.copyWith(
          downloadPhase: DownloadPhase.failed,
          downloadError: result.error.isEmpty
              ? '无法启动下载，请稍后重试'
              : '无法启动下载：${result.error}',
        );
        return;
      }
      // Ask for the completion-notification permission after queueing, so the
      // system dialog cannot interfere with starting the download.
      await NativeService.requestNotificationPermission();
      _startPolling(asset.name, version);
    } finally {
      if (identical(_prepareToken, token)) _prepareToken = null;
    }
  }

  void _startPolling(String fileName, String version) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (Timer _) {
      unawaited(_pollOnce(fileName, version));
    });
  }

  Future<void> _pollOnce(String fileName, String version) async {
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (_disposed) return;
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
      _stopPolling();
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

    if (snapshot.isFailure || snapshot.status < 0) {
      _stopPolling();
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        downloadError: '下载失败，请检查网络后重试',
      );
      return;
    }

    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      downloadProgress: snapshot.progress,
      downloadedBytes: snapshot.downloaded,
      totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
    );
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

  void _applySettings(UpdateSettings settings) {
    state = state.copyWith(settings: settings);
    _storage.writeJson(AppStorage.updateSettingsKey, settings.toJson());
  }

  Future<String> _resolveDownloadUrl(
    String targetUrl,
    UpdateSettings settings,
    CancelToken token,
  ) async {
    final List<String> proxies = settings.orderedProxies;
    if (!settings.proxyEnabled || targetUrl.isEmpty || proxies.isEmpty) {
      return targetUrl;
    }
    for (final String proxy in proxies) {
      if (token.isCancelled) return targetUrl;
      if (_isInsecure(proxy, targetUrl)) continue;
      final String url = buildProxyUrl(proxy, targetUrl);
      if (await _probe(url, token)) return url;
    }
    return targetUrl;
  }

  /// HEAD first, then a ranged GET when HEAD is unsupported or blocked.
  Future<bool> _probe(String url, CancelToken token) async {
    int? readableStatus;
    try {
      final Response<dynamic> response = await _probeDio.head<dynamic>(
        url,
        cancelToken: token,
        options: Options(
          receiveTimeout: _probeTimeout,
          sendTimeout: _probeTimeout,
        ),
      );
      if (_usableStatus(response.statusCode)) return true;
      readableStatus = response.statusCode;
    } catch (_) {
      if (token.isCancelled) return false;
    }

    final bool retryWithGet =
        readableStatus == null ||
        readableStatus == 403 ||
        readableStatus == 405 ||
        readableStatus == 501;
    if (!retryWithGet) return false;

    try {
      final Response<ResponseBody> response = await _probeDio.get<ResponseBody>(
        url,
        cancelToken: token,
        options: Options(
          headers: <String, String>{'Range': 'bytes=0-1023'},
          responseType: ResponseType.stream,
          receiveTimeout: _probeTimeout,
          sendTimeout: _probeTimeout,
        ),
      );
      final ResponseBody? body = response.data;
      if (body != null) {
        await body.stream.listen(null).cancel();
      }
      return _usableStatus(response.statusCode);
    } catch (_) {
      return false;
    }
  }

  static bool _usableStatus(int? status) =>
      status != null && status >= 200 && status < 400;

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
