# Localization

**Status: proposal.** Nothing in this document is implemented beyond the
scaffolding described under "Where the app stands". Choose a route before the
first extraction commit.

Odot is an English app with a half-wired translation pipeline: the plumbing is
in place, the strings are not. This page records the measured state, the routes
out of it, and the plan for the route we recommend.

## Where the app stands

| Fact | Evidence |
| --- | --- |
| The pipeline exists and builds | `l10n.yaml`, `flutter_localizations`, `intl`, `flutter: generate: true`; `AppLocalizations` generated into `lib/l10n/` and checked in |
| Delegates are wired, with the `material_ui` caveat from #11 | `lib/src/localizations.dart` uses `material_ui`'s `GlobalMaterialLocalizations.delegates`; `odotResolveLocale` falls back to English for unsupported languages |
| 7 locales, 17 keys, **6 used** | `app_{en,de,es,fr,it,nl,pt}.arb`; `appTitle`, `navProjects`, `undo`, `scheduledTomorrow`, `syncOffline/Synced/Pending/Rejected`, `reminderBatteryWarning`, `backupNow`, `restoreBackup` are dead |
| The rest of the UI is English | 466 literal `Text('…')` calls in 33 files, plus 61 `tooltip:`, 46 `label:`, 27 `labelText:`, 12 `hintText:`, and ~49 `title:` literals. Estimate: **600–800 distinct messages** once a real census is run |
| Text is also produced outside a `BuildContext` | `lib/src/widget/snapshot.dart` section labels (`Pinned`, `Today`, `Overdue`, …) and `'Task'`; `lib/src/reminders/planner.dart` body and its hardcoded month table; `lib/src/reminders/service.dart` test/setup messages; Kotlin literals in `TasksWidget*` and `TasksWidgetConfigActivity` |
| Dates ignore the locale | No `Intl.defaultLocale` is ever set and `initializeDateFormatting` is never called, so the three `DateFormat` calls in `lib/src/ui/format.dart` all format `en_US`. `friendlyDate` hardcodes "Today", "Tomorrow", "Yesterday"; `longToday` hardcodes an English pattern |
| There is no language setting | The locale follows the system only; Settings has "Dates and times" and "Appearance" but no language row. `AppearanceController` is the pattern to copy |
| The multilingual parser is dormant in the app | 7 vocabularies are bundled and tested, but `parseLine` is called without `language:` (`lib/src/ui/new_task_sheet.dart:147`), so the parser always runs with `['en']`. `resolveLanguages`/`dayMonthOrder` (`lib/src/quickadd/settings.dart`) already accept an interface language that nothing passes |
| The font is Latin-only | `assets/fonts/Allo-*.otf`: 716 mapped codepoints, Latin-1 complete, 127/128 of Latin Extended-A, **no Cyrillic, Greek, CJK, Hangul, Hebrew, Arabic**. Flutter would silently fall back to a system font |
| Tests pin English | 57 `find.text('…')` assertions across 91 test files; the suite is 767 passed, 1 skipped |
| CI would not catch a missing translation | `.github/workflows/ci.yml` runs `dart format`, `flutter analyze`, `flutter test`; nothing checks ARB parity or literal strings |

## Constraints the plan must respect

- **The server already has a language.** `user_prefs.language` is a synced
  account field (default `system`) that OpenTodo reads for quick-add parsing,
  reminders, routines, CalDAV and the email digest. Odot writing the same key
  keeps the app and server-generated mail in one language; Odot keeping a
  private key lets them drift.
- **The `material_ui` type split is real.** Any new `Localizations` type must be
  added for both `material_ui` and Flutter; the #11 regression is exactly this.
- **`MaterialApp` is not one.** There are five entry points (`OdotApp`,
  `QuickAddApp`, `ReminderSheetApp`, `TaskSheetApp`, `HeadlessActionApp`); the
  four popup/headless ones build their own `MaterialApp`/`PopupShell` and need
  the same locale input, including when they start cold from a tap.
- **Reminder and widget text is built without a context,** sometimes in a
  background isolate started by an alarm. A locale must be readable there from
  `SharedPreferences`, and the text must be passed in, not looked up from a tree.
- **The widget is RemoteViews, not Flutter.** Section labels come from the Dart
  snapshot; the rest is Kotlin and Android resources, so a language change must
  rebuild the snapshot and refresh the widget.
- **Overflow is a real risk.** Rows are compact by default (density `compact`,
  text scale `0.9`); German and Polish run 20–35 % longer than English.
- **Allo cannot render non-Latin text.** Any language beyond Latin-1/Latin Ext-A
  needs a fallback decision before it is offered.

## Routes

### Route A — Grow the existing ARB pipeline (recommended)

Extract strings into `app_en.arb` with `@description` metadata and ICU
plurals/selects, keep the generated classes checked in, and add the language
preference and the context-free surfaces on top.

- **Good:** no new dependency; keys are compile-time checked; plurals and selects
  come from the generator; already wired; `flutter gen-l10n
  --untranslated-messages-file` gives a coverage lever for CI.
