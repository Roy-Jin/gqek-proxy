/// Result of queueing an update download; [error] carries the native reason.
class StartDownloadResult {
  const StartDownloadResult({this.id, this.error = ''});

  final int? id;
  final String error;

  bool get isStarted => id != null;
}

/// Update download states mirrored from Android `DownloadManager`.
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

  /// Package file name of the tracked download; empty when there is none.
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
