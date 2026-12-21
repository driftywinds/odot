import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../e2ee/crypto.dart';
import '../e2ee/fields.dart';
import '../e2ee/scope.dart';
import '../e2ee/session.dart';
import '../util/log.dart';
import 'clock.dart';
import 'db.dart';
import 'note_appends.dart';
import 'rich_notes.dart';

/// How far a running exchange has got. [total] is the number of operation-log
/// positions the server said were left when the exchange started, or null when
/// the server could not tell us (an older server, or an offline start).
class SyncProgress {
  const SyncProgress({
    required this.pulled,
    required this.pages,
    required this.done,
    required this.total,
  });

  /// Operations applied from the pull so far.
  final int pulled;

  /// Round trips made so far.
  final int pages;

  /// Operation-log positions covered by this exchange.
  final int done;

  /// Operation-log positions this exchange has to cover, when known.
  final int? total;

  /// 0..1, or null while the total is unknown.
  double? get fraction {
    final all = total;
    if (all == null || all <= 0) return null;
    return (done / all).clamp(0.0, 1.0);
  }
}

/// What one exchange did, for the status line and for tests.
class SyncResult {
  const SyncResult({
    required this.applied,
    required this.pulled,
    required this.rejected,
    required this.pending,
    required this.pages,
  });

  final int applied;
  final int pulled;
  final int rejected;
  final int pending;
  final int pages;

  bool get ok => rejected == 0;
}

