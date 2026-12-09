# Settings

Two kinds, shown in one screen:

- **Account preferences** (`week_start`, `date_format`, `time_format`,
  `row_layout`, …) live in the op log under `user_prefs/me` and **follow you to
  every device** on the next sync. `system` means "follow this phone".
- **This device** (theme mode, independent dark/AMOLED style, accent, density, row
  detail, font, notification options, widget look) is stored locally and never
  synced.

### Font settings

Appearance → **Font settings** chooses the face — **System** or **Allo** — and,
while Allo is chosen, three sliders over its variable font, with a live preview
above them:

| Slider | Axis | Range | Default |
| --- | --- | --- | --- |
| Weight | `wght` | 100–900 | 400 |
| Roundness | `ROND` | 0 sharp – 100 round | 50 (Allo's "friendly" drawing) |
| Optical size | `opsz` | 9 small – 32 display | 14 |

Weight is a *base*, not an override: a style that asks for `w700` renders at the
base plus 300, so the hierarchy survives any setting. The defaults are the
values the static fonts used, so an untouched install looks exactly as before.

**What roundness changes.** `ROND` moves outline points by at most 0.08 em across
its whole range — about 1 px at 14 px and 2.3 px at 30 px — and it is spent on
sharp corners: capitals (`A`, `S`, `T`, `E`, `1`, `4`, `7`), `a`-shaped bowls and
the terminals of most letters. Measured on Allo 1.2.4 at weight 400: at 14 px the
`A` changes in 57 % of its pixels, `1` in 18 %, `S` in 9 %, `a` in 6 %, and
`e`/`0`/`O`/`o` do not change at all (those three have no `ROND` deltas). That is
why a sample headline moves visibly while a row of lowercase body text looks
untouched — the axis is a detail of how the typeface draws corners, not a
whole-app restyle.

Two consequences worth knowing:

- The variable font is one face for every weight, so `fontWeight` alone no longer
  picks a drawn instance; styles also carry `fontVariations`
  (`lib/src/ui/font_variations.dart`). A new style that sets a weight without
  them renders at the base weight instead of its own.
- The Oblique is still a static file: the variable font has no italic axis, so
  italic text keeps the 1.2.4 oblique and ignores the sliders. An instance theme read after sign-in supplies the default palette until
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


