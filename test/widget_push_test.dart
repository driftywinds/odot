// A task change must reach the widget in one round trip: the app used to save
// every snapshot with its own home_widget call (one SharedPreferences commit
// each) and then wait for the APPWIDGET_UPDATE broadcast to redraw it.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/data/models.dart';
import 'package:odot/src/reminders/service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const homeChannel = MethodChannel('home_widget');
  const widgetChannel = MethodChannel('com.dw.odot/widget');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    messenger.setMockMethodCallHandler(homeChannel, (call) async {
      calls.add(call);
      if (call.method == 'getWidgetData') {
        final args = call.arguments as Map;
        if (args['id'] == 'active_projects') return 'p1';
        return null;
      }
      if (call.method == 'saveWidgetData' || call.method == 'updateWidget') {
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(widgetChannel, (call) async {
      calls.add(call);
      if (call.method == 'saveSnapshots') return true;
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(homeChannel, null);
    messenger.setMockMethodCallHandler(widgetChannel, null);
  });

  test('a widget push writes every snapshot in one native call', () async {
    const today = '2026-12-17';
    await pushWidgets(
      [
        Task('t1', {
          'id': 't1',
          'title': 'Write the fix',
          'due': {'date': today},
        }),
      ],
      [
        Project('p1', {'id': 'p1', 'name': 'Odot'}),
      ],
      today: today,
      ack: 7,
      pinned: const {},
    );

    final batches = calls
        .where((call) => call.method == 'saveSnapshots')
        .toList();
    expect(batches, hasLength(1));
    final args = batches.single.arguments as Map;
    final strings = (args['strings'] as Map).cast<String, String>();
    expect(
      strings.keys,
      containsAll(['snapshot_all', 'snapshot_p1', 'projects_index']),
    );
    expect((args['bools'] as Map)['refreshing'], isFalse);
    // The native call redraws in the same round trip, so neither the
    // per-key saves nor the APPWIDGET_UPDATE broadcast should run.
    expect(calls.where((call) => call.method == 'saveWidgetData'), isEmpty);
    expect(calls.where((call) => call.method == 'updateWidget'), isEmpty);
  });
}