- **Bad:** ARB is a poor translator surface (needs a spreadsheet, a TMS or
  hand-editing); key names are invented, so identical text in two places can
  drift; every string change needs `flutter gen-l10n` before tests pass.

### Route B — Route A plus a hosted translation platform

Same code and files; translators work in Crowdin, Weblate or Lokalise, and CI
syncs ARB in and out.

- **Good:** the only workable way to accept outside translations at scale, with
  review state and coverage stats.
- **Bad:** setup and maintenance, an external account holding the product copy,
  and sync conflicts to police. Worth adding when translators exist, not before.

### Route C — Port OpenTodo's source-string catalogues

Keep the web app's model: the English source string *is* the message id, every
language is one JSON file, and a small runtime resolves placeholders, plurals and
selects. OpenTodo ships 11 languages this way, 7,786 messages, with extraction,
`i18n-check` and `ui-lint` tooling.

- **Good:** a large head start. 203 of Odot's literals (376 occurrences) already
  exist verbatim in those catalogues — `Cancel`, `Today`, `Tomorrow`, `Project`,
  `Pinned`, `Overdue`, `Repeat`, `Priority`, `Someday`, `Undo`, `Anytime`,
  `Inbox`, `Task`, `Note`, … — and the whole server error table does too. Shared
  wording with the web app, a translation process that already has contributors,
  and one glossary.
- **Bad:** a runtime message engine and an extraction tool of our own (Flutter's
  generator is replaced or wrapped); no compile-time key checking; every
  language still needs a reviewer; the format diverges from what most Flutter
  contributors expect.

### Route D — Fix formatting now, translate later

Set `Intl.defaultLocale` from the resolved locale, route dates through
locale-aware helpers, and either finish or withdraw the six translated nav
labels so nobody sees "Heute" inside an English screen.

- **Good:** two days, fixes a real defect (German phone, English dates), no
  string churn, ships in a patch.
- **Bad:** it is not localization; it only stops the app from lying.

## Recommendation

**Route D as Phase 0, Route A as the vehicle, and a one-time harvest from
Route C's catalogues.** In other words: fix the locale plumbing and the dates
first, then extract into ARB with the generator we already have, and seed the
first translations by matching our English strings against OpenTodo's catalogue
(and its error-code table) instead of starting from zero. Revisit Route B when a
non-maintainer wants to translate, and Route C only if the two apps should
converge on one message format.

The language list starts with the seven the parser already speaks —
`en, de, fr, es, it, pt, nl` — because they are Latin-script (Allo-safe) and
quick add works in them. `pl` and `tr` follow once their vocabularies are ported
from `_research/OpenTodo/web/src/lib/nlp/vocab`; `zh` and `ru` need a font
decision first (see Phase 4).

## Plan of action

### Phase 0 — Plumbing and formatting (1–2 days, shippable alone)

1. `lib/src/locale_controller.dart`, modelled on `lib/src/appearance_controller.dart`:
   - device key `ui.language` (default `system`), cached at startup;
   - synced `user_prefs.language` through the existing `_setPref` path
     (`lib/src/app_state.dart:572`) so app, server mail and the web app agree;
   - `resolveLanguage(pref, deviceLanguages)` mirroring
     `_research/OpenTodo/web/src/lib/i18n/locale.ts` (first shipped language,
     English otherwise; region kept where it matches).
2. `MaterialApp.locale` set only for a concrete choice, `supportedLocales` and
   `localeListResolutionCallback` unchanged for `system`; same input into
   `PopupShell` and the three popup/headless apps.
3. `Intl.defaultLocale` set from the resolved locale, `initializeDateFormatting`
   awaited before the first frame; `format.dart` helpers take a `locale`
   argument, `friendlyDate` moves its three words to ARB.
4. Settings → Appearance → **Language**: native names, `System (Deutsch)` naming
   what it resolves to, switch without restart.
5. Quick add starts using its languages: pass
   `resolveLanguages(..., interfaceLanguage)` into `parseLine`, and the
   `dayMonthOrder`/`weekStart` prefs into `parseQuickAdd` (already accepted,
   never supplied).
6. Tests: resolution table (system, unsupported, region, `de-CH`), date
   formatting per locale, language row, `quick add in German`.

**Exit:** switching the language changes dates and quick add immediately, and
Settings can be reached and reversed in any shipped language.

### Phase 1 — Extract by surface (6–10 days)

Order is by user contact, and each group lands as its own pull request:

1. `home_screen.dart`, nav labels, `sync_chip.dart`, `widgets.dart` shared text.
2. `task_sheet.dart`, `new_task_sheet.dart`, `composer_state.dart`,
   `repeat_sheet.dart`, `list_options_sheet.dart`, plus the chip labels in
   `quickadd/quickadd.dart` (whose comment already admits they are untranslated).
3. `settings_screen.dart` and `ui/settings/*`, including option labels.
4. `connect_screen.dart`, sign-in, `mfa_enrolment_screen.dart`,
   `app_lock_screen.dart`, `reauth.dart`, `e2ee_unlock_sheet.dart`,
   `encryption_settings.dart`.
5. Sharing, invitations, public links, workspaces, admin, trash, activity,
   stats, export.
