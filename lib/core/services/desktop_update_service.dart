import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'download_snapshot.dart';

/// Update downloads for desktop platforms, backing the same contract as the
/// Android `gqek/update` channel so the update state machine is unchanged.
///
/// The package is stored under the app support directory's `update/` folder.
/// A small state file tracks the downloaded package; a package that exists on
/// disk is the success signal, exactly like the Android `DownloadManager`
/// implementation.
class DesktopUpdateService {
  DesktopUpdateService._();

  static const String _stateFileName = 'download_state.json';

  static Dio? _dio;
  static CancelToken? _token;
  static _DownloadRecord? _record;
  static bool _transferring = false;
  static Future<void>? _loadFuture;

  /// Starts downloading [url] into the update directory as [fileName].
  ///
  /// Older packages are removed first so the folder holds one installer.
  static Future<StartDownloadResult> start({
    required String url,
    required String fileName,
    required String version,
  }) async {
    try {
      await _ensureLoaded();
      await _deletePackages();
      final Directory dir = await _updateDir();
      final _DownloadRecord record = _DownloadRecord(
        fileName: fileName,
        version: version,
      );
      _record = record;
      await _persist();
      final CancelToken token = CancelToken();
      _token = token;
      _transferring = true;
      unawaited(_run(record, File('${dir.path}/$fileName'), url, token));
      return const StartDownloadResult(id: 1);
    } catch (error) {
      _transferring = false;
      return StartDownloadResult(error: error.toString());
    }
  }

  /// Current download state; a package left on disk reports as finished.
  static Future<DownloadSnapshot> progress() async {
    await _ensureLoaded();
    final _DownloadRecord? record = _record;
    if (record == null) return _idleSnapshot;
    if (_transferring) {
      return DownloadSnapshot(
        status: record.status,
        downloaded: record.downloaded,
        total: record.total,
        fileName: record.fileName,
        version: record.version,
      );
    }
    final File file = await _packageFile(record.fileName);
    final int size = await _fileSize(file);
    if (size <= 0) return _idleSnapshot;
    if (record.completed) {
      return DownloadSnapshot(
        status: DownloadSnapshot.successful,
        downloaded: size,
        total: size,
        fileName: record.fileName,
        version: record.version,
      );
    }
    // A transfer interrupted by a closed app cannot resume; report the failure
    // so the state machine starts over.
    return DownloadSnapshot(
      status: DownloadSnapshot.failed,
      downloaded: size,
      total: size,
      fileName: record.fileName,
      version: record.version,
    );
  }

  /// Stops the running transfer and drops the tracked download. A finished
  /// package is kept, mirroring the Android `DownloadManager.remove` behavior
  /// where only the task's partial file is deleted.
  static Future<void> cancel() async {
    await _ensureLoaded();
    final bool active = _transferring;
    _transferring = false;
    _token?.cancel();
    _token = null;
    final _DownloadRecord? record = _record;
    _record = null;
    await _persist();
    if (active && record != null) await _deleteFile(record.fileName);
  }

  /// Deletes downloaded packages; returns how many files were removed.
  static Future<int> clear() async {
    await _ensureLoaded();
    _transferring = false;
    _token?.cancel();
    _token = null;
    _record = null;
    await _persist();
    return _deletePackages();
  }

