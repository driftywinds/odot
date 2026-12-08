import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/diagnostics.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => Diagnostics.enabled = true);
  tearDown(() => Diagnostics.enabled = false);

  test('a report names the app and includes recorded failures', () async {
    SharedPreferences.setMockInitialValues({});
    Diagnostics.record(
      'test',
      'welcome card failed',
      StackTrace.fromString('#0 fake stack'),
    );

    final report = await Diagnostics.report();
    expect(report, contains('Odot diagnostics'));
    expect(report, contains('welcome card failed'));
    expect(report, contains('#0 fake stack'));
    expect(report, contains('--- persisted diagnostics ---'));
  });
}
