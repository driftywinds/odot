import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'api/api_client.dart';
import 'api/api_exception.dart';
import 'api/cookie_jar.dart';
import 'appearance_controller.dart';
import 'auth/auth_service.dart';
import 'auth/mfa_service.dart';
import 'auth/session_store.dart';
import 'data/clock.dart';
import 'data/db.dart';
import 'data/failure_meter.dart';
import 'data/instance_theme.dart';
import 'data/repo.dart';
import 'data/server_history.dart';
import 'data/server_version.dart';
import 'data/sync_engine.dart';
import 'e2ee/fields.dart';
import 'e2ee/scope.dart';
import 'e2ee/session.dart';
import 'prefs.dart';
import 'reminders/service.dart';
import 'security/app_lock.dart';
import 'sync_controller.dart';
import 'system_bridge.dart';
import 'ui/font_variations.dart';
import 'util/log.dart';

/// What the first copy of the account is doing. The home screen is only shown
/// once a full pull has reached the server's head and the outbox is empty.
enum SyncGate { syncing, ready, failed, locked }

/// How a local-only account joins a server.
enum LocalLoginChoice {
  /// Keep this device's tasks and merge them with the server's on first sync.
  merge,

  /// Discard this device's tasks and use the server copy.
  replaceLocal,
}

/// The app's session: who is signed in, to which server, with which credential,
/// plus the local replica and the sync loop behind it.
class AppState extends ChangeNotifier {
  AppState({AuthService? auth, SessionStore? store})
    : _auth = auth ?? const AuthService(),
      _store = store ?? SessionStore() {
    appearance.addListener(notifyListeners);
    _syncController = SyncController(
      sync: _syncQuietly,
      canPoll: () => _engine != null && !_engine!.localOnly,
      failed: () => _syncError != null,
      onStartLive: () =>
          unawaited(_engine?.startLive() ?? Future<void>.value()),
      onStopLive: () => _engine?.stopLive(),
    );
  }

  final AuthService _auth;
  final SessionStore _store;

  ApiClient? _client;
  StoredAccount? _account;
  ServerInfo? _server;
  OdotDb? _db;
  SyncEngine? _engine;
  Repo? _repo;
  String? _dbName;
  late final SyncController _syncController;
  bool _restoring = true;
  String? _syncError;
  String? _widgetError;
  String? get widgetError => _widgetError;
  bool _sessionExpired = false;
  bool get sessionExpired => _sessionExpired;
  int _rejectedCount = 0;
  int _quarantineCount = 0;
  String _rejectionReason = '';
  int get rejectedCount => _rejectedCount;
  String? get latestRejectedReason =>
      _rejectionReason.isEmpty ? null : _rejectionReason;
  int get quarantineCount => _quarantineCount;

  /// Every change the server refused, newest first.
  Future<List<RejectedChange>> rejectedChanges() async {
    final db = _db;
    if (db == null) return const [];
    final out = <RejectedChange>[];
    for (final change in await db.rejectedChanges()) {
      final row = await db.entity(change.entity, change.entityId);
      final gone = row == null || row['deleted_at'] != null;
      final name = (row?['title'] ?? row?['name'])?.toString();
      out.add(change.withTitle(gone ? null : name));
    }
    return out;
  }

  /// After a refused item was opened for correction: drop the warnings whose
  /// field now holds a different value (the person fixed it) or whose item is
  /// gone. A field that still holds the refused value keeps its warning, so a
  /// problem that was not fixed is not hidden.
  Future<void> resolveFixedRejections(String entity, String entityId) async {
    final db = _db;
    if (db == null) return;
    final row = await db.entity(entity, entityId);
    final gone = row == null || row['deleted_at'] != null;
    for (final change in await db.rejectedChanges()) {
      if (change.entity != entity || change.entityId != entityId) continue;
      Object? refused;
      try {
        refused = jsonDecode(change.value);
      } on FormatException {
        refused = change.value;
      }
      if (gone || jsonEncode(row[change.field]) != jsonEncode(refused)) {
        await db.clearRejectedOp(change.opId);
      }
    }
    _rejectedCount = await db.rejectedCount();
    _rejectionReason = await db.latestRejectedReason() ?? '';
    notifyListeners();
  }

  /// The person opened a refused item to correct it: drop its warnings. If the
  /// problem is still there, the next sync refuses it again and says so.
  Future<void> resolveRejected(String entity, String entityId) async {
    await _db?.clearRejectedFor(entity, entityId);
    final db = _db;
    if (db != null) {
      _rejectedCount = await db.rejectedCount();
      _rejectionReason = await db.latestRejectedReason() ?? '';
    }
    notifyListeners();
  }

  /// Forgets the whole rejected-changes log so the warning goes away. The edits
  /// stay as they are on this device; the server already dropped them from the
  /// upload queue when it refused them.
  Future<void> dismissRejected() async {
    await _db?.clearRejected();
    _rejectedCount = 0;
    _rejectionReason = '';
    notifyListeners();
  }

  String get rejectionReason => _rejectionReason;

  /// A local-only account: the replica is the app, with no server and no sync.
  bool get isLocalOnly => _account?.isLocal ?? false;

  /// Set while a local account has authenticated to a server but has not chosen
  /// whether to merge or replace its data. The Connect screen shows that choice.
  ApiClient? _pendingClient;
  SignedIn? _pendingSignedIn;
  AuthMethod? _pendingMethod;
  bool get localLoginPending => _pendingSignedIn != null;

  /// The first-copy gate, and how far it has got.
  SyncGate _gate = SyncGate.syncing;
  SyncProgress? _gateProgress;
  String? _gateError;
  DateTime? _gateStarted;
  bool _bootstrapRunning = false;

