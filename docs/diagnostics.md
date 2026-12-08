# Diagnostics and the welcome-screen log report

Odot has a **compile-time diagnostics mode** for failures that happen before the
app is usable. It exists because Flutter release builds replace a failed widget
subtree with a plain gray `ErrorWidget`; the welcome screen is the one place
where that leaves no reachable error text. This is the tool for issue #11 and
for any future “welcome screen is just gray” report.

## The flag

| Build | `ODOT_DIAGNOSTICS` | Result |
| --- | --- | --- |
| Ordinary release | `false` (default) | No diagnostics handlers, no log report button |
| Dev tag `vX.Y.Z-dev.N` | `true` automatically | Diagnostics on |
| Manual Release workflow, `diagnostics: true` | `true` | Diagnostics on |
| Local debug build | `true` via `--dart-define` | Diagnostics on |

The workflow resolves this without a second tag style:

```yaml
--dart-define=ODOT_DIAGNOSTICS=${{ steps.version.outputs.diagnostics }}
```

`v1.8.16-dev.1` is diagnostics on. A normal `v1.8.16` is diagnostics off. The
manual Release workflow also has a **diagnostics** checkbox; do not enable it
for a normal release.

## What the user gets

When enabled, the welcome screen shows **Copy debug logs** immediately below
“Your tasks, your server.” and above the form card, so it remains tappable even
when the card itself is replaced by Flutter’s gray error box.

Tapping it:

1. builds a self-contained text report;
2. copies it to the clipboard;
3. confirms with `Debug logs copied (N characters)…`;
4. if the clipboard is unavailable, opens a selectable-text dialog instead.

Ask the reporter to paste the clipboard contents into the issue. The report is
long, so a comment/attachment is fine.

## What is captured

`lib/src/diagnostics.dart` installs, before `runApp`:

- `FlutterError.onError` — build/layout/paint exceptions with `FlutterErrorDetails`;
- `ErrorWidget.builder` — the exact error that becomes the gray box, with its
  library, context and information collector;
- `PlatformDispatcher.instance.onError` — uncaught engine/async errors;
- `runZonedGuarded` — uncaught asynchronous errors in every entry point;
- `debugPrint` — app and framework prints.

The report also records:

- app build (`ODOT_BUILD` from the release workflow), package, release/profile/debug mode;
- OS, OS version, Dart version, view size/DPR, locale;
- server-history **hosts only**, whether each parses, and preference **keys**
  (no values, no passwords, no tokens);
- the live diagnostic buffer and the persisted `debug.log` (up to 2000 lines).

The connect screen itself logs:

- `connect.init`;
- `connect.recent` — count and host/validity of each stored server;
- `connect.build` — connected/local-only/recent count/busy/error flag, origin host,
  card/page colours, brightness, text scaler and screen size, only when the
  state signature changes;
- `connect.layout` — whether the form card has a render box and its size after
  the first frame;
- `connect.copy` — button press and clipboard failures.

That sequence distinguishes a **build exception** (error details) from a card
that exists but is painted wrong (layout/build lines, no exception).

## What it does not capture

- Android `logcat`, native crashes or a dead renderer;
- secrets, passwords, tokens or full server URLs with paths;
- data from before this build was installed unless it is in `debug.log`.

For native-level failures, fall back to `adb logcat` while the user reproduces
the issue.

## Files

| File | Role |
| --- | --- |
| `lib/src/diagnostics.dart` | Flag, handlers, redacted report |
| `lib/src/reminders/debug_log.dart` | Persistent `debug.log` store (2000 lines) |
| `lib/src/ui/connect_screen.dart` | Welcome-state logs and Copy button |
| `test/diagnostics_test.dart` | Report contains recorded failure |
| `test/connect_screen_test.dart` | Button, layout, malformed-history cases |
| `.github/workflows/release.yml` | `-dev` auto-enable and manual input |

## Adding a new entry point

Call, in this order:

```dart
WidgetsFlutterBinding.ensureInitialized();
Diagnostics.install();
Diagnostics.record('startup', 'entryPointName');
Diagnostics.runGuarded(() => runApp(const MyApp()));
```

`record` is a no-op when the flag is off; `runGuarded` runs the body directly.
