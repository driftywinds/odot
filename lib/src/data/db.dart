import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// The local replica: one row per entity field, with the clock that wrote it.
///
/// This mirrors the server's model on purpose — the same per-field
/// last-writer-wins comparison decides what a device keeps, so a device that
/// syncs and a device that never lost the connection end up identical.
class OdotDb {
  OdotDb._(this._db);

  final Database _db;

  static Future<OdotDb> open({String? path}) async {
    final file =
        path ?? p.join(await databaseFactory.getDatabasesPath(), 'otda.db');
    final db = await databaseFactory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await _createV1(db);
          await _upgradeV2(db);
          await _upgradeV3(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _upgradeV2(db);
          if (oldVersion < 3) await _upgradeV3(db);
        },
      ),
    );
    return OdotDb._(db);
  }

  static Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE fields (
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        field TEXT NOT NULL,
        value TEXT NOT NULL,
        ts INTEGER NOT NULL,
        device TEXT NOT NULL,
        PRIMARY KEY (entity, entity_id, field)
      )''');
    await db.execute('''
      CREATE TABLE outbox (
        id TEXT PRIMARY KEY,
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        field TEXT NOT NULL,
        value TEXT NOT NULL,
        ts INTEGER NOT NULL,
        device TEXT NOT NULL
      )''');
    await db.execute('CREATE TABLE meta (k TEXT PRIMARY KEY, v TEXT NOT NULL)');
  }

  static Future<void> _upgradeV2(Database db) async {
    // The primary key already covers (entity, entity_id); the old secondary
    // index only added write cost.
    await db.execute('DROP INDEX IF EXISTS fields_entity');
    await db.execute('CREATE INDEX IF NOT EXISTS outbox_ts ON outbox(ts)');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS outbox_entity ON outbox(entity, entity_id)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS quarantine (
        op_id TEXT PRIMARY KEY,
        entity TEXT,
        entity_id TEXT,
        field TEXT,
        raw TEXT NOT NULL,
        reason TEXT NOT NULL,
        at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rejected (
        op_id TEXT PRIMARY KEY,
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        field TEXT NOT NULL,
        value TEXT NOT NULL,
        reason TEXT NOT NULL,
        at INTEGER NOT NULL
      )''');
  }

  static Future<void> _upgradeV3(Database db) async {
    // `maxTs` is a full scan without this; the outbox cursor queries already use
    // outbox_ts. The entity cache removes the per-read JSON decode.
    await db.execute('CREATE INDEX IF NOT EXISTS fields_ts ON fields(ts)');
  }

  Future<void> close() => _db.close();

  // ---- meta -------------------------------------------------------------

  Future<String?> meta(String key) async {
    final rows = await _db.query(
      'meta',
      where: 'k = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['v'] as String;
  }

  Future<int> metaInt(String key, {int fallback = 0}) async =>
      int.tryParse(await meta(key) ?? '') ?? fallback;

  Future<void> setMeta(String key, String value) => _db.insert('meta', {
    'k': key,
    'v': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> setMetaInt(String key, int value) => setMeta(key, '$value');

  Future<void> deleteMeta(String key) =>
      _db.delete('meta', where: 'k = ?', whereArgs: [key]);

  // ---- the winner rule --------------------------------------------------

  /// Applies one field value if it wins: `(ts, device)` greater than the stored
  /// pair. Returns true when it was written.
  Future<bool> applyField(
    String entity,
    String entityId,
    String field,
    String valueJson,
    int ts,
    String device,
  ) async {
    final current = await _db.query(
      'fields',
      columns: ['ts', 'device'],
      where: 'entity = ? AND entity_id = ? AND field = ?',
      whereArgs: [entity, entityId, field],
      limit: 1,
    );
    if (current.isNotEmpty) {
      final curTs = current.first['ts'] as int;
      final curDevice = current.first['device'] as String;
      final wins =
          ts > curTs || (ts == curTs && device.compareTo(curDevice) > 0);
      if (!wins) return false;
    }
    await _db.insert('fields', {
      'entity': entity,
      'entity_id': entityId,
      'field': field,
      'value': valueJson,
      'ts': ts,
      'device': device,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _bumpCacheEpoch(_db);
    _invalidateEntities();
    return true;
  }

  Future<bool> applyOp(Map<String, dynamic> op) => applyField(
    op['entity'] as String,
    op['entityId'] as String,
    op['field'] as String,
    jsonEncode(op['value']),
    (op['ts'] as num).toInt(),
    op['device'] as String,
  );

  /// Applies a pulled page in one transaction. A page is up to 1000 ops; one
  /// commit per op made a first copy take half a minute.
  ///
  /// Malformed ops are skipped and reported through [onQuarantine] instead of
  /// aborting the page: one bad row from a buggy client must not wedge sync.
  ///
  /// The winner check does one read per entity type for the whole page instead
  /// of one per op: on the 10,000-task fixture a page touches about a hundred
  /// entities and a thousand fields, so this removes ~1,000 round trips per
  /// page. The inserts go through one batch for the same reason.
  Future<int> applyOps(
    List<Map<String, dynamic>> ops, {
    void Function(Map<String, dynamic> op, String reason)? onQuarantine,
  }) async {
    if (ops.isEmpty) return 0;
    final valid = <Map<String, dynamic>>[];
    for (final op in ops) {
      final reason = _invalidOp(op);
      if (reason != null) {
        await quarantineOp(op, reason);
        onQuarantine?.call(op, reason);
        continue;
      }
      valid.add(op);
    }
    if (valid.isEmpty) return 0;
    var written = 0;
    await _db.transaction((txn) async {
      final current = <String, (int, String)>{};
      final byEntity = <String, Set<String>>{};
      for (final op in valid) {
        final entity = op['entity'] as String;
        byEntity
            .putIfAbsent(entity, () => <String>{})
            .add(op['entityId'] as String);
      }
      for (final entry in byEntity.entries) {
        final ids = entry.value.toList();
        for (var start = 0; start < ids.length; start += 400) {
          final chunk = ids.sublist(
            start,
            start + 400 > ids.length ? ids.length : start + 400,
          );
          final rows = await txn.query(
            'fields',
            columns: ['entity_id', 'field', 'ts', 'device'],
            where:
                'entity = ? AND entity_id IN (${List.filled(chunk.length, '?').join(',')})',
            whereArgs: [entry.key, ...chunk],
          );
          for (final row in rows) {
            current[_fieldKey(
              entry.key,
              row['entity_id'] as String,
              row['field'] as String,
            )] = (
              row['ts'] as int,
              row['device'] as String,
            );
          }
        }
      }

      final batch = txn.batch();
      for (final op in valid) {
        final entity = op['entity'] as String;
        final entityId = op['entityId'] as String;
        final field = op['field'] as String;
        final ts = (op['ts'] as num).toInt();
        final device = op['device'] as String;
        final key = _fieldKey(entity, entityId, field);
        final stored = current[key];
        if (stored != null &&
            !(ts > stored.$1 ||
                (ts == stored.$1 && device.compareTo(stored.$2) > 0))) {
          continue;
        }
        current[key] = (ts, device);
        batch.insert('fields', {
          'entity': entity,
          'entity_id': entityId,
          'field': field,
          'value': jsonEncode(op['value']),
          'ts': ts,
          'device': device,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        written++;
      }
      await batch.commit(noResult: true);
      if (written > 0) await _bumpCacheEpoch(txn);
    });
    if (written > 0) _invalidateEntities();
    return written;
  }

  static String? _invalidOp(Map<String, dynamic> op) {
    for (final key in const ['entity', 'entityId', 'field', 'device']) {
      if (op[key] is! String || (op[key] as String).isEmpty)
        return 'invalid $key';
    }
    if (op['ts'] is! num) return 'invalid ts';
    if ((op['ts'] as num).toInt() <= 0) return 'non-positive ts';
    try {
      jsonEncode(op['value']);
    } on Object {
      return 'value is not JSON';
    }
    return null;
  }

  /// Stores an op that could not be applied, without aborting the page.
  Future<void> quarantineOp(Map<String, dynamic> op, String reason) async {
    try {
      await _db.insert('quarantine', {
        'op_id': (op['id'] ?? _uuid()).toString(),
        'entity': op['entity']?.toString(),
        'entity_id': op['entityId']?.toString(),
        'field': op['field']?.toString(),
        'raw': jsonEncode(op),
        'reason': reason,
        'at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } on Object {
      // Diagnostics must never take sync down with them.
    }
  }

  Future<int> quarantineCount() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS n FROM quarantine');
    return (rows.first['n'] as int?) ?? 0;
  }

  /// Records a change the server refused, so the UI can explain the divergence.
  Future<void> recordRejected(Map<String, Object?> row, String reason) async {
    await _db.insert('rejected', {
      'op_id': row['id'],
      'entity': row['entity'],
      'entity_id': row['entity_id'],
      'field': row['field'],
      'value': row['value'],
      'reason': reason,
      'at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> rejectedCount() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS n FROM rejected');
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<String?> latestRejectedReason() async {
    final rows = await _db.query(
      'rejected',
      columns: ['reason'],
      orderBy: 'at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['reason'] as String?;
  }

  Future<void> clearRejected() => _db.delete('rejected');

  /// Every refused change, newest first, so the person can open the item and
  /// correct it.
  Future<List<RejectedChange>> rejectedChanges() async {
    final rows = await _db.query('rejected', orderBy: 'at DESC');
    return [
      for (final row in rows)
        RejectedChange(
          opId: row['op_id'] as String,
          entity: row['entity'] as String,
          entityId: row['entity_id'] as String,
          field: row['field'] as String,
          value: row['value'] as String,
          reason: row['reason'] as String,
          at: row['at'] as int,
        ),
    ];
  }

  Future<void> clearRejectedOp(String opId) =>
      _db.delete('rejected', where: 'op_id = ?', whereArgs: [opId]);

  /// Forgets the refusals recorded for one item (it was opened to be fixed).
  /// A change that is refused again is simply recorded again by the next sync.
  Future<void> clearRejectedFor(String entity, String entityId) => _db.delete(
    'rejected',
    where: 'entity = ? AND entity_id = ?',
    whereArgs: [entity, entityId],
  );

  static String _fieldKey(String entity, String entityId, String field) =>
      '$entity\u0000$entityId\u0000$field';

  Future<int> maxTs() async {
    final rows = await _db.rawQuery('SELECT MAX(ts) AS m FROM fields');
    return (rows.first['m'] as int?) ?? 0;
  }

  // ---- read -------------------------------------------------------------

  /// Every live (not tombstoned) entity of one type, as decoded field maps.
  /// Decoded entity groups, rebuilt only when a field row changes. Home and the
  /// widget read the same task list several times per refresh; decoding every
  /// JSON field on every read dominated a large account.
  final Map<String, List<Map<String, Object?>>> _entityCache =
      <String, List<Map<String, Object?>>>{};

  /// Loads in flight, one per entity. Two readers that both see an empty cache
  /// must share a single query: each running its own and appending the result
  /// put the same entity in the list twice (and, with three readers, three
  /// times), which is how one project could appear as half a dozen.
  final Map<String, Future<List<Map<String, Object?>>>> _entityLoads =
      <String, Future<List<Map<String, Object?>>>>{};
  int _entityRevision = 0;
  int _cacheRevision = -1;

  Future<List<Map<String, Object?>>> entities(
    String entity, {
    bool includeDeleted = false,
  }) async {
    await _noticeOtherWriters();
    if (_cacheRevision != _entityRevision) {
      _entityCache.clear();
      _entityLoads.clear();
      _cacheRevision = _entityRevision;
    }
    final all = _entityCache[entity] ?? await _entityRows(entity);
    if (includeDeleted) return List<Map<String, Object?>>.unmodifiable(all);
    return List<Map<String, Object?>>.unmodifiable(
      all.where((e) => e['deleted_at'] == null),
    );
  }

  /// Reads one entity type once, sharing the work with any reader already
  /// waiting. The result is cached only if no write landed while it ran.
  Future<List<Map<String, Object?>>> _entityRows(String entity) {
    final pending = _entityLoads[entity];
    if (pending != null) return pending;
    final revision = _entityRevision;
    final load = () async {
      final rows = await _db.query(
        'fields',
        where: 'entity = ?',
        whereArgs: [entity],
      );
      final byId = <String, Map<String, Object?>>{};
      for (final row in rows) {
        final id = row['entity_id'] as String;
        final map = byId.putIfAbsent(id, () => <String, Object?>{'id': id});
        map[row['field'] as String] = _decode(row['value'] as String);
      }
      final list = byId.values.toList(growable: false);
      // A write during the query invalidated the cache; seeding it with what may
      // already be stale would outlive the write.
      if (revision == _entityRevision) _entityCache[entity] = list;
      return list;
    }();
    _entityLoads[entity] = load;
    return load.whenComplete(() {
      if (identical(_entityLoads[entity], load)) _entityLoads.remove(entity);
    });
  }

  void _invalidateEntities() {
    _entityRevision++;
  }

  /// Bumped in the replica, not in Dart: the app and the widget popups are
  /// separate Flutter engines, and on Android they share one sqflite
  /// single-instance connection. A Dart-side revision therefore never sees
  /// their writes, and `PRAGMA data_version` stays unchanged on a shared
  /// connection too. The epoch row is what all engines can observe.
  static const _cacheEpochKey = 'cache.epoch';

  Future<void> _bumpCacheEpoch(DatabaseExecutor db) async {
    await db.insert('meta', {
      'k': _cacheEpochKey,
      'v': '0',
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.rawUpdate(
      'UPDATE meta SET v = CAST(v AS INTEGER) + 1 WHERE k = ?',
      [_cacheEpochKey],
    );
  }

  int? _cacheEpoch;

  Future<void> _noticeOtherWriters() async {
    final rows = await _db.query(
      'meta',
      columns: ['v'],
      where: 'k = ?',
      whereArgs: [_cacheEpochKey],
      limit: 1,
    );
    final current = rows.isEmpty
        ? 0
        : int.tryParse(rows.first['v']?.toString() ?? '') ?? 0;
    final seen = _cacheEpoch;
    _cacheEpoch = current;
    if (seen != null && current != seen) _invalidateEntities();
  }

  Future<Map<String, Object?>?> entity(String entity, String id) async {
    final rows = await _db.query(
      'fields',
      where: 'entity = ? AND entity_id = ?',
      whereArgs: [entity, id],
    );
    if (rows.isEmpty) return null;
    final map = <String, Object?>{'id': id};
    for (final row in rows) {
      map[row['field'] as String] = _decode(row['value'] as String);
    }
    return map;
  }

  static Object? _decode(String json) {
    try {
      return jsonDecode(json);
    } on FormatException {
      return json; // a value that is not JSON is kept as text
    }
  }

  // ---- write ------------------------------------------------------------

  /// Called after a field write, once the row is durable. The app uses it to
  /// rebuild the widget and re-arm reminders, so no caller has to remember to.
  void Function()? onWrite;

  /// Encrypts content for the outbox before the row is queued, while the local
  /// `fields` row keeps the readable value. Set once by AppState when the
  /// session opens; a DB used without an account leaves it null.
  Future<Map<String, Object?>> Function(
    String entity,
    String entityId,
    Map<String, Object?> fields,
  )?
  outboxSealer;

  Future<void> putField(
    String entity,
    String entityId,
    String field,
    Object? value,
    int ts,
    String device,
  ) => putFields(entity, entityId, {field: value}, ts, device);

  /// Writes several fields of one entity in a single transaction. A create or a
  /// move must not be observable half-written if the app dies mid-operation.
  Future<void> putFields(
    String entity,
    String entityId,
    Map<String, Object?> fields,
    int ts,
    String device,
  ) async {
    if (fields.isEmpty) return;
    final outbox =
        await outboxSealer?.call(entity, entityId, fields) ?? const {};
    await _db.transaction((txn) async {
      for (final entry in fields.entries) {
        final json = jsonEncode(entry.value);
        final wire = jsonEncode(
          outbox.containsKey(entry.key) ? outbox[entry.key] : entry.value,
        );
        await txn.insert('fields', {
          'entity': entity,
          'entity_id': entityId,
          'field': entry.key,
          'value': json,
          'ts': ts,
          'device': device,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.insert('outbox', {
          'id': _uuid(),
          'entity': entity,
          'entity_id': entityId,
          'field': entry.key,
          'value': wire,
          'ts': ts,
          'device': device,
        });
      }
      await _bumpCacheEpoch(txn);
    });
    _invalidateEntities();
    onWrite?.call();
  }

  /// Queues a field operation without changing the local value. The migration
  /// uses it to put ciphertext on the wire while the replica keeps plaintext.
  Future<void> enqueueField(
    String entity,
    String entityId,
    String field,
    Object? value,
    int ts,
    String device,
  ) async {
    await _db.insert('outbox', {
      'id': _uuid(),
      'entity': entity,
      'entity_id': entityId,
      'field': field,
      'value': jsonEncode(value),
      'ts': ts,
      'device': device,
    });
  }

  /// Every stored field, for the one-time decrypt after an unlock.
  Future<List<Map<String, Object?>>> allFields() => _db.query('fields');

  /// Replaces a stored value **without** queueing an operation: the server already
  /// holds the ciphertext, so a local plaintext is a rendering change, not an edit.
  Future<void> setLocalValue(
    String entity,
    String entityId,
    String field,
    Object? value,
  ) async {
    final changed = await _db.update(
      'fields',
      {'value': jsonEncode(value)},
      where: 'entity = ? AND entity_id = ? AND field = ?',
      whereArgs: [entity, entityId, field],
    );
    if (changed > 0) {
      await _bumpCacheEpoch(_db);
      _invalidateEntities();
    }
  }

  Future<List<Map<String, Object?>>> pendingOps({int limit = 1000}) =>
      _db.query('outbox', orderBy: 'ts ASC, rowid ASC', limit: limit);

  /// How many queued writes are still waiting for an exchange.
  Future<int> outboxCount() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS n FROM outbox');
    return (rows.first['n'] as int?) ?? 0;
  }

  /// Every stored field, for the re-seed after a server restore.
  Future<List<Map<String, Object?>>> rawAllFields() => _db.query('fields');

  /// Re-emits the whole replica after a server restore. One transaction and one
  /// insert batch instead of two round trips per field.
  Future<void> queueExistingFields(Iterable<Map<String, Object?>> rows) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert('outbox', {
          'id': _uuid(),
          'entity': row['entity'],
          'entity_id': row['entity_id'],
          'field': row['field'],
          'value': row['value'],
          'ts': row['ts'],
          'device': row['device'],
        });
      }
      await batch.commit(noResult: true);
    });
  }

  /// Queues an already-applied field again, keeping its stored clock.
  Future<void> queueExistingField(Map<String, Object?> row) async {
    final already = await _db.query(
      'outbox',
      where: 'entity = ? AND entity_id = ? AND field = ? AND ts = ?',
      whereArgs: [row['entity'], row['entity_id'], row['field'], row['ts']],
      limit: 1,
    );
    if (already.isNotEmpty) return;
    await _db.insert('outbox', {
      'id': _uuid(),
      'entity': row['entity'],
      'entity_id': row['entity_id'],
      'field': row['field'],
      'value': row['value'],
      'ts': row['ts'],
      'device': row['device'],
    });
  }

  /// Replaces the entire local replica with an explicit local backup. The caller
  /// confirms the destructive step first.
  Future<void> restoreSnapshot(List<Map<String, Object?>> rows) async {
    await _db.transaction((txn) async {
      await txn.delete('fields');
      await txn.delete('outbox');
      await txn.delete('quarantine');
      await txn.delete('rejected');
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert('fields', {
          'entity': row['entity'],
          'entity_id': row['entity_id'],
          'field': row['field'],
          'value': row['value'],
          'ts': row['ts'],
          'device': row['device'],
        });
      }
      await batch.commit(noResult: true);
      await _bumpCacheEpoch(txn);
    });
    _invalidateEntities();
    onWrite?.call();
  }

  Future<void> dropOutbox(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete('outbox', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  /// Deletes a purged entity locally and forgets any queued write for it.
  Future<void> purgeEntity(String entity, String id) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'fields',
        where: 'entity = ? AND entity_id = ?',
        whereArgs: [entity, id],
      );
      await txn.delete(
        'outbox',
        where: 'entity = ? AND entity_id = ?',
        whereArgs: [entity, id],
      );
      await _bumpCacheEpoch(txn);
    });
    _invalidateEntities();
  }

  static String _uuid() => const Uuid().v4();
}

/// One change the server refused: which item and field, the value that was
/// refused (JSON text) and the server's reason.
class RejectedChange {
  const RejectedChange({
    required this.opId,
    required this.entity,
    required this.entityId,
    required this.field,
    required this.value,
    required this.reason,
    required this.at,
    this.title,
  });

  /// The same refusal with the item's current name, for display.
  RejectedChange withTitle(String? title) => RejectedChange(
    opId: opId,
    entity: entity,
    entityId: entityId,
    field: field,
    value: value,
    reason: reason,
    at: at,
    title: title,
  );

  /// The item's title or name when it still exists, else null.
  final String? title;

  final String opId;
  final String entity;
  final String entityId;
  final String field;
  final String value;
  final String reason;
  final int at;
}
