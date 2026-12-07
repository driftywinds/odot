import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The replica and key record are device-local. A reinstall must start empty,
/// not inherit a stale server list or theme from an OS backup.
void main() {
  test('Android has every backup path disabled', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="false"'));
    expect(manifest, contains('android:hasFragileUserData="false"'));
    expect(manifest, contains('android:restoreAnyVersion="false"'));

    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    for (final domain in const [
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    ]) {
      expect(
        rules,
        contains('<exclude domain="$domain" path="." />'),
        reason: '$domain must be excluded',
      );
    }
  });

  test('iOS excludes its app container from device backups', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('isExcludedFromBackup = true'));
    expect(delegate, contains('.documentDirectory'));
    expect(delegate, contains('.libraryDirectory'));
    expect(delegate, contains('.applicationSupportDirectory'));
  });
}
