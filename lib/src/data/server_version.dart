import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'db.dart';

/// Optional sync fields must not be sent to a server that predates them.
/// A hidden version, development build or unknown format gives no assurance.
bool supportsServerVersion(String? version, int major, int minor, int patch) {
  final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:\+[a-zA-Z0-9.-]+)?$')
      .firstMatch(version?.trim() ?? '');
  if (match == null) return false;
  final required = [major, minor, patch];
  for (var i = 0; i < required.length; i++) {
    final part = int.tryParse(match[i + 1]!);
    if (part == null) return false;
    if (part != required[i]) return part > required[i];
  }
  return true;
}

const _creatorKey = 'sync.taskCreator';

/// The widget opens the same replica without an authenticated HTTP client.
/// Cache eligibility only for this exact account and server. A null version
/// means offline restore, whereas an explicit empty version revokes support.
Future<void> configureTaskCreator(
  OdotDb db, {
  required String serverUrl,
  required String userId,
  required String? version,
}) async {
  final previous = await db.meta(_creatorKey) ?? '';
  // Match the server without keeping a second copy of the supplied URL.
  final scope = jsonEncode([
    sha256.convert(utf8.encode(serverUrl)).toString(),
    userId,
  ]);
  final enabled =
      serverUrl.isNotEmpty &&
      userId.isNotEmpty &&
      (version == null
          ? previous == scope
          : supportsServerVersion(version, 1, 25, 0));
  final next = enabled ? scope : '';
  if (previous != next) await db.setMeta(_creatorKey, next);
}

Future<String?> taskCreator(OdotDb db) async {
  final raw = await db.meta(_creatorKey);
  if (raw == null || raw.isEmpty) return null;
  try {
    final scope = jsonDecode(raw);
    if (scope case [String server, String id]
        when server.isNotEmpty && id.isNotEmpty)
      return id;
  } on FormatException {
    // An unreadable cache must not prevent creating a task.
  }
  return null;
}
