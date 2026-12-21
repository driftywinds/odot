# Experimental interface translations

Choose **Settings → Appearance → Language**. **System** follows the first
supported device language, falling back to English. The language in parentheses
comes from Android's preferences, independently of the current app selection.
English is also an explicit choice. The selection stays on this device under
`ui.language`. Keep the Experimental badge until the owner approves removing it.

Odot supports English, German, French, Spanish, Italian, Portuguese, Simplified
Chinese, Dutch, Turkish, Polish and Russian. The app loads translations from bundled
assets without contacting a server. Existing [OpenTodo catalogs](../lib/src/i18n/locales)
provide the baseline. [Odot catalogs](../lib/src/i18n/odot) override matching
messages. Missing translations fall back to OpenTodo, then to the English
source. English is always available.

The initial Odot catalogs combine matching OpenTodo messages, custom translations
and offline machine drafts. They need native-speaker review. Some security
warnings, diagnostics, parser descriptions and native Android controls still
use English. The language choice does not translate task titles, notes, project
names, stored rules or server data. Widget section captions have separate display
text so the native widget can still group pending actions by stable keys.

Russian uses OpenTodo v1.25.1 community translations for the keys shared
with the bundled German baseline. Odot-specific Russian messages are in
[ru.json](../lib/src/i18n/odot/ru.json). Review them in context before approval.

## Translate a message

1. Find the English key in [en.json](../lib/src/i18n/odot/en.json).
2. Edit the corresponding value in the target file, such as
   [fr.json](../lib/src/i18n/odot/fr.json). Add the key if missing. Use flat UTF-8
   JSON. Never translate keys. Leave out a message if unsure.
3. Keep placeholders intact. For example, `Completed “{v0}”` can be translated
   as `« {v0} » terminée`. The task title replaces `{v0}` at runtime.
4. Run the catalog check and open a PR. CI also checks argument names, tags
   and plural arguments with Odot's actual message parser.

```sh
python tool/localize.py --missing fr
python tool/localize.py --check
```

The first command prints keys missing from the Odot file. Some already have an
upstream fallback. Neither command modifies translations.

## Add or change interface copy

Use a single quoted Dart literal as the English ID. Supply runtime values in
the second argument. Prefer descriptive placeholders in new messages.

```dart
import '../i18n/catalog.dart' as l10n;

Text(l10n.t('Settings'));
Text(l10n.t('Completed “{title}”', {'title': task.title}));
```

Use `l10n.msg('Pinned')` to mark a source string translated later with
`l10n.t(key)`. Translate display labels where the UI rebuilds. Keep persisted
IDs, dropdown values and comparisons independent of the displayed language.
The extractor recognizes literal first arguments to `t` and `msg`, optionally
prefixed by `i18n.` or `l10n.`. Computed IDs, concatenated strings and other
aliases require explicit markers. Do not interpolate user data into IDs.

Run `python tool/localize.py` with Python 3.10+ to regenerate only the English
file. It never rewrites contributor files. Review obsolete keys and move any
still-applicable translations to their new IDs before committing. CI rejects
stale source files, duplicate keys, blank values and obsolete translations.

## Optional Crowdin workflow

The [Crowdin file mapping](../crowdin.yml) points to the generated English JSON
and uses two-letter target filenames. A maintainer can connect a project later.
Choose the supported targets above, with one Simplified Chinese target mapped
to `zh.json`. Keep credentials outside the repository.

Upload the English source and import the existing target files as drafts
before the first export. Review suggestions in context, especially account,
backup and encryption messages. Export into a branch and review the diff for
unexpected removals. Run the same catalog checks and merge through a PR.
No upload, download or automatic publishing is configured in CI.

## Verification

The tests in [odot_translations_test.dart](../test/odot_translations_test.dart)
load the bundled catalogs, check placeholders and exercise the picker.
[Widget tests](../test/widget_snapshot_test.dart) check that translated headings
leave task data and section IDs intact. Test long translations on a narrow
screen, switch while Settings is open, then reopen Odot and check the widget.