  /// Resolves when this launch's encryption record check is done, so the first
  /// pull never starts before the device knows it is allowed to store plaintext.
  Future<void> _encryptionReady = Future<void>.value();

  /// Changes whenever the account or its replica is let go, so a slow launch
  /// check can tell that its answer is about a session that is gone.
  int _session = 0;

  /// The second-factor state of the signed-in account, read once per launch and
  /// after an enrolment. A restricted session may only enrol, so the shell has
  /// to route there before opening the replica.
  MfaStatus? _mfaStatus;
  MfaStatus? get mfaStatus => _mfaStatus;
  bool get mfaEnrolmentRequired => _mfaStatus?.restricted == true;

  /// Decides when a failure is worth showing; see [FailureMeter].
  final _failures = FailureMeter();

  /// The font is a device choice, not an account one: it lives in
  /// shared_preferences so it applies before anyone signs in.
  static const _serversPref = 'servers.recent';
  static const appLockPref = 'ui.app_lock';
  static const appLockDelayPref = 'ui.app_lock_delay';
  static const hideRecentsPref = 'ui.hide_recents';
  static const syncIntervalPref = 'sync.interval_seconds';

  /// The instance theme's seeds, kept so the widget popup (which has no network
  /// and no session) can wear the same palette as the app.
  static const _instanceSeedsPref = 'ui.instance_seeds';

  final appearance = AppearanceController();

  /// The app-lock preference is device-local and off by default. The actual
  /// locked/unlocked state lives in [AppLock], not in the account.
  bool _appLockEnabled = false;
  int _appLockDelay = 30;
  bool _hideRecents = false;
  int _syncInterval = 30;
  int get syncIntervalSeconds => _syncInterval;

  /// The accent the person picked, `#rrggbb`, or null to follow the instance.

  /// The instance theme's seeds for each side, when its default is an
  /// `instance:` theme. The app uses these only while no accent is chosen.
  Map<String, dynamic>? _instanceLightSeeds;
  Map<String, dynamic>? _instanceDarkSeeds;

  String get themeChoice => appearance.themeChoice;
  ThemeMode get themeMode => appearance.themeMode;
  String get darkStyle => appearance.darkStyle;
  bool get amoled => appearance.amoled;
  String get density => appearance.density;
  bool get compact => appearance.compact;
  String get rowDetails => appearance.rowDetails;
  bool get useAllo => appearance.useAllo;
  double get textScale => appearance.textScale;
  bool get showWeekStats => appearance.showWeekStats;
  bool get showDailyNoteCard => appearance.showDailyNoteCard;
  bool get appLockEnabled => _appLockEnabled;
  Duration get appLockDelay => Duration(seconds: _appLockDelay);
  bool get hideRecents => _hideRecents;
  String? get accentHex => appearance.accentHex;
  Map<String, dynamic>? get instanceLightSeeds => _instanceLightSeeds;
  Map<String, dynamic>? get instanceDarkSeeds => _instanceDarkSeeds;

  /// The signed-in account's picture, downloaded once per version. Zero versions
  /// mean the account has none, and the avatar falls back to initials.
  Uint8List? _avatarBytes;
  Uint8List? get avatarBytes => _avatarBytes;
  DateTime? _lastSync;

  ApiClient? get client => _client;

  /// True when the server's account has a key record this device cannot open: the
  /// app asks for the passphrase and syncs nothing meanwhile.
  final e2eeLocked = ValueNotifier<bool>(false);
  Future<void>? _encryptionRefresh;
  DateTime? _lastEncryptionCheck;

