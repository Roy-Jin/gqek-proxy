import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Android download states mirrored from `DownloadManager`.
class DownloadSnapshot {
  const DownloadSnapshot({
    required this.status,
    required this.downloaded,
    required this.total,
  });

  static const int pending = 1;
  static const int running = 2;
  static const int paused = 4;
  static const int successful = 8;
  static const int failed = 16;

  final int status;
  final int downloaded;
  final int total;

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

  static Future<bool> openExternal(String url) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<void> copyText(String text, {String? label}) {
    return Clipboard.setData(ClipboardData(text: text));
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

  /// Queues the APK in `DownloadManager`; null when the platform refused.
  static Future<int?> startUpdateDownload({
    required String url,
    required String fileName,
  }) async {
    try {
      return await _updateChannel.invokeMethod<int>('startDownload', <String, Object?>{
        'url': url,
        'fileName': fileName,
      });
    } catch (_) {
      return null;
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
}
