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

  @override
  UpdateState build() {
    ref.onDispose(_stopPolling);
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.updateSettingsKey);
    final UpdateSettings settings = UpdateSettings.fromJson(json);
    return UpdateState(
      settings: settings,
      dismissedVersion: settings.dismissedVersion,
    );
  }

  void setAutoCheckEnabled(bool value) {
    _applySettings(state.settings.copyWith(autoCheckEnabled: value));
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

  /// [includePrerelease] is only true for user-initiated checks, so a beta
  /// never reaches the automatic startup reminder.
  Future<void> check({bool includePrerelease = false}) async {
    if (state.phase == UpdatePhase.checking || state.isBusy) return;
    state = state.copyWith(
      phase: UpdatePhase.checking,
      error: '',
      downloadError: '',
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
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
        includePrerelease: includePrerelease,
      );
      final ReleaseAsset? asset = release.assetForAbi(abis);
      final bool newer = compareVersions(release.version, version) > 0;
      state = state.copyWith(
        currentVersion: version,
        release: release,
        asset: asset,
        clearAsset: asset == null,
        deviceAbi: abis.isEmpty ? '' : abis.first,
        totalBytes: asset?.size ?? 0,
        phase: newer ? UpdatePhase.available : UpdatePhase.upToDate,
      );
    } catch (error) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        error: errorMessage(error),
      );
    }
  }

  /// "稍后" / dialog close: stop anything in flight and remember the version.
  void dismiss() {
    // Keep a finished APK while the installer reads it.
    if (state.downloadPhase == DownloadPhase.downloading) {
      _cancelInFlight();
    } else {
      _stopPolling();
    }
    final ReleaseInfo? release = state.release;
    final bool available = state.phase == UpdatePhase.available;
    final UpdateSettings settings =
        available && release != null && release.version != state.dismissedVersion
        ? state.settings.copyWith(dismissedVersion: release.version)
        : state.settings;
    state = state.copyWith(
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
      downloadedBytes: 0,
      downloadError: '',
      dismissedVersion: settings.dismissedVersion,
      settings: settings,
    );
    _storage.writeJson(AppStorage.updateSettingsKey, settings.toJson());
  }

  void cancelDownload() {
    _cancelInFlight();
    state = state.copyWith(
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
      downloadedBytes: 0,
      downloadError: '',
    );
  }

  /// Delete leftover APKs. Returns the number removed, or -1 while busy.
  Future<int> clearDownloads() async {
    if (state.isBusy) return -1;
    final int removed = await NativeService.clearUpdateDownloads();
    state = state.copyWith(
      downloadPhase: DownloadPhase.idle,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: state.asset?.size ?? 0,
      downloadError: '',
    );
    return removed;
  }

  /// Download the APK with the native downloader, then open the installer.
  Future<void> downloadAndInstall() async {
    final ReleaseInfo? release = state.release;
    final ReleaseAsset? asset = state.asset;
    if (release == null || state.isBusy) return;
    if (asset == null || asset.url.isEmpty) {
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        downloadError: '该版本未提供可用的安装包',
      );
      return;
    }

    final CancelToken token = CancelToken();
    _prepareToken = token;
    state = state.copyWith(
      downloadPhase: DownloadPhase.downloading,
      clearProgress: true,
      downloadedBytes: 0,
      totalBytes: asset.size,
      downloadError: '',
    );

    try {
      final String url = await _resolveDownloadUrl(
        asset.url,
        state.settings,
        token,
      );
      if (token.isCancelled) return;

      final int? id = await NativeService.startUpdateDownload(
        url: url,
        fileName: asset.name,
      );
      if (token.isCancelled) {
        if (id != null) await NativeService.cancelUpdateDownload();
        return;
      }
      if (id == null) {
        state = state.copyWith(
          downloadPhase: DownloadPhase.failed,
          downloadError: '无法启动下载，请稍后重试',
        );
        return;
      }
      _startPolling(asset);
    } finally {
      if (identical(_prepareToken, token)) _prepareToken = null;
    }
  }

  /// Re-open the installer for an already downloaded APK (e.g. after the user
  /// granted the unknown-sources permission).
  Future<void> retryInstall() async {
    final ReleaseAsset? asset = state.asset;
    if (asset == null) return;
    await _install(asset);
  }

  void _startPolling(ReleaseAsset asset) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (Timer _) {
      unawaited(_pollOnce(asset));
    });
  }

  Future<void> _pollOnce(ReleaseAsset asset) async {
    final DownloadSnapshot snapshot =
        await NativeService.updateDownloadProgress();
    if (!state.isBusy) {
      _stopPolling();
      return;
    }

    if (snapshot.isSuccess) {
      _stopPolling();
      state = state.copyWith(
        downloadProgress: 1,
        downloadedBytes: snapshot.total > 0
            ? snapshot.total
            : state.downloadedBytes,
      );
      await _install(asset);
      return;
    }

    if (snapshot.isFailure) {
      _stopPolling();
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        downloadError: '下载失败，请检查网络后重试',
      );
      return;
    }

    state = state.copyWith(
      downloadProgress: snapshot.progress,
      downloadedBytes: snapshot.downloaded,
      totalBytes: snapshot.total > 0 ? snapshot.total : state.totalBytes,
    );
  }

  Future<void> _install(ReleaseAsset asset) async {
    state = state.copyWith(downloadPhase: DownloadPhase.installing);
    final String? failure = await NativeService.installUpdate(asset.name);
    if (failure == null) {
      ToastService.info('已启动安装程序，请按提示完成更新');
      return;
    }
    if (failure == 'file_not_found') {
      state = state.copyWith(
        downloadPhase: DownloadPhase.failed,
        clearProgress: true,
        downloadedBytes: 0,
        totalBytes: 0,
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

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _cancelInFlight() {
    _prepareToken?.cancel();
    _prepareToken = null;
    _stopPolling();
    unawaited(NativeService.cancelUpdateDownload());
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