6. `task_details.dart`, `task_page_screen.dart`, `notes_screen.dart`,
   `task_history_screen.dart`, `calendar_month.dart`.

Conventions: key = `surfaceElement` (`taskSheetDueDate`), every key carries an
`@description` for the translator, counts use ICU plurals, enumerations use
`select`, and no sentence is assembled from translated fragments.

**Exit:** a script finds no user-facing literal in `lib/src/ui` (allowlist for
proper nouns, format samples and regexes).

### Phase 2 — Text with no context (3–4 days)

- `widget/snapshot.dart`: section labels and the `'Task'` fallback come from a
  `WidgetText` object loaded from the same locale pref; the snapshot is rebuilt
  and the widget refreshed when the language changes.
- `reminders/planner.dart` and `service.dart`: a `Messages` interface injected
  into the pure planner (title fallback, `Today`/date body, `_shortDay` becomes
  `DateFormat.MMMd(locale)`), and the same object for the setup/test messages.
  The background isolate resolves the language from `SharedPreferences`, which
  works there; verify with a real alarm from the settings test button.
- Android: `values-<lang>/widget_strings.xml` and `strings.xml` for what the
  launcher, widget picker and config screen render (`All projects`,
  `Refreshing…`, preview rows, `Odot widget`, the lock labels), plus the Kotlin
  accessibility strings (`Complete X`, `Completed X, tap to undo`).
- `ApiException.code` → localized message, falling back to the server's English
  text for codes we do not know; seed the table from
  `_research/OpenTodo/web/src/lib/i18n/errors.ts`.

### Phase 3 — Translation and process (parallel, continuous)

- Harvest: match our ARB values against `web/src/locales/messages.json`
  (exact matches only; 203 literals today), import the matching entries from
  `de/fr/es/it/pt/nl.json`, then have a speaker review the imported ones.
- `docs/translating.md` (contributor workflow, glossary, checks) and a README
  language table; mark machine drafts as `community` the way OpenTodo does.
- CI: `flutter gen-l10n --untranslated-messages-file`, a key-parity script over
  the ARBs, and the literal-string lint from Phase 1.

### Phase 4 — Quality and the long tail (2–3 days)

- Pseudo-locale build (accented, 30 % longer text) to flush out hardcoded text
  and overflow; widget tests in `de` at compact density, 0.9 scale, and the
  250 dp narrow-widget threshold that already hides section headings.
- Font policy: for a non-Latin language, either restrict it, add a
  `fontFamilyFallback` (Noto) to the theme, or switch to the system font for
  that locale and say so in Settings. Decide before `zh`/`ru`.
- Right-to-left is out of scope until Arabic or Hebrew is offered; it needs a
  directionality pass over the custom row layouts.

### Effort

Phase 0 ≈ 2 days · Phase 1 ≈ 8 days · Phase 2 ≈ 4 days · Phase 4 ≈ 2 days,
so roughly **three weeks of focused work** for one maintainer to reach seven
complete languages with reviewed translations, plus ongoing translation review.
Phase 1 is the bulk and is parallelizable across files.

## Decisions needed

1. **Where the language lives:** the synced `user_prefs.language` (recommended —
   parity with the server, the web app and server-sent mail) or a device-only
   `ui.language`.
2. **Which languages:** the seven the parser speaks first (recommended), or the
   ten to eleven the web app ships, which pulls in `pl`/`tr` vocabularies and a
   font decision for `zh`/`ru`.
3. **Which route:** A with the harvest (recommended), or C for one message format
   across both apps.

## Reusable assets in `_research/OpenTodo`

| Asset | Use |
| --- | --- |
| `web/src/locales/messages.json` + `<code>.json` | 7,786 source messages and 11 translations; exact-match harvest and glossary |
| `web/src/lib/i18n/errors.ts`, `server-error-codes.json` | Per-code English messages; becomes our `ApiException` table |
| `web/src/lib/i18n/locale.ts` | The resolution rules to mirror (system, region, Simplified Chinese tags) |
| `web/src/lib/nlp/vocab/{pl,tr}.ts` | Vocabularies to port so the parser catches up with the language list |
| `mobile/android/app/src/main/res/values-*/strings.xml` | Reference translations for native widget and shell strings |
| `docs/translating.md`, `docs/language.md` | Process and product wording we can adapt |

## Risks

- **Half-translated UI.** Today a German phone shows German nav labels inside
  English screens. Phase 0 should either finish the nav for every shipped
  language or withdraw the translated labels until Phase 1 — do not ship a third
  state.
- **`material_ui` delegates.** Any new `Localizations` subclass must be provided
  for `material_ui`; a missing one is the #11 gray-card failure again, and only
  in non-English locales.
- **Silent English.** Missing ARB keys fall back to the template language, so a
  language can look "done" while entire screens are English. CI parity checks
  are the guard.
- **Wrong-language notifications and widget.** Those paths are the only ones
  that can outlive a language change; they need a rebuild trigger and a test.
- **Font surprise.** Allo cannot draw non-Latin text; without a decision the UI
  mixes two typefaces without telling anyone.
