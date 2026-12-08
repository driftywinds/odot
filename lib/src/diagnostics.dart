import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reminders/debug_log.dart';

/// Startup-level diagnostics for failures that happen before the app can show a
/// normal error screen.
///
/// The welcome card can be replaced by Flutter's release ErrorWidget when one of
/// its children throws. The default release behavior is a solid gray box with no
/// exception anywhere the person can reach, so this captures the exception, the
/// widget tree context, and the state of the connect screen into the same
/// persistent log the widget/reminder code uses. The welcome screen exposes
/// [copyReport] from a button outside the card, so even a broken form can still
/// produce a report.
class Diagnostics {
  Diagnostics._();

  /// Compile-time switch: ordinary releases compile the whole diagnostics
  /// surface out; dev tags and manual debug builds opt in with
  /// `--dart-define=ODOT_DIAGNOSTICS=true`.
  static bool enabled = const bool.fromEnvironment(
    'ODOT_DIAGNOSTICS',
    defaultValue: false,
  );

  static const int _maxLive = 400;
  static const int _maxLine = 8_000;

  static final List<String> _live = <String>[];
  static bool _installed = false;
  static bool _recording = false;

  static void install() {
    if (!enabled || _installed) return;
    _installed = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      _recordFlutterError('flutter', details);
      if (previousFlutterError != null) {
        previousFlutterError(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      record('platform', error, stack);
      return previousPlatformError?.call(error, stack) ?? false;
    };

    final previousErrorBuilder = ErrorWidget.builder;
    ErrorWidget.builder = (details) {
      _recordFlutterError('error-widget', details);
      return previousErrorBuilder(details);
    };

    final previousDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null && message.isNotEmpty) {
        record('print', message);
      }
      previousDebugPrint(message, wrapWidth: wrapWidth);
    };
  }

  /// Runs [body] in a guarded zone so asynchronous failures also reach the report.
  static void runGuarded(void Function() body) {
    if (!enabled) {
      body();
      return;
    }
    runZonedGuarded(body, (error, stack) => record('zone', error, stack));
  }

  static void record(String source, Object? error, [StackTrace? stack]) {
    if (!enabled || _recording) return;
    _recording = true;
    try {
      final text = error?.toString() ?? 'null';
      final line = StringBuffer()
        ..write('[$source] ')
        ..write(_clip(text));
      if (stack != null) {
        line
          ..write('\n')
          ..write(_clip(stack.toString()));
      }
      final value = line.toString();
      _live.add(value);
      if (_live.length > _maxLive) {
        _live.removeRange(0, _live.length - _maxLive);
      }
      // Do not await: error reporting must never delay rendering.
      unawaited(DebugLog.add(value, source: 'diagnostics'));
    } on Object {
      // A logger that throws while logging a logger is not useful.
    } finally {
      _recording = false;
    }
  }

  static void _recordFlutterError(String source, FlutterErrorDetails details) {
    final buffer = StringBuffer()
      ..writeln('exception: ${_clip(details.exceptionAsString())}')
      ..writeln('library: ${details.library ?? 'unknown'}')
      ..writeln('context: ${_clip(details.context?.toString() ?? 'none')}');
    if (details.informationCollector != null) {
      try {
        final information = details.informationCollector!();
        if (information.isNotEmpty) {
          buffer.writeln('information:');
          for (final item in information) {
            buffer.writeln(_clip(item.toString()));
          }
        }
      } on Object catch (e) {
        buffer.writeln('information unavailable: $e');
      }
    }
    record(source, buffer.toString().trim(), details.stack);
  }

  static String _clip(String text) {
    if (text.length <= _maxLine) return text;
    return '${text.substring(0, _maxLine)}\n… clipped ${text.length - _maxLine} chars';
  }

  /// A self-contained report suitable for pasting into an issue.
  static Future<String> report() async {
    if (!enabled) return 'Diagnostics are disabled in this build.';
    final now = DateTime.now();
    final generated =
        '${now.toIso8601String()} (local), '
        '${now.toUtc().toIso8601String()} (UTC)';
    final buffer = StringBuffer()
      ..writeln('Odot diagnostics')
      ..writeln('generated: $generated')
      ..writeln('app: ${_appVersion()}')
      ..writeln(
        'mode: release=$kReleaseMode profile=$kProfileMode debug=$kDebugMode',
      )
      ..writeln(
        'platform: ${Platform.operatingSystem} '
        '${Platform.operatingSystemVersion}',
      )
      ..writeln('dart: ${Platform.version}');

    try {
      final view = PlatformDispatcher.instance.views.first;
      buffer
        ..writeln(
          'view: ${view.physicalSize.width}x${view.physicalSize.height}'
          ' @ ${view.devicePixelRatio}x',
        )
        ..writeln('locale: ${PlatformDispatcher.instance.locale}');
    } on Object catch (e) {
      buffer.writeln('view unavailable: $e');
    }

    buffer.writeln('recent servers (redacted to host):');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final servers = prefs.getStringList('servers.recent') ?? const [];
      buffer.writeln('  count: ${servers.length}');
      for (final server in servers) {
        final uri = Uri.tryParse(server);
        buffer.writeln(
          '  host=${uri?.host ?? '<unparsable>'} '
          'scheme=${uri?.scheme ?? '<none>'} '
          'valid=${uri != null && uri.host.isNotEmpty}',
        );
      }
      final keys = prefs.getKeys().toList()..sort();
      buffer.writeln('preference keys: ${keys.join(', ')}');
    } on Object catch (e) {
      buffer.writeln('preferences unavailable: $e');
    }

    buffer
      ..writeln('--- live diagnostics ---')
      ..writeln(_live.isEmpty ? '(none)' : _live.join('\n'))
      ..writeln('--- persisted diagnostics ---');
    try {
      final persisted = await DebugLog.read();
      if (persisted.isEmpty) {
        buffer.writeln('(none)');
      } else {
        buffer.writeln(persisted.join('\n'));
      }
    } on Object catch (e) {
      buffer.writeln('persisted log unavailable: $e');
    }
    return buffer.toString();
  }

  static String _appVersion() {
    // The workflow passes the release tag as the Android build name; make it a
    // compile-time dart-define in the dev build. A report must never wait on a
    // platform package-info call before the clipboard can be filled.
    const build = String.fromEnvironment('ODOT_BUILD', defaultValue: 'unknown');
    return '$build (com.dw.otda)';
  }
}