  /// Launches the downloaded installer; null on success, otherwise a reason
  /// code matching the Android channel.
  static Future<String?> install(String fileName) async {
    if (fileName.isEmpty) return 'missing_file';
    await _ensureLoaded();
    final File file = await _packageFile(fileName);
    if (!await file.exists()) return 'file_not_found';
    try {
      // The installer requests admin rights; CreateProcess cannot start an
      // elevated manifest (error 740), so go through PowerShell's RunAs verb
      // which shows the UAC prompt.
      final String escaped = file.path.replaceAll("'", "''");
      final ProcessResult result = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "Start-Process -FilePath '$escaped' -Verb RunAs",
        ],
      );
      if (result.exitCode == 0) return null;
      return 'elevation_cancelled';
    } on ProcessException catch (error) {
      return error.message.isEmpty ? 'install_failed' : error.message;
    }
  }

  static Future<void> _run(
    _DownloadRecord record,
    File file,
    String url,
    CancelToken token,
  ) async {
    record.status = DownloadSnapshot.running;
    try {
      await (_dio ??= Dio()).download(
        url,
        file.path,
        cancelToken: token,
        options: Options(
          headers: const <String, String>{'User-Agent': 'gqek-proxy-updater'},
        ),
        onReceiveProgress: (int received, int total) {
          record.downloaded = received;
          if (total > 0) record.total = total;
        },
      );
      final int size = await _fileSize(file);
      record.status = DownloadSnapshot.successful;
      record.completed = true;
      record.downloaded = size;
      record.total = size;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) return;
      record.status = DownloadSnapshot.failed;
    } catch (_) {
      record.status = DownloadSnapshot.failed;
    }
    _transferring = false;
    await _persist();
  }

  /// Loads the persisted record once; a broken state file never blocks.
  static Future<void> _ensureLoaded() {
    return _loadFuture ??= _load();
  }

  static Future<void> _load() async {
    try {
      final File state = await _stateFile();
      if (!await state.exists()) return;
      final Object? json = jsonDecode(await state.readAsString());
      if (json is! Map) return;
      final String fileName = _readString(json['fileName']);
      if (fileName.isEmpty) return;
      _record = _DownloadRecord(
        fileName: fileName,
        version: _readString(json['version']),
        completed: json['completed'] == true,
      );
    } catch (_) {
      _record = null;
    }
  }

  /// Writes or removes the state file for the current [_record].
  static Future<void> _persist() async {
    try {
      final File state = await _stateFile();
      final _DownloadRecord? record = _record;
      if (record == null) {
        if (await state.exists()) await state.delete();
        return;
      }
      await state.writeAsString(
        jsonEncode(<String, Object?>{
          'fileName': record.fileName,
          'version': record.version,
          'completed': record.completed,
        }),
      );
    } catch (_) {
      // State is best-effort; a stale file only affects the next startup.
    }
  }

  /// Removes every package in the update directory, returning the count.
  static Future<int> _deletePackages() async {
    final Directory dir = await _updateDir();
    int removed = 0;
    await for (final FileSystemEntity entity in dir.list()) {
      if (entity is! File) continue;
      final String name = _baseName(entity.path).toLowerCase();
      if (!name.endsWith('.exe') && !name.endsWith('.apk')) continue;
      try {
        await entity.delete();
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  static Future<void> _deleteFile(String fileName) async {
    try {
      final File file = await _packageFile(fileName);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  static Future<Directory> _updateDir() async {
    final Directory base = await getApplicationSupportDirectory();
    final Directory dir = Directory('${base.path}/update');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<File> _stateFile() async {
    final Directory dir = await _updateDir();
    return File('${dir.path}/$_stateFileName');
  }

  static Future<File> _packageFile(String fileName) async {
    final Directory dir = await _updateDir();
    return File('${dir.path}/$fileName');
  }

  static Future<int> _fileSize(File file) async {
    try {
      if (!await file.exists()) return 0;
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  static String _baseName(String path) {
    final int index = path.lastIndexOf(Platform.pathSeparator);
    return index < 0 ? path : path.substring(index + 1);
  }

  static String _readString(Object? value) => value is String ? value : '';

  static const DownloadSnapshot _idleSnapshot = DownloadSnapshot(
    status: -1,
    downloaded: 0,
    total: 0,
  );
}

/// One tracked download; [completed] is persisted, the byte counters only live
/// while the transfer runs.
class _DownloadRecord {
  _DownloadRecord({
    required this.fileName,
    required this.version,
    this.completed = false,
  });

  final String fileName;
  final String version;
  bool completed;
  int status = DownloadSnapshot.pending;
  int downloaded = 0;
  int total = 0;
}
