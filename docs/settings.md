# Settings

Two kinds, shown in one screen:

- **Account preferences** (`week_start`, `date_format`, `time_format`,
  `row_layout`, …) live in the op log under `user_prefs/me` and **follow you to
  every device** on the next sync. `system` means "follow this phone".
- **This device** (theme mode, independent dark/AMOLED style, accent, density, row
  detail, font, notification options, widget look) is stored locally and never
  synced. An instance theme read after sign-in supplies the default palette until
  an accent is chosen.
- **Security** is account state, not a preference: Settings → Two-factor
  authentication enrols TOTP, shows recovery codes once, lists remembered browsers
  and turns the factor off (each change asks for a fresh password or code).

Admins and owners get a second **Server** tab (`admin_view.dart`) over the admin
API.

## Local data and backups

Odot's replica, key record, session and device preferences are **device-local**.
They must not come back through an operating-system backup after a reinstall:

- **Android:** `allowBackup="false"`, `fullBackupContent="false"`,
  `hasFragileUserData="false"` and `restoreAnyVersion="false"`. The Android 12+
  `data_extraction_rules.xml` excludes every store domain from both cloud backup
  and device-to-device transfer, including device-protected storage.
- **iOS:** the app excludes `Documents`, `Library` and Application Support from
  iCloud/Finder backups at launch with `NSURLIsExcludedFromBackupKey`.

This is unrelated to **server** backups: tasks already synced to OpenTodo remain
on the server and come back when you sign in again. **Export** and the explicit
local backup card are user-initiated files, not automatic OS backup.


