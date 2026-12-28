// A launch opens the tasks already on the device and checks the session behind
// them. It used to wait for up to four requests first, so a slow server held the
// start-up spinner for minutes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/api/api_client.dart';
import 'package:odot/src/api/api_exception.dart';
import 'package:odot/src/app_state.dart';
import 'package:odot/src/auth/auth_service.dart';
import 'package:odot/src/data/db.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Answers `/me` only when the test says so.
class _SlowAuth extends AuthService {
  _SlowAuth();

  final answer = Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> me(ApiClient client) => answer.future;

  @override
  Future<ServerInfo> health(ApiClient client) async =>
      ServerInfo.fromJson({'version': '1.31.0'});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('odot_startup_');
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'otda.account.v1': jsonEncode({
        'serverUrl': 'http://127.0.0.1:1',
        'method': 'token',
        'token': 'ot_test',
        'userId': 'u1',
        'userName': 'Old name',
      }),
    });
  });

  Future<void> seedReplica({required bool complete}) async {
    final db = await OdotDb.open(path: p.join(dir.path, 'otda-u1.db'));
    await db.putField('task', 't1', 'title', 'Already here', 1, 'dev');
    if (complete) await db.setMeta('sync.full', '1');
    await db.close();
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('the lists open while the server has not answered', () async {
    await seedReplica(complete: true);
    final auth = _SlowAuth();
    final state = AppState(auth: auth);
    addTearDown(state.dispose);

    await state.restore().timeout(const Duration(seconds: 4));
    expect(auth.answer.isCompleted, isFalse);
    expect(state.isRestoring, isFalse);
    expect(state.isReady, isTrue);
    expect((await state.repo!.tasks()).single.title, 'Already here');

    // The answer still lands, later.
    auth.answer.complete({
      'user': {'id': 'u1', 'name': 'New name'},
    });
    await until(() => state.server != null);
    expect(state.account!.userName, 'New name');
    expect(state.server!.version, '1.31.0');
    expect(state.isReady, isTrue);
  });

  test('an unfinished first copy still waits at the gate', () async {
    await seedReplica(complete: false);
    final state = AppState(auth: _SlowAuth());
    addTearDown(state.dispose);
    await state.restore().timeout(const Duration(seconds: 4));
    expect(state.isRestoring, isFalse);
    expect(state.isSignedIn, isTrue);
    expect(state.isReady, isFalse);
  });

  test('an expired session goes to sign-in and keeps the replica', () async {
    await seedReplica(complete: true);
    final auth = _SlowAuth();
    final state = AppState(auth: auth);
    addTearDown(state.dispose);
    await state.restore();
    expect(state.isReady, isTrue);

    auth.answer.completeError(
      const ApiException(401, 'unauthenticated', 'sign in'),
    );
    await until(() => !state.isSignedIn && state.repo == null);
    expect(
      await const FlutterSecureStorage().read(key: 'otda.account.v1'),
      isNull,
    );
    final db = await OdotDb.open(path: p.join(dir.path, 'otda-u1.db'));
    expect((await db.entity('task', 't1'))?['title'], 'Already here');
    await db.close();
  });

  test('a late answer cannot bring back an account that signed out', () async {
    await seedReplica(complete: true);
    final auth = _SlowAuth();
    final state = AppState(auth: auth);
    addTearDown(state.dispose);
    await state.restore();
    await state.signOut();
    auth.answer.complete({
      'user': {'id': 'u1', 'name': 'Ghost'},
    });
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(state.isSignedIn, isFalse);
    expect(
      await const FlutterSecureStorage().read(key: 'otda.account.v1'),
      isNull,
    );
  });
}
