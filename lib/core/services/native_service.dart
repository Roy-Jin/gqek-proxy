import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Result of queueing an APK download; [error] carries the native reason.
class StartDownloadResult {
  const StartDownloadResult({this.id, this.error = ''});

  final int? id;
  final String error;

  bool get isStarted => id != null;
}

/// Android download states mirrored from `DownloadManager`.
class DownloadSnapshot {
  const DownloadSnapshot({
    required this.status,
    required this.downloaded,
    required this.total,
    this.fileName = '',
    this.version = '',
  });

  static const int pending = 1;
  static const int running = 2;
  static const int paused = 4;
  static const int successful = 8;
  static const int failed = 16;

  final int status;
  final int downloaded;
  final int total;

  /// APK file name of the tracked download; empty when there is none.
  final String fileName;

  /// App version the tracked download belongs to; empty when unknown.
  final String version;

  bool get isSuccess => status == successful;

  bool get isFailure => status == failed || status < 0;

  bool get isActive =>
      status == pending || status == running || status == paused;

  double? get progress {
    if (total <= 0) return null;
    return (downloaded / total).clamp(0.0, 1.0);
  }
}

/// Native replacements for the former WebToApp JS bridge.
class NativeService {
  NativeService._();

  static const MethodChannel _updateChannel = MethodChannel('gqek/update');
  static const MethodChannel _appChannel = MethodChannel('gqek/app');

  /// Sends the app to the background instead of finishing the activity.
  static Future<void> moveToBackground() async {
    try {
      await _appChannel.invokeMethod<void>('moveToBackground');
    } catch (_) {
      // Unsupported on this platform; the route simply stays.
    }
  }

  /// Opens a third-party page in the system browser when [useSystemBrowser]
  /// is true, otherwise inside the in-app browser.
  static Future<bool> openExternal(
    String url, {
    bool useSystemBrowser = false,
  }) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) return false;
    final bool opened = await launchUrl(
      uri,
      mode: useSystemBrowser
          ? LaunchMode.externalApplication
          : LaunchMode.inAppBrowserView,
    );
    // Fall back to the system browser where no in-app browser is available.
    if (!opened && !useSystemBrowser) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return opened;
  }

  static Future<void> copyText(String text, {String? label}) {
    return Clipboard.setData(ClipboardData(text: text));
  }

  /// Opens the system share sheet with plain text. Returns false when the
  /// platform cannot share and the text was copied to the clipboard instead.
  static Future<bool> shareText(String text, {String? title}) async {
    try {
      await _appChannel.invokeMethod<void>('shareText', <String, Object?>{
        'text': text,
        'title': ?title,
      });
      return true;
    } on MissingPluginException {
      await copyText(text);
      return false;
    } on PlatformException catch (error) {
      if (error.code == 'not_implemented') {
        await copyText(text);
        return false;
      }
      throw Exception(error.message ?? error.code);
    }
  }

  static Future<String> appVersion() async {
    final PackageInfo info = await PackageInfo.fromPlatform();
    return info.version;
  }

  static Future<String> appBuild() async {
    final PackageInfo info = await PackageInfo.fromPlatform();
    return info.buildNumber;
  }

  /// Device ABIs in preference order; empty when the platform cannot report.
  static Future<List<String>> supportedAbis() async {
    try {
      final List<Object?>? abis = await _updateChannel
          .invokeMethod<List<Object?>>('supportedAbis');
      return abis?.whereType<String>().toList(growable: false) ??
          const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  /// Queues the APK in `DownloadManager`; [StartDownloadResult.error] explains
  /// a refusal.
  static Future<StartDownloadResult> startUpdateDownload({
    required String url,
    required String fileName,
    required String version,
  }) async {
    try {
      final int? id = await _updateChannel
          .invokeMethod<int>('startDownload', <String, Object?>{
            'url': url,
            'fileName': fileName,
            'version': version,
          });
      return StartDownloadResult(id: id);
    } on MissingPluginException {
      return const StartDownloadResult(error: '当前平台不支持自动下载');
    } on PlatformException catch (error) {
      return StartDownloadResult(error: error.message ?? error.code);
    } catch (error) {
      return StartDownloadResult(error: error.toString());
    }
  }

  /// Asks for the notification permission needed by the completion notice.
  static Future<void> requestNotificationPermission() async {
    try {
      await _updateChannel.invokeMethod<void>('requestNotificationPermission');
    } catch (_) {
      // Denied or unsupported; the in-app prompt still works.
    }
  }

  static Future<DownloadSnapshot> updateDownloadProgress() async {
    try {
      final Map<Object?, Object?>? result = await _updateChannel
          .invokeMapMethod<Object?, Object?>('downloadProgress');
      if (result == null) return _idleSnapshot;
      return DownloadSnapshot(
        status: _asInt(result['status'], -1),
        downloaded: _asInt(result['downloaded'], 0),
        total: _asInt(result['total'], 0),
        fileName: _asString(result['fileName']),
        version: _asString(result['version']),
      );
    } catch (_) {
      return _idleSnapshot;
    }
  }

  static Future<void> cancelUpdateDownload() async {
    try {
      await _updateChannel.invokeMethod<void>('cancelDownload');
    } catch (_) {
      // The channel is Android-only; nothing to cancel elsewhere.
    }
  }

  /// Deletes downloaded APKs; returns how many files were removed.
  static Future<int> clearUpdateDownloads() async {
    try {
      final int? removed = await _updateChannel.invokeMethod<int>(
        'clearDownloads',
      );
      return removed ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Opens the system installer; null on success, otherwise a reason code.
  static Future<String?> installUpdate(String fileName) async {
    try {
      return await _updateChannel.invokeMethod<String>(
        'installDownloaded',
        <String, Object?>{'fileName': fileName},
      );
    } on PlatformException catch (error) {
      return error.message ?? '安装失败';
    } catch (_) {
      return '当前平台不支持自动安装';
    }
  }

  static const DownloadSnapshot _idleSnapshot = DownloadSnapshot(
    status: -1,
    downloaded: 0,
    total: 0,
  );

  static int _asInt(Object? value, int fallback) =>
      value is num ? value.toInt() : fallback;

  static String _asString(Object? value) => value is String ? value : '';
}