/// The offline engine: push what is queued, pull everything after the cursor,
/// apply it under the same last-writer-wins rule the server uses.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.client,
    required this.clock,
    this.localOnly = false,
  });

  final OdotDb db;
  final ApiClient client;
  final HybridClock clock;

  /// An offline account has no server: the outbox is still the durable change
  /// log, but no exchange or live socket is attempted.
  final bool localOnly;

  static const _features = ['clock_skew', 'latest_docs', 'backfill_ack'];
  static const _maxPages = 20;

  /// A first copy walks the whole log in one exchange; this is a safety stop,
  /// not a page budget. 5,000 pages is five million operations.
  static const _maxFullSyncPages = 5000;

  int _cursor = 0;
  String? _generation;
  int _backfillSeq = 0;
  bool _running = false;
  DateTime? _lastSync;
  ApiException? _failure;
  int _pending = 0;

  /// True once an exchange has pulled every page up to the server's head and
  /// sent everything this device had queued. The first copy of an account is
  /// not usable until then; later launches read it before touching the network.
  bool _fullSyncDone = false;
  bool get fullSyncDone => _fullSyncDone;

  final _status = StreamController<void>.broadcast();

  Stream<void> get changes => _status.stream;
  DateTime? get lastSync => _lastSync;

  /// The last exchange failure, so the caller can decide how to word it: the raw
  /// socket text is not what a person should read.
  ApiException? get failure => _failure;

  String? get error => _failure?.message;
  bool get isRunning => _running;
  int get pending => _pending;

  /// The server position this device has read up to.
  int get cursorForTest => _cursor;
  bool get hasCachedCursor => _cursor > 0;

  /// Loads the stored cursor, generation and device id. The device id is made
  /// once and kept: the server uses it to skip a device's own ops.
  Future<void> open() async {
    _cursor = await db.metaInt('sync.cursor');
    _generation = await db.meta('sync.generation');
    _backfillSeq = await db.metaInt('sync.backfillSeq');
    _fullSyncDone = localOnly || await db.metaInt('sync.full') == 1;
    _deviceId = await _loadDeviceId();
  }

  /// The device id is made once per install and never changes: the server uses
  /// it to skip a device's own ops when it pulls.
  Future<String> _loadDeviceId() async {
    final stored = await db.meta('device.id');
    if (stored != null && stored.isNotEmpty) return stored;
    final id = 'otda:${_randomId()}';
    await db.setMeta('device.id', id);
    return id;
  }

  String get device => _deviceId;
  String _deviceId = '';

  /// One full run: drain the outbox, then pull until the server says done.
  ///
  /// [fullSync] walks the whole log in this one call (the first copy of an
  /// account) instead of stopping after [_maxPages] pages. [onProgress] is
  /// called after every page; a first copy of a 10,000-task account is about
  /// 105,000 operations, so 106 pages, and the gate needs to say how far it is.
  /// One exchange at a time. A timer, a wake-up and pull-to-refresh can collide;
  /// they all await the same future instead of receiving an empty "success".
  Future<SyncResult> exchange({
    bool fullSync = false,
    void Function(SyncProgress)? onProgress,
  }) {
    final inFlight = _inFlight;
    if (inFlight != null) {
      _runAgain = true;
      return inFlight;
    }
    final future = _exchangeOnce(fullSync: fullSync, onProgress: onProgress);
    _inFlight = future;
    future.whenComplete(() {
      _inFlight = null;
      if (_runAgain && !localOnly) {
        _runAgain = false;
        unawaited(
          exchange().catchError(
            (Object _) => const SyncResult(
              applied: 0,
              pulled: 0,
              rejected: 0,
              pending: 0,
              pages: 0,
            ),
          ),
        );
      }
    }).ignore();
    return future;
  }

  Future<SyncResult>? _inFlight;
  bool _runAgain = false;

  Future<SyncResult> _exchangeOnce({
    bool fullSync = false,
    void Function(SyncProgress)? onProgress,
  }) async {
    if (localOnly) {
      return const SyncResult(
        applied: 0,
        pulled: 0,
        rejected: 0,
        pending: 0,
        pages: 0,
      );
    }
    if (_deviceId.isEmpty) {
      _deviceId = await _loadDeviceId();
    }
    if (_running)
      return const SyncResult(
        applied: 0,
        pulled: 0,
        rejected: 0,
        pending: 0,
        pages: 0,
      );
    // An encrypted account with no key here must not pull: the batch would land as
    // ciphertext in the replica. The app asks for the passphrase instead.
    _running = true;
    _failure = null;
    _status.add(null);

    var applied = 0;
    var pulled = 0;
    var rejected = 0;
    var pages = 0;
    var more = true;
    final sent = <String>{};
    var startCursor = _cursor;
    var reseeds = 0;
    // After the server refuses a whole batch as invalid, send one op per request
    // so the offending change is found, recorded as rejected and dropped,
    // instead of blocking every other change (and retrying forever).
    var isolate = false;
    try {
      final scope = E2eeSession.instance.enabled
          ? await E2eeScope.load(db)
          : null;
      // The head is a cheap push-only exchange (no pull). Its cursor is the last
      // position of this account's log, so `head - start` is what this copy has to
      // cover: enough for a progress bar. A server that does not know push_only
      // answers with a page instead; then the total stays unknown.
      final head = fullSync ? await _probeHead() : null;
      final total = head != null && head > startCursor
          ? head - startCursor
          : null;

      final maxPages = fullSync ? _maxFullSyncPages : _maxPages;
      while (pages < maxPages) {
        final queued = await db.pendingOps();
        _pending = queued.length;
        final ops = <Map<String, dynamic>>[];
        final batchIds = <String>[];
        for (final row in queued) {
          // Keep the adjacent created_by and created_at writes in one batch.
          // The server refuses a late creator once a task already exists.
          if (ops.length == 499 &&
              row['entity'] == 'task' &&
              row['field'] == 'created_by')
            break;
          if (!sent.add(row['id'] as String))
            continue; // already pushed, not yet acknowledged
          final requestEntity = row['entity'] as String;
          final requestId = row['entity_id'] as String;
          final personal =
              scope == null || await scope.personal(requestEntity, requestId);
          ops.add({
            'id': row['id'],
            'entity': requestEntity,
            'entityId': requestId,
            'field': row['field'],
            'value': E2eeSession.instance.seal(
              requestEntity,
              requestId,
              row['field'] as String,
              jsonDecode(row['value'] as String),
              personal: personal,
            ),
            'ts': row['ts'],
            'device': row['device'],
          });
          batchIds.add(row['id'] as String);
          if (ops.length >= 500 || isolate) break;
        }

        final body = <String, dynamic>{
          'device': _deviceId,
          'cursor': _cursor,
          'ops': ops,
          'features': _features,
          if (_backfillSeq > 0) 'backfillAck': _backfillSeq,
        };

        odotLog(
          'sync: posting page ${pages + 1} with ${ops.length} op(s), cursor=$_cursor',
        );
        final Object? response;
        try {
          response = await client.post('/api/v1/sync', body: body);
        } on ApiException catch (e) {
          odotLog('sync: POST failed: $e');
          // 400/422 on a push is the server calling a change invalid, not an
          // outage. Narrow it down; never leave it queued to fail again.
          if ((e.status == 400 || e.status == 422) && ops.isNotEmpty) {
            if (ops.length > 1) {
              isolate = true;
              sent.removeAll(batchIds);
              continue;
            }
            final row = queued.firstWhere((r) => r['id'] == batchIds.single);
            final reason = e.message.isEmpty ? e.code : e.message;
            await db.recordRejected(
              row,
              e.field == null ? reason : '${e.field}: $reason',
            );
            await db.dropOutbox(batchIds);
            rejected++;
            odotLog(
              'sync: invalid ${row['entity']}/${row['entity_id']}/${row['field']}: $reason',
            );
            continue;
          }
          rethrow;
        } on Object catch (e) {
          odotLog('sync: POST failed: $e');
          rethrow;
        }
        final json = response as Map<String, dynamic>;
        pages++;
        odotLog(
          'sync: page $pages applied=${json['applied']} ops=${(json['ops'] as List?)?.length ?? 0}',
        );

        // The server took the batch (applied or duplicates): the outbox rows go.
        if (ops.isNotEmpty) {
          sent.addAll(batchIds);
          await db.dropOutbox(batchIds);
        }
        applied += (json['applied'] as num?)?.toInt() ?? 0;

        // Refused ops are a verdict: drop them locally instead of retrying forever,
        // but keep the refused value and reason so the divergence is visible.
        final rejectedOps = (json['rejected'] as List?) ?? const [];
        final rejectedIds = <String>[];
        final queuedById = {for (final row in queued) row['id']: row};
        for (final r in rejectedOps) {
          if (r is! Map || r['id'] == null) continue;
          final id = r['id'].toString();
          rejectedIds.add(id);
          final row = queuedById[id];
          if (row != null) {
            final reason =
                (r['reason'] ?? r['message'] ?? r['code'] ?? 'rejected')
                    .toString();
            await db.recordRejected(row, reason);
            odotLog(
              'sync: rejected ${row['entity']}/${row['entity_id']}/${row['field']}: $reason',
            );
          }
        }
        await db.dropOutbox(rejectedIds);
        rejected += rejectedOps.length;

        // Apply everything pulled, newest winner per field. A malformed or
        // undecryptable op is quarantined instead of aborting the whole page.
        final incoming = (json['ops'] as List?) ?? const [];
        final page = <Map<String, dynamic>>[];
        for (final raw in incoming) {
          if (raw is! Map) {
            await db.quarantineOp({'value': raw}, 'op is not an object');
            continue;
          }
          final op = raw.cast<String, dynamic>();
          try {
            final opened = E2eeSession.instance.enabled
                ? E2eeSession.instance.openOp(op)
                : op;
            page.add(opened);
          } on Object catch (e) {
            await db.quarantineOp(op, 'decrypt: $e');
            odotLog('sync: quarantined ${op['id']}: $e');
          }
        }
        // A rich-note write is a Yjs update: union it with the document this
        // device already has before applying the page, so concurrent rich edits
        // merge instead of losing one side to the field-level LWW rule.
        for (final op in page) {
          final entity = op['entity']?.toString() ?? '';
          if (!const {'task', 'project', 'note'}.contains(entity) ||
              op['field'] != 'notes_doc') {
            continue;
          }
          final value = op['value']?.toString() ?? '';
          if (!value.startsWith('ydoc:v1:')) continue;
          try {
            final id = op['entityId'].toString();
            final local =
                (await db.entity(entity, id))?['notes_doc']?.toString() ?? '';
            if (!local.startsWith('ydoc:v1:')) continue;
            final merged = await RichNotes.mergeInfo(local, value);
            if (!merged.changed) continue;
            op['value'] = merged.doc;
            final sealed = await db.outboxSealer?.call(entity, id, {
              'notes_doc': merged.doc,
            });
            await db.enqueueField(
              entity,
              id,
              'notes_doc',
              sealed?['notes_doc'] ?? merged.doc,
              await clock.next(),
              _deviceId,
            );
            final description = await RichNotes.project(merged.doc);
            if (description != null) {
              final sealedDescription = await db.outboxSealer?.call(
                entity,
                id,
                {'description': description},
              );
              await db.enqueueField(
                entity,
                id,
                'description',
                sealedDescription?['description'] ?? description,
                await clock.next(),
                _deviceId,
              );
            }
          } on Object catch (e) {
            odotLog('sync: notes merge failed: $e');
          }
        }
        await db.applyOps(
          page,
          onQuarantine: (op, reason) =>
              odotLog('sync: quarantined ${op['id']}: $reason'),
        );
        // A rich-note write carries the Yjs document; project it so the list and
        // the plain editor see the same Markdown instead of a stale description.
        for (final op in page) {
          final entity = op['entity']?.toString() ?? '';
          if (!const {'task', 'project', 'note'}.contains(entity) ||
              op['field'] != 'notes_doc') {
            continue;
          }
          final value = op['value']?.toString() ?? '';
          if (!value.startsWith('ydoc:v1:')) continue;
          try {
            final projection = await RichNotes.project(value);
            if (projection != null) {
              await db.setLocalValue(
                entity,
                op['entityId'].toString(),
                'description',
                projection,
              );
            }
          } on Object catch (e) {
            odotLog('sync: notes projection failed: $e');
          }
        }
        // An append is a separate `appends.<id>` op. Fold it after the page is
        // durable, so the text reaches the document and the projection together.
        final appendTargets = <String>{};
        for (final op in page) {
          final entity = op['entity']?.toString() ?? '';
          if (!const {'task', 'project', 'note'}.contains(entity)) continue;
          final field = op['field']?.toString() ?? '';
          if (!field.startsWith('appends.')) continue;
          appendTargets.add('$entity:${op['entityId']}');
        }
        for (final target in appendTargets) {
          final split = target.indexOf(':');
          await foldPendingAppends(
            db: db,
            clock: clock,
            device: _deviceId,
            entity: target.substring(0, split),
            entityId: target.substring(split + 1),
          );
        }
        // Plaintext that arrives for a personal field (a REST write, an import or
        // an old client) is encrypted on sight: queue the sealed value, keep the
        // local one readable. Shared projects are never encrypted.
        if (E2eeSession.instance.sealing && page.isNotEmpty) {
          final incomingScope = await E2eeScope.load(db);
          for (final op in page) {
            final entity = op['entity']?.toString() ?? '';
            final id = op['entityId']?.toString() ?? '';
            final field = op['field']?.toString() ?? '';
            final value = op['value'];
            if (!isContentField(entity, field) || isEnvelope(value)) continue;
            final text = contentToString(entity, field, value);
            if (text == null || text.isEmpty) continue;
            if (!await incomingScope.personal(entity, id)) continue;
            final sealed = E2eeSession.instance.seal(
              entity,
              id,
              field,
              value,
              personal: true,
            );
            if (sealed is String && sealed != value) {
              await db.enqueueField(
                entity,
                id,
                field,
                sealed,
                await clock.next(),
                _deviceId,
              );
            }
          }
        }
        for (final op in page) {
          clock.observe(((op['ts'] as num?) ?? 0).toInt());
        }
        pulled += page.length;

        for (final p in (json['purged'] as List?) ?? const []) {
          if (p is Map)
            await db.purgeEntity(
              p['entity'].toString(),
              p['entityId'].toString(),
            );
        }

        _cursor = (json['cursor'] as num?)?.toInt() ?? _cursor;
        // A first login on a long history is hundreds of pages of ops: give the
        // frame loop a turn between them so the app stays answerable (and is not
        // mistaken for hung while it catches up).
        await Future<void>.delayed(Duration.zero);
        await db.setMetaInt('sync.cursor', _cursor);
        _backfillSeq = (json['backfillSeq'] as num?)?.toInt() ?? 0;
        if (_backfillSeq > 0)
          await db.setMetaInt('sync.backfillSeq', _backfillSeq);
        more = json['hasMore'] == true;
        // A page can leave the outbox non-empty (more queued than one batch);
        // go round again to send it even when the pull is finished.
        if (!more && await db.outboxCount() > 0) more = true;
        onProgress?.call(
          SyncProgress(
            pulled: pulled,
            pages: pages,
            done: _cursor - startCursor,
            total: total,
          ),
        );

        final serverTime = (json['serverTime'] as num?)?.toInt();
        if (serverTime != null) await clock.adopt(serverTime);

        if (json['memberships'] != null) {
          await db.setMeta('sync.memberships', jsonEncode(json['memberships']));
        }
        if (json['workspaces'] != null) {
          await db.setMeta('sync.workspaces', jsonEncode(json['workspaces']));
        }

        final generation = json['generation']?.toString();
        if (generation != null && generation.isNotEmpty) {
          if (_generation != null && _generation != generation) {
            // A generation change is a server restore, not a normal page. More
            // than one in a single exchange means the server keeps invalidating
            // the history (or a proxy is rewriting it): stop rather than loop
            // forever with the sync spinner up.
            if (++reseeds > 2) {
              throw const ApiException(
                0,
                'sync_generation_loop',
                'the server keeps changing its sync generation',
              );
            }
            // The server was restored from a backup: re-send everything we hold
            // with the clocks we already stored, then read the log again. The page
            // that detected the change belongs to the old history, so this run
            // must not conclude "complete" from its hasMore=false.
            await _reseed();
            startCursor = 0;
            _generation = generation;
            await db.setMeta('sync.generation', generation);
            more = true;
            onProgress?.call(
              SyncProgress(pulled: pulled, pages: pages, done: 0, total: null),
            );
            continue;
          }
          _generation = generation;
          await db.setMeta('sync.generation', generation);
        }
        if (!more) break;
      }

      if (more) {
        // The safety stop was reached before the head. A first copy must never
        // claim completeness; a normal exchange simply keeps the cursor and the
        // next tick continues from there.
        if (!fullSync) {
          _pending = await db.outboxCount();
          _lastSync = DateTime.now();
          return SyncResult(
            applied: applied,
            pulled: pulled,
            rejected: rejected,
            pending: _pending,
            pages: pages,
          );
        }
        throw const ApiException(
          0,
          'sync_incomplete',
          'the server has more history than one pass can carry; try again to continue',
        );
      }
      _fullSyncDone = true;
      await db.setMetaInt('sync.full', 1);
      _pending = await db.outboxCount();
      _lastSync = DateTime.now();
      return SyncResult(
        applied: applied,
        pulled: pulled,
        rejected: rejected,
        pending: _pending,
        pages: pages,
      );
    } on ApiException catch (e) {
      _failure = e;
      rethrow;
    } finally {
      _running = false;
      _status.add(null);
    }
  }

  /// The newest position of this account's log, without pulling anything.
  ///
  /// The sync request accepts `push_only`: the server applies the (empty) batch
  /// and answers its head cursor. That is the denominator of the first-copy
  /// progress bar. A server without the feature answers with a page of ops
  /// instead; those are ignored and the total stays unknown, which only costs
  /// the bar, not correctness.
  Future<int?> _probeHead() async {
    try {
      final response = await client.post(
        '/api/v1/sync',
        body: {
          'device': _deviceId,
          'cursor': _cursor,
          'ops': const <Object>[],
          'features': [..._features, 'push_only'],
        },
      );
      if (response is! Map) return null;
      final ops = response['ops'];
      if (response['hasMore'] == true || (ops is List && ops.isNotEmpty))
        return null;
      final cursor = (response['cursor'] as num?)?.toInt();
      return cursor == null || cursor < _cursor ? null : cursor;
    } on Object catch (e) {
      odotLog('sync: head probe failed: $e');
      return null;
    }
  }

  /// After a restore, every stored field is re-emitted with its stored clock so
  /// the server ends up with exactly the state this device has.
  Future<void> _reseed() async {
    final rows = await db.rawAllFields();
    await db.queueExistingFields(rows);
    _cursor = 0;
    await db.setMetaInt('sync.cursor', 0);
    // The restored server's log is a new history, so the copy is not complete
    // until it has been read again.
    _fullSyncDone = false;
    await db.setMetaInt('sync.full', 0);
  }

  static String _randomId() => const Uuid().v4();

  // ---- live updates ------------------------------------------------------

  StreamSubscription<String>? _liveSubscription;
  Timer? _reconnect;
  Timer? _liveWatchdog;
  bool _live = false;
  bool _liveStopped = false;
  int _backoffSeconds = 1;

  bool get isLive => _live;

  /// The server sends SSE comments only occasionally; a silently dead socket
  /// otherwise leaves `_live` true forever. Any line, including a heartbeat,
  /// resets this watchdog.
  void _touchLive() {
    _liveWatchdog?.cancel();
    _liveWatchdog = Timer(const Duration(seconds: 45), _closeLive);
  }

  /// Subscribes to `GET /api/v1/sync/events?device=…`. The stream carries only a
  /// cursor, so a wake-up costs one exchange; a lost event is harmless because
  /// polling continues.
  Future<void> startLive() async {
    if (localOnly) return;
    if (_liveSubscription != null) return;
    _liveStopped = false;
    if (_deviceId.isEmpty) _deviceId = await _loadDeviceId();
    try {
      final response = await client.openStream(
        '/api/v1/sync/events',
        query: {'device': _deviceId},
      );
      if (response.statusCode != 200) {
        _scheduleReconnect();
        return;
      }
      _live = true;
      _backoffSeconds = 1;
      var event = '';
      final buffer = StringBuffer();
      _liveSubscription = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              _touchLive();
              if (line.startsWith('event:')) {
                event = line.substring(6).trim();
              } else if (line.startsWith('data:')) {
                buffer.write(line.substring(5).trim());
              } else if (line.isEmpty) {
                final data = buffer.toString();
                buffer.clear();
                if (event == 'ops' && data.isNotEmpty) _onWake(data);
                event = '';
              }
            },
            onError: (_) => _closeLive(),
            onDone: _closeLive,
            cancelOnError: true,
          );
      _touchLive();
      _status.add(null);
    } on Object {
      _scheduleReconnect();
    }
  }

  void _onWake(String data) {
    int? cursor;
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) cursor = (decoded['cursor'] as num?)?.toInt();
    } on FormatException {
      // a malformed wake-up still means "something changed"
    }
    if (cursor != null && cursor <= _cursor) return; // already read past it
    unawaited(
      exchange().catchError(
        (Object _) => const SyncResult(
          applied: 0,
          pulled: 0,
          rejected: 0,
          pending: 0,
          pages: 0,
        ),
      ),
    );
  }

  void _closeLive() {
    _liveWatchdog?.cancel();
    _liveWatchdog = null;
    _liveSubscription?.cancel();
    _liveSubscription = null;
    _live = false;
    _scheduleReconnect();
    _status.add(null);
  }

  void _scheduleReconnect() {
    if (_liveStopped) return;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: _backoffSeconds), () {
      _backoffSeconds = (_backoffSeconds * 2).clamp(1, 30);
      startLive();
    });
  }

  void stopLive() {
    _liveStopped = true;
    _reconnect?.cancel();
    _reconnect = null;
    _liveWatchdog?.cancel();
    _liveWatchdog = null;
    _liveSubscription?.cancel();
    _liveSubscription = null;
    _live = false;
  }
}
