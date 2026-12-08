import 'package:shared_preferences/shared_preferences.dart';

/// A small persistent log for reminders and the widget.
///
/// It lives in SharedPreferences, not in memory, so lines written by the
/// notification-button and widget background isolates show up next to the app's own.
class DebugLog {
  DebugLog._();

  static const _key = 'debug.log';
  static const _max = 2000;

  /// Verbose scheduling lines are useful while diagnosing but otherwise turn one
  /// re-arm into dozens of disk writes.
  static bool verbose = false;

  static final List<String> _buffer = <String>[];
  static Future<void>? _flushing;

  static String _stamp() {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.'
        '${t.millisecond.toString().padLeft(3, '0')}';
  }

  static Future<void> add(String line, {String source = 'app'}) {
    _buffer.add('${_stamp()} [$source] $line');
    return _scheduleFlush();
  }

  static Future<void> addVerbose(String line, {String source = 'app'}) {
    if (!verbose) return Future<void>.value();
    return add(line, source: source);
  }

  static Future<void> _scheduleFlush() {
    final existing = _flushing;
    if (existing != null) return existing;
    final future = Future<void>.delayed(
      const Duration(milliseconds: 25),
      _flush,
    );
    _flushing = future;
    return future;
  }

  static Future<void> _flush() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final lines = prefs.getStringList(_key) ?? <String>[];
      if (_buffer.isEmpty) return;
      lines.addAll(_buffer);
      _buffer.clear();
      if (lines.length > _max) lines.removeRange(0, lines.length - _max);
      await prefs.setStringList(_key, lines);
    } on Object {
      // logging must never break what it is logging
    } finally {
      _flushing = null;
    }
  }

  static Future<List<String>> read() async {
    try {
      await _flushing;
      await _flush();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      return prefs.getStringList(_key) ?? const [];
    } on Object {
      return const [];
    }
  }

  static Future<void> clear() async {
    try {
      _buffer.clear();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } on Object {
      // nothing to clear
    }
  }
}
