import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/api_exception.dart';
import 'package:odot/src/appearance_controller.dart';
import 'package:odot/src/data/db.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('outbox sealing leaves the local row readable', () async {
    final db = await OdotDb.open(path: inMemoryDatabasePath);
    db.outboxSealer = (entity, id, fields) async => {
      for (final key in fields.keys) key: 'sealed:$entity:$key',
    };
    await db.putField('task', 't1', 'title', 'Readable', 10, 'a');
    expect((await db.entity('task', 't1'))!['title'], 'Readable');
    final queued = await db.pendingOps();
    expect(queued.single['value'], '"sealed:task:title"');
    await db.close();
  });

  test('appearance defaults are compact and 90 percent', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppearanceController();
    await controller.load(await SharedPreferences.getInstance());
    expect(controller.density, 'compact');
    expect(controller.textScale, 0.9);
  });

  test('appearance preferences load and persist typed values', () async {
    SharedPreferences.setMockInitialValues({
      'ui.theme': 'light',
      'ui.text_scale': 1.2,
      'ui.week_stats': true,
    });
    final controller = AppearanceController();
    await controller.load(await SharedPreferences.getInstance());
    expect(controller.themeMode, isNotNull);
    expect(controller.textScale, 1.2);
    expect(controller.showWeekStats, isTrue);
    await controller.setTextScale(1.3);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('ui.text_scale'), 1.3);
  });

  test('NoServerClient refuses every transport call', () async {
    final client = NoServerClient();
    await expectLater(
      client.send('GET', '/api/v1/health'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'local_only')),
    );
  });
}