  /// Re-reads the server's key record. The server is authoritative: turning E2EE
  /// off in the web app deletes it, and the device must notice even when it holds
  /// a cached record and key from before. A 404/empty record clears the local key.
  Future<void> refreshEncryption({bool force = false}) {
    final client = _client;
    if (client == null || isLocalOnly) return Future<void>.value();
    final last = _lastEncryptionCheck;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 60)) {
      return Future<void>.value();
    }
    final running = _encryptionRefresh;
    if (running != null) return running;
    final run = () async {
      try {
        await E2eeSession.instance.fetchRecord(client);
      } on Object catch (e) {
        // Offline or the route is missing: keep what this device knows.
        odotLog('ODOT/e2ee: record refresh failed: $e');
      } finally {
        _lastEncryptionCheck = DateTime.now();
        e2eeLocked.value =
            E2eeSession.instance.enabled && !E2eeSession.instance.unlocked;
        notifyListeners();
      }
    }();
    _encryptionRefresh = run.whenComplete(() => _encryptionRefresh = null);
    return _encryptionRefresh!;
  }

  /// Encrypts only the outbox copy of content fields, before the write commits.
  /// The replica stays plaintext, so lists and the local threat model are
  /// unchanged; a queued op no longer sits readable on disk waiting for sync.
  Future<Map<String, Object?>> _sealOutbox(
    OdotDb db,
    String entity,
    String entityId,
    Map<String, Object?> fields,
  ) async {
    final session = E2eeSession.instance;
    if (!session.sealing) return const {};
    final scope = await E2eeScope.load(db);
    final projectId = fields['project_id']?.toString();
    final taskId = fields['task_id']?.toString();
    bool personal;
    if (entity == 'task' && projectId != null) {
      personal = !scope.projectShared(projectId);
    } else if (projectId != null) {
      personal = !scope.projectShared(projectId);
    } else if (taskId != null) {
      final task = await db.entity('task', taskId);
      personal = !scope.projectShared(task?['project_id']?.toString());
    } else {
      personal = await scope.personal(entity, entityId);
    }
    final out = <String, Object?>{};
    for (final entry in fields.entries) {
      if (!isContentField(entity, entry.key)) continue;
      final sealed = session.seal(
        entity,
        entityId,
        entry.key,
        entry.value,
        personal: personal,
      );
      if (!identical(sealed, entry.value)) out[entry.key] = sealed;
    }
    return out;
  }

  /// Reads the wrapped key record and keeps what this device already knows. Accounts
  /// without one are untouched: `enabled` stays false and nothing prompts.
  Future<void> loadEncryption() async {
    await _restoreEncryption();
    await _checkEncryption();
  }

  /// What this device already knows. No network, so a launch can wait for it.
  Future<void> _restoreEncryption() async {
    try {
      await E2eeSession.instance.restore();
    } on Object catch (e) {
      odotLog('ODOT/e2ee: restore failed: $e');
    }
  }

  Future<void> _checkEncryption() async {
    final client = _client;
    if (client == null) return;
    // A cached record lets the first exchange start without a round trip, but it
    // must not suppress the server check: the account may have been unencrypted
    // elsewhere since this device last looked.
    if (E2eeSession.instance.record != null) {
      e2eeLocked.value = !E2eeSession.instance.unlocked;
      unawaited(refreshEncryption(force: true));
      return;
    }
    try {
      await E2eeSession.instance
          .fetchRecord(client)
          .timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      // Offline, or the route is missing: the cached copy decides. This must never
      // abort opening the replica, or nothing syncs at all.
      odotLog('ODOT/e2ee: record fetch failed: $e');
    }
    _lastEncryptionCheck = DateTime.now();
    e2eeLocked.value =
        E2eeSession.instance.enabled && !E2eeSession.instance.unlocked;
    notifyListeners();
  }

  /// Called after a successful unlock: the key is in the keystore, so the next
  /// exchange decrypts and the UI can load everything the pull brings.
  Future<void> afterUnlock() async {
    e2eeLocked.value = false;
    final db = _db;
    if (db != null) {
      // What synced before this device was unlocked is ciphertext in the replica.
      await E2eeSession.instance.openLocalReplica(db);
    }
    notifyListeners();
    if (_gate != SyncGate.ready) {
      // The first copy was waiting for the key: run it now.
      await _runBootstrap();
      return;
    }
    await syncNow();
    unawaited(afterDataChanged());
  }

  StoredAccount? get account => _account;
  ServerInfo? get server => _server;
  Repo? get repo => _repo;
  SyncEngine? get engine => _engine;
  bool get isSignedIn => _account != null;
  bool get isRestoring => _restoring;
  String? get syncError => _syncError;
  DateTime? get lastSync => _lastSync;
  bool get isSyncing => _engine?.isRunning ?? false;
  int get pending => _engine?.pending ?? 0;

  /// The first-copy gate. `isReady` is the one thing the shell asks: until it
  /// is true the replica is incomplete and no task screen is shown.
  SyncGate get gate => _gate;
  bool get isReady => _repo != null && _gate == SyncGate.ready;
  SyncProgress? get gateProgress => _gateProgress;
  String? get gateError => _gateError;
  DateTime? get gateStarted => _gateStarted;

  /// Called by the gate's Retry button. Keeps the cursor, so it resumes.
  Future<void> retryGate() async {
    if (_engine == null) return;
    _failures.reset();
    await _runBootstrap();
  }

  /// Reads the account's second-factor state. A server that predates the route
  /// answers 404 and is treated as having none.
  Future<void> refreshMfaStatus() async {
    final client = _client;
    if (client == null) return;
    MfaStatus? status;
    try {
      status = await const MfaService().status(client);
    } on ApiException catch (e) {
      if (e.status == 404) status = MfaStatus.off;
    } on Object {
      // Offline: keep what we know and let sync report the real state.
    }
    if (!identical(client, _client)) return; // signed out meanwhile
    if (status != null) _mfaStatus = status;
    notifyListeners();
  }

  /// Re-confirms identity for the server's step-up routes (second factor,
  /// tokens, passkeys, secret-holding settings). A session cookie is required;
  /// an API token cannot step up.
  Future<void> reauth({String? password, String? code}) async {
    final client = _client;
    if (client == null)
      throw const ApiException(0, 'not_signed_in', 'sign in first');
    await _auth.reauth(client, password: password, code: code);
  }

  /// Called after the restricted session confirmed an enrolment: the replica can
  /// now open, unless a launch already did, and syncing begins.
  Future<void> finishMfaEnrolment() async {
    await refreshMfaStatus();
    if (_mfaStatus?.restricted == true) return; // still required: stay here
    final engine = _engine;
    if (engine == null) {
      await _openReplica();
    } else {
      _beginSync(engine);
    }
    notifyListeners();
  }

  /// The servers this device has signed in to, most recent first.
  Future<List<String>> recentServers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_serversPref) ?? const [];
    } on Object {
      return const [];
    }
  }

  /// Keeps the address that just worked, newest first, without duplicates.
  Future<void> _rememberServer(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = rememberServer(
        prefs.getStringList(_serversPref) ?? const [],
        url,
      );
      await prefs.setStringList(_serversPref, list);
    } on Object {
      // remembering is a convenience, never a failure
    }
  }

  /// Reads the device-only preferences. Called once at start-up.
  Future<void> loadLocalPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await appearance.load(prefs);
      _appLockEnabled = prefs.getBool(appLockPref) ?? false;
      _appLockDelay = (prefs.getInt(appLockDelayPref) ?? 30).clamp(0, 300);
      _hideRecents = prefs.getBool(hideRecentsPref) ?? false;
      _syncInterval = (prefs.getInt(syncIntervalPref) ?? 30).clamp(15, 3600);
      _syncController.setIntervalSeconds(_syncInterval);
      AppLock.instance.setEnabled(_appLockEnabled);
      unawaited(SystemBridge.setSecureScreen(_hideRecents));
      _readInstanceSeeds(prefs.getString(_instanceSeedsPref));
    } on Object {
      // a missing store keeps the default look
    }
    notifyListeners();
  }

  void _readInstanceSeeds(String? stored) {
    if (stored == null || stored.isEmpty) return;
    try {
      final json = jsonDecode(stored);
      if (json is! Map) return;
      final light = json['light'];
      final dark = json['dark'];
      if (_instanceLightSeeds == null && light is Map) {
        _instanceLightSeeds = Map<String, dynamic>.from(light);
      }
      if (_instanceDarkSeeds == null && dark is Map) {
        _instanceDarkSeeds = Map<String, dynamic>.from(dark);
      }
    } on Object {
      // a damaged copy is only a missing palette
    }
  }

  /// Reads the profile's picture version and, when there is one, its bytes.
  /// A picture is decoration: failing to get it must never break signing in.
  Future<void> _loadAvatar() async {
    final client = _client;
    final account = _account;
    if (client == null || account == null) return;
    try {
      final profile = await const AuthService().me(client);
      final raw = profile['avatarVersion'];
      final version = raw is num ? raw.toInt() : 0;
      final id = Uri.encodeComponent(account.userId);
      // The version is omitted when it is 0, and a server that has a picture does
      // not always report one: ask for the picture anyway and let 404 mean none.
      final suffix = version > 0 ? '?v=$version' : '';
      Uint8List? bytes;
      try {
        bytes = await client.getBytes('/api/v1/users/$id/avatar$suffix');
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
      }
      _avatarBytes = bytes;
    } on Object {
      _avatarBytes = null;
    }
    notifyListeners();
  }

  Future<void> setThemeChoice(String choice) =>
      appearance.setThemeChoice(choice);

  /// `dark` or `amoled`, independent of whether the app is in light or dark.
  Future<void> setDarkStyle(String style) => appearance.setDarkStyle(style);

  Future<void> setDensity(String value) => appearance.setDensity(value);

  /// App text size, clamped to the range the settings slider offers.
  Future<void> setTextScale(double value) => appearance.setTextScale(value);

  Future<void> setRowDetails(String value) => appearance.setRowDetails(value);

  Future<void> setShowWeekStats(bool value) =>
      appearance.setShowWeekStats(value);

  Future<void> setShowDailyNoteCard(bool value) =>
      appearance.setShowDailyNoteCard(value);

  /// Turns the UI lock on or off. Enabling from Settings passes `lock: false`
  /// because the user just authenticated; a cold start locks it.
  Future<void> setAppLockEnabled(bool value, {bool lock = true}) async {
    _appLockEnabled = value;
    AppLock.instance.setEnabled(value, lock: lock);
    notifyListeners();
    await const BoolPref(appLockPref).write(value);
  }

  /// Seconds the app may stay in the background before asking again. 0 locks on
  /// every pause; 30/60/300 are the selectable graces.
  Future<void> setAppLockDelay(int seconds) async {
    _appLockDelay = seconds.clamp(0, 300);
    notifyListeners();
    await const IntPref(appLockDelayPref).write(_appLockDelay);
  }

  Future<void> setHideRecents(bool value) async {
    _hideRecents = value;
    notifyListeners();
    await SystemBridge.setSecureScreen(value);
    await const BoolPref(hideRecentsPref).write(value);
  }

  /// Changes the foreground sync cadence. The value is device-local: it is a
  /// battery/network choice, not an account preference that should follow other
  /// devices.
  Future<void> setSyncInterval(int seconds) async {
    _syncInterval = seconds.clamp(15, 3600);
    _syncController.setIntervalSeconds(_syncInterval);
    notifyListeners();
    await const IntPref(syncIntervalPref).write(_syncInterval);
  }

  /// The accent colour (`#rrggbb`), or null to follow the instance default.
  Future<void> setAccent(String? hex) => appearance.setAccent(hex);

  Future<void> _setPref(String key, String value) =>
      StringPref(key).write(value);

  /// Reads the instance theme and keeps the seeds of its default light/dark
  /// theme. Only `instance:<id>` defaults are used; a built-in default keeps
  /// the app's own palette, which is the same OpenTodo look.
  Future<void> loadInstanceTheme() async {
    final client = _client;
    if (client == null) return;
    try {
      final json =
          await client.get('/api/v1/themes/instance') as Map<String, dynamic>;
      final seeds = instanceThemeSeeds(json);
      _instanceLightSeeds = seeds.light;
      _instanceDarkSeeds = seeds.dark;
      notifyListeners();
      await _setPref(
        _instanceSeedsPref,
        jsonEncode({'light': seeds.light, 'dark': seeds.dark}),
      );
    } on Object {
      // Older servers, offline, or no instance theme: keep the app's palette.
    }
  }

  Future<void> setUseAllo(bool value) => appearance.setUseAllo(value);

  /// Allo's three axes: weight, roundness and optical size.
  AlloFontSettings get font => appearance.font;

  Future<void> setFontWeight(int value) => appearance.setFontWeight(value);

  Future<void> setFontRoundness(int value) =>
      appearance.setFontRoundness(value);

  Future<void> setFontOptical(int value) => appearance.setFontOptical(value);

  /// system or a shipped language code. The device preference; the catalogs
  /// and the switch are OpenTodo's runtime (lib/src/i18n).
  String get languageChoice => appearance.language;

  Future<void> setLanguage(String value) async {
    await appearance.setLanguage(value);
    unawaited(afterDataChanged());
  }

  StoredAccount _localAccount({
    required String dbName,
    String userName = 'Odot',
  }) => StoredAccount(
    serverUrl: '',
    jar: CookieJar(),
    method: AuthMethod.local,
    userId: 'local',
    userName: userName,
    dbName: dbName,
  );

  String _replicaName(StoredAccount account) {
    if (account.dbName != null) return account.dbName!;
    if (account.isLocal) return 'otda-local.db';
    return account.userId.isEmpty ? 'otda.db' : 'otda-${account.userId}.db';
  }

  /// Starts the app with no server. The local replica is created on first use.
  Future<void> useOffline() async {
    await _closeReplica();
    await E2eeSession.instance.forget();
    final local = _localAccount(dbName: 'otda-local.db');
    await _store.write(local);
    _account = local;
    _client = null;
    _server = null;
    _gate = SyncGate.syncing;
    await _openReplica();
    notifyListeners();
  }

  /// Keeps the current replica but stops syncing and forgets the server session.
  Future<void> detachToLocal() async {
    final account = _account;
    final name = _dbName ?? 'otda-local.db';
    await _closeReplica();
    final local = _localAccount(
      dbName: name,
      userName: account?.userName.isNotEmpty == true
          ? account!.userName
          : 'Odot',
    );
    await _store.write(local);
    await E2eeSession.instance.forget();
    _account = local;
    _client = null;
    _server = null;
    _gate = SyncGate.syncing;
    await _openReplica();
    notifyListeners();
  }

  Future<void> _closeReplica() async {
    _session++;
    _syncController.stop();
    _engine?.stopLive();
    await _db?.close();
    _db = null;
    _engine = null;
    _repo = null;
    _dbName = null;
    _gate = SyncGate.syncing;
  }

  /// Called by ConnectScreen after a local account authenticated. Merge keeps the
  /// local replica and lets the first exchange push the outbox and pull the
  /// server's log; replaceLocal opens the server's normal account replica.
  Future<void> completeLocalSignIn(LocalLoginChoice choice) async {
    final client = _pendingClient;
    final signed = _pendingSignedIn;
    final method = _pendingMethod;
    if (client == null || signed == null || method == null) return;
    final name = _dbName;
    if (choice == LocalLoginChoice.merge && _db != null) {
      await _db!.setMeta('sync.full', '0');
      await _db!.setMeta('sync.cursor', '0');
      await _db!.setMeta('sync.generation', '');
      await _db!.setMeta('sync.backfillSeq', '0');
    }
    final account = StoredAccount(
      serverUrl: client.baseUrl.toString(),
      jar: client.jar,
      method: method,
      token: method == AuthMethod.token ? client.token : null,
      userId: signed.userId,
      userEmail: signed.email,
      userName: signed.name,
      userRole: signed.role,
      dbName: choice == LocalLoginChoice.merge ? name : null,
    );
    await _closeReplica();
    await _store.write(account);
    await _rememberServer(account.serverUrl);
    _client = client;
    _account = account;
    _pendingClient = null;
    _pendingSignedIn = null;
    _pendingMethod = null;
    _server = await _auth.health(client);
    await refreshMfaStatus();
    if (mfaEnrolmentRequired) {
      notifyListeners();
      return;
    }
    _encryptionReady = loadEncryption();
    await _encryptionReady;
    await _openReplica();
    unawaited(loadInstanceTheme());
    unawaited(_loadAvatar());
    notifyListeners();
  }

  void cancelLocalSignIn() {
    _pendingClient?.close();
    _pendingClient = null;
    _pendingSignedIn = null;
    _pendingMethod = null;
    notifyListeners();
  }

  /// Reloads the stored session, checks it still works, opens the replica.
  ///
  /// Nothing here waits for the server: the tasks are already on the device, and
  /// a slow server used to hold the start-up spinner for minutes. The session,
  /// the second factor and the server version are checked behind the open lists.
  Future<void> restore() async {
    try {
      final stored = await _store.read();
      if (stored == null) return;
      if (stored.isLocal) {
        _account = stored;
        _client = null;
        _server = null;
        await E2eeSession.instance.forget();
        await _openReplica();
        return;
      }
      final client = ApiClient(
        baseUrl: Uri.parse(stored.serverUrl),
        jar: CookieJar(stored.jar.cookies),
        token: stored.token,
      );
      _account = stored;
      _client = client;
      // The replica is named after the user id. A record without one, from an
      // early build, has to ask the server first.
      final askFirst = stored.userId.isEmpty && stored.dbName == null;
      if (askFirst) {
        await _checkSession(client);
        if (!identical(client, _client) || mfaEnrolmentRequired) return;
      }
      // Before the replica opens, so a write made at once is sealed.
      await _restoreEncryption();
      // The first pull waits for this one: pulling while this device still thinks
      // the account is unencrypted stores ciphertext in the replica.
      _encryptionReady = _checkEncryption();
      await _openReplica();
      if (!askFirst) unawaited(_checkSession(client));
      unawaited(loadInstanceTheme());
      // The picture is not needed to be online, but fetching it here means a
      // restart shows the account's face instead of initials.
      unawaited(_loadAvatar());
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  /// Asks the server who this session is, which version it runs and whether the
  /// account must still enrol a second factor. Offline keeps what is known.
  Future<void> _checkSession(ApiClient client) async {
    final session = _session;
    bool gone() => session != _session || !identical(client, _client);
    final secondFactor = refreshMfaStatus();
    try {
      final me = await _auth.me(client);
      if (gone()) return;
      final user = (me['user'] as Map?)?.cast<String, dynamic>() ?? const {};
      final account = _account!.copyWith(
        userId: user['id']?.toString(),
        userEmail: user['email']?.toString(),
        userName: user['name']?.toString(),
        userRole: user['role']?.toString(),
      );
      _account = account;
      await _store.write(account);
      final server = await _auth.health(client);
      if (gone()) return;
      _server = server;
      final db = _db;
      if (db != null) {
        await configureTaskCreator(
          db,
          serverUrl: account.serverUrl,
          userId: account.userId,
          version: server.version,
        );
      }
      notifyListeners();
    } on ApiException catch (e) {
      if (gone()) return;
      if (e.isUnauthenticated) {
        await _dropExpiredSession();
        return;
      }
      odotLog('auth: session check failed: $e');
    } on Object catch (e) {
      odotLog('auth: session check failed: $e');
    }
    await secondFactor;
    // A restricted session may only enrol and would just collect 403s. The shell
    // shows the enrolment screen; finishing it starts the sync again.
    if (!gone() && mfaEnrolmentRequired) {
      _syncController.stop();
    }
  }

  /// The stored session no longer works: back to the sign-in screen. The replica
  /// and the encryption key stay on the device for the next sign-in.
  Future<void> _dropExpiredSession() async {
    odotLog('auth: the stored session has expired');
    _session++;
    _account = null;
    _client = null;
    _server = null;
    _mfaStatus = null;
    notifyListeners();
    await _store.clear();
    await _closeReplica();
    notifyListeners();
  }

  ApiClient newClient(Uri server) =>
      ApiClient(baseUrl: server, jar: CookieJar());

  Future<ServerInfo> probe(ApiClient client) => _auth.health(client);

  Future<LoginOutcome> signInWithPassword(
    ApiClient client,
    String email,
    String password,
  ) async {
    final outcome = await _auth.login(client, email: email, password: password);
    if (outcome.signedIn != null)
      await _adopt(client, outcome.signedIn!, AuthMethod.session);
    return outcome;
  }

  Future<void> finishMfa(
    ApiClient client,
    String challenge, {
    String? code,
    String? recoveryCode,
    bool remember = false,
  }) async {
    final signed = await _auth.submitMfa(
      client,
      challenge: challenge,
      code: code,
      recoveryCode: recoveryCode,
      remember: remember,
    );
    await _adopt(client, signed, AuthMethod.session);
  }

  Future<void> signInWithToken(ApiClient client, String token) async {
    final signed = await _auth.withToken(client, token);
    await _adopt(client, signed, AuthMethod.token);
  }

  Future<void> _adopt(
    ApiClient client,
    SignedIn signed,
    AuthMethod method,
  ) async {
    if (isLocalOnly) {
      _pendingClient?.close();
      _pendingClient = client;
      _pendingSignedIn = signed;
      _pendingMethod = method;
      notifyListeners();
      return;
    }
    final account = StoredAccount(
      serverUrl: client.baseUrl.toString(),
      jar: client.jar,
      method: method,
      token: method == AuthMethod.token ? client.token : null,
      userId: signed.userId,
      userEmail: signed.email,
      userName: signed.name,
      userRole: signed.role,
    );
    odotLog('auth: signed in as ${signed.email} on ${client.baseUrl}');
    await _store.write(account);
    await _rememberServer(account.serverUrl);
    _client = client;
    _account = account;
    // After the account is set: _loadAvatar reads it for the user id, and firing it
    // one line early made it return on every launch, so no picture ever loaded.
    unawaited(_loadAvatar());
    odotLog('auth: account stored, reading the server');
    _server = await _auth.health(client);
    odotLog('auth: server ${_server?.version}, reading the second factor');
    await refreshMfaStatus();
    if (mfaEnrolmentRequired) {
      odotLog(
        'auth: the server requires two-factor enrolment before anything else',
      );
      notifyListeners();
      return;
    }
    odotLog('auth: reading the key record');
    // Before the replica opens and syncs: an account that is encrypted asks for the
    // passphrase now, and an ordinary account answers 404 and carries on unchanged.
    _encryptionReady = loadEncryption();
    await _encryptionReady;
    odotLog(
      'auth: encrypted=${E2eeSession.instance.enabled} unlocked=${E2eeSession.instance.unlocked}',
    );
    await _openReplica();
    // The instance theme is decoration: it never delays opening the app.
    unawaited(loadInstanceTheme());
    odotLog('auth: replica open, engine=${_engine != null}');
    notifyListeners();
  }

  /// Opens this account's replica and starts the sync loop.
  Future<void> _openReplica() async {
    final account = _account;
    if (account == null) return;
    final local = account.isLocal;
    final client = _client ?? (local ? NoServerClient() : null);
    if (client == null) return;
    final dbDir = await databaseFactory.getDatabasesPath();
    final name = _replicaName(account);
    odotLog('replica: opening $name');
    final db = await OdotDb.open(path: p.join(dbDir, name));
    await configureTaskCreator(
      db,
      serverUrl: local ? '' : account.serverUrl,
      userId: local ? '' : account.userId,
      version: _server?.version,
    );
    odotLog('replica: open');
    // Seal the outbox copy before the write commits; the local row stays
    // readable. Any local write (a task, a project, a setting) refreshes the
    // widget and the reminder plan, so nothing has to remember to call it.
    db.outboxSealer = (entity, entityId, fields) =>
        _sealOutbox(db, entity, entityId, fields);
    db.onWrite = _scheduleAfterChange;
    final clock = await HybridClock.load(db);
    final engine = SyncEngine(
      db: db,
      client: client,
      clock: clock,
      localOnly: local,
    );
    await engine.open();
    odotLog('replica: engine open');
    _db = db;
    _dbName = name;
    _engine = engine;
    _repo = Repo(db: db, clock: clock, engine: engine);
    engine.changes.listen((_) {
      _lastSync = engine.lastSync;
      // The background sync goes through here, not through syncNow, so it has to
      // follow the same wording rule or the raw socket text leaks through.
      final failure = engine.failure;
      if (failure == null) {
        _syncError = null;
        _failures.reset();
      } else if (!failure.isUnauthenticated) {
        _recordFailure(failure);
      }
      notifyListeners();
    });
    _beginSync(engine);
  }

  void _beginSync(SyncEngine engine) {
    // A replica that has never completed a first copy is not usable: the gate
    // walks the whole log before the shell opens. Otherwise this is a normal
    // launch and the sync loop starts immediately.
    if (engine.fullSyncDone) {
      _gate = SyncGate.ready;
      if (engine.localOnly) {
        unawaited(afterDataChanged());
      } else {
        unawaited(_startSyncLoop());
      }
      notifyListeners();
    } else {
      _gate = SyncGate.syncing;
      _gateStarted = DateTime.now();
      _gateError = null;
      _gateProgress = null;
      odotLog('replica: first copy (gated)');
      notifyListeners();
      unawaited(_runBootstrap());
    }
  }

  /// Starts the steady-state timer, the live channel and the first background
  /// exchange. Only called once the replica holds the whole account.
  Future<void> _startSyncLoop() async {
    final engine = _engine;
    if (engine == null) return;
    unawaited(afterDataChanged());
    await _encryptionReady;
    if (!identical(engine, _engine) || mfaEnrolmentRequired) return;
    _syncController.start();
    odotLog('replica: sync loop started');
  }

  /// Foreground polling and the live stream are owned by [SyncController].
  void setForeground(bool value) {
    _syncController.setForeground(value);
    if (value) {
      // Coming back from the server's web UI is exactly when an enable/disable
      // may have happened; do not wait for the poll.
      unawaited(refreshEncryption(force: true));
    }
  }

  /// The first copy: pull the whole log, with progress, before anything is shown.
  ///
  /// The cursor is stored page by page, so a kill, a lost connection or the
  /// phone sleeping resumes where it stopped instead of starting over. The gate
  /// only opens when the engine says the pull reached the head and the outbox is
  /// empty; a partial replica never reaches the task list.
  Future<void> _runBootstrap() async {
    final engine = _engine;
    if (engine == null || _bootstrapRunning) return;
    _bootstrapRunning = true;
    _gate = SyncGate.syncing;
    _gateError = null;
    _gateProgress = null;
    _gateStarted ??= DateTime.now();
    notifyListeners();
    try {
      await _encryptionReady;
      if (E2eeSession.instance.enabled && !E2eeSession.instance.unlocked) {
        e2eeLocked.value = true;
        _gate = SyncGate.locked;
        return;
      }
      odotLog('replica: first copy starting at cursor ${engine.cursorForTest}');
      final result = await engine.exchange(
        fullSync: true,
        onProgress: (progress) {
          _gateProgress = progress;
          notifyListeners();
        },
      );
      if (!engine.fullSyncDone) {
        throw const ApiException(
          0,
          'sync_incomplete',
          'the first sync did not reach the end',
        );
      }
      _gate = SyncGate.ready;
      _lastSync = DateTime.now();
      _syncError = null;
      _failures.reset();
      if (_db != null) {
        _rejectedCount = await _db!.rejectedCount();
        _quarantineCount = await _db!.quarantineCount();
        _rejectionReason = await _db!.latestRejectedReason() ?? '';
      }
      odotLog(
        'replica: first copy done: ${result.pulled} op(s) in ${result.pages} page(s), '
        '${DateTime.now().difference(_gateStarted ?? DateTime.now()).inMilliseconds} ms',
      );
      unawaited(_startSyncLoop());
    } on E2eeLockedException {
      _gate = SyncGate.locked;
      e2eeLocked.value = true;
    } on ApiException catch (e) {
      odotLog('replica: first copy failed: $e');
      if (e.isUnauthenticated) {
        await signOut();
        return;
      }
      if (e.code == 'mfa_enrolment_required') {
        // The policy turned on while this device was signed out, or the status
        // read was skipped offline. The shell routes to enrolment.
        _mfaStatus = const MfaStatus(
          enrolled: false,
          recoveryCodesRemaining: 0,
          policy: 'all',
          required: true,
          restricted: true,
        );
        notifyListeners();
        return;
      }
      _recordFailure(e);
      _gateError = _gateMessage(e);
      _gate = SyncGate.failed;
    } on Object catch (e) {
      odotLog('replica: first copy failed: $e');
      _gateError = 'The first sync stopped unexpectedly. Try again.';
      _gate = SyncGate.failed;
    } finally {
      _bootstrapRunning = false;
      notifyListeners();
    }
  }

  /// A failure sentence for the gate, where there is no status line to explain
  /// a raw socket error.
  String _gateMessage(ApiException e) => switch (e.code) {
    'network' || 'timeout' =>
      'Could not reach the server. Check your connection, then try again.',
    'mfa_enrolment_required' => 'This server requires two-factor authentication. Set it up in Settings first.',
    'reauth_required' => 'Confirm your password to continue.',
    'invalid_credentials' =>
      'The server did not accept this session. Sign in again.',
    _ =>
      e.message.isEmpty
          ? 'The server could not finish the first sync.'
          : e.message,
  };

  /// What a failed exchange is worth saying.
  ///
  /// "failed host lookup" is a developer's sentence, and a phone that has just
  /// woken up resolves nothing for a moment, so an unreachable server is only
  /// reported after it happens twice in a row and then in plain words. A server
  /// that answered and said no is reported at once, in its own words, because
  /// that one needs action.
  void _recordFailure(ApiException e) {
    _syncError = _failures.add(e);
  }

  bool _changeRunning = false;
  bool _changeAgain = false;

  /// Called after every field write. A task is several writes, so this coalesces
  /// them, but it does not wait for a timer: a push is already running or it starts
  /// now. Nothing about the widget depends on a sync.
  void _scheduleAfterChange() {
    _changeAgain = true;
    if (!_changeRunning) unawaited(_drainChanges());
  }

  Future<void> _drainChanges() async {
    _changeRunning = true;
    try {
      while (_changeAgain) {
        _changeAgain = false;
        // Let the write that triggered this finish before reading it back.
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await afterDataChanged();
      }
    } finally {
      _changeRunning = false;
    }
  }

  /// The one trigger the blueprint allows: every finished sync and every local
  /// change lands here, which re-arms reminders and refreshes the widget.
  Future<void> afterDataChanged() async {
    final repo = _repo;
    if (repo == null) return;
    // The widget goes first and on its own: it must never wait on the notification
    // permission dialog or fail because of it.
    try {
      await pushWidgetsFromRepo(repo);
      _widgetError = null;
    } on Object catch (e) {
      // The widget path is not allowed to break reminders, but it must not be
      // invisible either: Settings shows this line.
      _widgetError = '$e';
      notifyListeners();
    }
    try {
      await ReminderService.instance.rearmFrom(repo);
      if (ReminderService.instance.lastPlan.isNotEmpty) {
        await ReminderService.instance.requestPermissionOnce();
      }
    } on Object {
      // the Notifications card in Settings shows the reason
    }
  }

  /// Runs an exchange and folds the outcome into the UI state.
  Future<SyncResult?> syncNow() async {
    odotLog(
      'ODOT/sync: asked (engine=${_engine != null} client=${_client != null})',
    );
    final engine = _engine;
    if (engine == null || engine.localOnly) return null;
    // The first copy belongs to the gate; a timer or a wake-up must not race it.
    if (_gate != SyncGate.ready) return null;
    // Encryption does not gate syncing: if the account turns out to be encrypted,
    // the lock flag raises the passphrase sheet, and what was pulled as ciphertext
    // is decrypted in place once the device is unlocked.
    if (E2eeSession.instance.enabled && !E2eeSession.instance.unlocked) {
      e2eeLocked.value = true;
    }
    // The server is authoritative: a web-side disable must clear the local key
    // before this exchange seals anything with it. Throttled inside; awaiting an
    // in-flight resume check closes the race where sync starts first.
    await refreshEncryption();
    notifyListeners();
    try {
      odotLog('ODOT/sync: exchanging');
      final result = await engine.exchange();
      odotLog(
        'ODOT/sync: done applied=${result.applied} pulled=${result.pulled} pending=${result.pending} pages=${result.pages}',
      );
      _lastSync = DateTime.now();
      _syncError = null;
      _sessionExpired = false;
      _failures.reset();
      if (_db != null) {
        _rejectedCount = await _db!.rejectedCount();
        _quarantineCount = await _db!.quarantineCount();
        _rejectionReason = await _db!.latestRejectedReason() ?? '';
      }
      unawaited(afterDataChanged());
      return result;
    } on E2eeLockedException {
      e2eeLocked.value = true;
      return null;
    } on ApiException catch (e) {
      odotLog('ODOT/sync: API error $e');
      if (e.isUnauthenticated) {
        // A single 401 is not proof that the session is dead: step-up routes,
        // scope quirks and proxies can all produce one. Confirm against /auth/me;
        // keep the replica and explain a real expiry instead of ejecting.
        if (await _sessionIsActuallyExpired()) {
          _sessionExpired = true;
          _syncError = 'Session expired — sign in again to sync';
        } else {
          _recordFailure(e);
        }
        notifyListeners();
        return null;
      }
      _recordFailure(e);
      return null;
    } on Object catch (e) {
      // Anything else must surface: a silent failure looks like "never synced".
      odotLog('ODOT/sync: FAILED $e');
      _recordFailure(ApiException(0, 'sync_failed', '$e'));
      return null;
    } finally {
      notifyListeners();
    }
  }

  Future<bool> _sessionIsActuallyExpired() async {
    final client = _client;
    if (client == null) return true;
    try {
      await _auth.me(client);
      return false;
    } on ApiException catch (e) {
      return e.isUnauthenticated;
    } on Object {
      // A network blip is not an expiry; keep the session for the next retry.
      return false;
    }
  }

  Future<void> _syncQuietly() async {
    try {
      await syncNow();
    } on Object catch (_) {
      // the status line already carries the error
    }
  }

  Future<void> signOut() async {
    _session++;
    // Remember the address before the session that holds it goes away: losing it
    // here is what left the sign-in screen with nothing to offer.
    final server = _account?.serverUrl;
    if (server != null) await _rememberServer(server);
    _syncController.stop();
    _engine?.stopLive();
    final client = _client;
    if (client != null) await _auth.logout(client);
    final db = _db;
    if (db != null) {
      await configureTaskCreator(db, serverUrl: '', userId: '', version: null);
    }
    await _store.clear();
    await E2eeSession.instance.forget();
    await _db?.close();
    client?.close();
    _client = null;
    _account = null;
    _server = null;
    _db = null;
    _engine = null;
    _repo = null;
    _syncError = null;
    _sessionExpired = false;
    _mfaStatus = null;
    _instanceLightSeeds = null;
    _instanceDarkSeeds = null;
    await _setPref(_instanceSeedsPref, '');
    _gate = SyncGate.syncing;
    _gateProgress = null;
    _gateError = null;
    _gateStarted = null;
    _bootstrapRunning = false;
    if (_appLockEnabled) AppLock.instance.lockNow();
    notifyListeners();
  }

  bool _disposed = false;

  /// The launch checks can answer after this state is gone.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _syncController.stop();
    _engine?.stopLive();
    _db?.close();
    super.dispose();
  }
}
