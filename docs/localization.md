# Localization

**Status: shipped in the app, incomplete in coverage.** The interface language
now works end to end — a person picks a language in Settings and the app, its
popups, its dates and its Material labels switch to it. What is not done is
translation *coverage*: most screens are still written in English literals that
`t()` never sees, so a German user sees German navigation and English screens.

Odot carries **no localization suite of its own**. The runtime, the message
format and the translated text are OpenTodo's, ported from the web app:

| Odot | OpenTodo v1.17.2 |
| --- | --- |
| `lib/src/i18n/catalog.dart` | `web/src/lib/i18n/catalog.ts` |
| `lib/src/i18n/format.dart` | `web/src/lib/i18n/format.ts` |
| `lib/src/i18n/locale.dart` | `web/src/lib/i18n/locale.ts` |
| `lib/src/i18n/locales.dart` | `web/src/locales/index.ts` |
| `lib/src/i18n/errors.dart` | `web/src/lib/i18n/errors.ts` |
| `lib/src/i18n/react.dart` | `web/src/lib/i18n/react.ts` |
| `lib/src/i18n/locales/<code>.json` | `web/src/locales/<code>.json`, copied |

The English source text **is** the message id, exactly as upstream:
`t('Your tasks, your server.')`. A message has to exist in the catalogues to be
translated; anything else renders as written.

## What ships

- **Ten languages.** English plus the nine catalogues copied from upstream:
  Deutsch, Français, Español, Italiano, Português, 简体中文, Nederlands, Türkçe,
  Polski — 7,786 messages each. `ru` is left out for one reason only: upstream
  marks it a machine draft no native speaker has reviewed. Allo 1.2.4 supplies
  the whole basic Cyrillic block (U+0410–U+044F plus Ё/ё), so the typeface no
  longer blocks it — a reviewer does.
- **Settings → Appearance → Language**, marked **Experimental** in the row: the
  runtime and the translations are complete, but most screens are still English
  strings that never reach `t()`, so a translated language shows a mix. The
  marker comes off when the screens are extracted. `System (…)` names the
  language it resolved to; every other entry is listed in its own language, so
  the list can be read whatever the app currently says. The choice switches the
  app immediately, without a restart.
- **The choice is a device preference** (`ui.language`), not an account one. It
  is read before the first frame (`lib/src/i18n/boot.dart`), for the app and for
  every Android activity that starts its own engine: quick add, the reminder
  sheet, the task sheet and the widget's check mark.
- **Dates and numbers follow the language.** `Intl.defaultLocale` is set from the
  resolved locale, `friendlyDate` and `longToday` format in it, and a translated
  message's `{n, number}` groups digits the local way.
- **Material's own labels follow it too.** `lib/src/localizations.dart` gives
  `material_ui` the same locale, so the date picker, the selection toolbar and
  the back-button tooltip are not English inside a German screen. This is the
  file behind the #11 crash: `material_ui` has its own `MaterialLocalizations`
  type, so Flutter's delegate is not enough.
- **Quick add parses in the interface language first,** then the device's
  (`preferredLanguages` → `quickadd/settings.dart`), so a German app understands
  `morgen 15 Uhr` even on an English phone.
- **Server errors** go through `errorMessage(code, detail)`: the translated
  message for a code upstream knows (164 codes), the server's own English text
  otherwise. The envelope stays English, as upstream intends.

## What is left

Everything below is a coverage gap, not a mechanism gap: the machinery already
translates any source string that exists in the catalogues.

1. **Extract the screens.** 466 literal `Text('…')` calls in 33 files, plus
   tooltips, labels and hint texts, never reach `t()`. Until they do, those
   screens are English. Upstream only has 203 of our literals verbatim, so most
   of them need a real source string and, in the catalogues, a translation —
   which means upstream has to learn the words.
2. **Text built without a `BuildContext`.** `widget/snapshot.dart` section
   labels (`Pinned`, `Today`, `Overdue`, …) and `reminders/planner.dart` bodies
   are built in a background isolate; they can call `t()` (the catalog is a
   plain library, not an inherited widget) but the widget snapshot must be
   rebuilt and the Android widget refreshed when the language changes.
   Kotlin literals (`All projects`, `Refreshing…`, `Odot widget`) need
   `values-<code>/` resources.
3. **The non-Latin font decision.** `Allo` 1.2.4 maps 831 codepoints: Latin-1
   complete, 127 of 128 in Latin Extended-A, the basic Cyrillic block, arrows,
   currency and shapes. It still has no CJK, Hangul, Hebrew, Arabic, Devanagari
   or Thai. 简体中文 therefore renders in the system font. Decide before offering
   a language that Allo cannot draw: fall back per language, or restrict the
   font.
4. **A CI check for untranslated literals**, so the English creep stops going
   unnoticed.

## Adding a language

Upstream owns the catalogue, so the order matters:

1. Upstream lists the language in `web/src/locales/index.ts` (`SHIPPED`) and has
   a reviewed `<code>.json`.
2. Copy that file to `lib/src/i18n/locales/<code>.json`.
3. Add a `ShippedLanguage('xx', 'Native name')` line to `lib/src/i18n/locales.dart`.
4. If the language uses a different script, settle the font question first.

Nothing else changes: the language row, the resolution and the catalogue loader
all read that list.

## Reusing upstream text

Adding a `t()` call only has an effect when the English source string already
exists in the catalogues, and it does for 203 of our literals today (`Cancel`,
`Today`, `Tomorrow`, `Project`, `Pinned`, `Overdue`, `Repeat`, `Priority`,
`Someday`, `Undo`, `Anytime`, `Inbox`, `Task`, `Note`, …). When a screen needs a
sentence upstream does not have, prefer upstream's wording for the same concept
over inventing one — `_research/OpenTodo/web/src/locales/messages.json` lists
every source message and the file that uses it.

## Tests

- `test/i18n_test.dart` — resolution (chosen language, system, unsupported,
  region, Chinese by script), catalogue shape across all nine files, and the
  formatter (placeholders, `{n, number}`, plurals, selects, apostrophes, tags,
  malformed messages).
- `test/i18n_catalog_check_test.dart` — upstream's i18n-check against the copies:
  every message parses, keeps its placeholders, tags and plural branches, and
  the messages the app already calls `t()` with exist in all nine catalogues.
- `test/i18n_widget_test.dart` — the bundled catalogues through the real asset
  bundle: German and French translate, a missing entry falls back to the source,
  English comes back, `material_ui` resolves the same locale, a `TextField` in a
  German app finds its `MaterialLocalizations` (the #11 failure), and a language
  change repaints what reads `t()`.
