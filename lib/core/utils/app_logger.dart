/// In-memory ring buffer feeding the in-app debug log page.
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  static const int maxEntries = 500;

  final List<LogEntry> _entries = <LogEntry>[];
  final List<void Function()> _listeners = <void Function()>[];

  bool recording = true;

  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_entries);

  void add(String tag, String message) {
    if (!recording) return;
    _entries.add(LogEntry(DateTime.now(), tag, message));
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    _notify();
  }

  void clear() {
    _entries.clear();
    _notify();
  }

  void setRecording(bool value) {
    recording = value;
    _notify();
  }

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final void Function() listener in List<void Function()>.of(
      _listeners,
    )) {
      listener();
    }
  }
}

class LogEntry {
  const LogEntry(this.time, this.tag, this.message);

  final DateTime time;
  final String tag;
  final String message;

  String get clock {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
