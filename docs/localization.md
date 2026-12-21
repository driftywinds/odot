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

## Crowdin translation PRs

Use Crowdin's [GitHub integration](https://support.crowdin.com/github-integration/)
with the repository's [crowdin.yml](../crowdin.yml). Crowdin handles sync
and opens PRs. GitHub Actions validates them. No Crowdin secret, second sync
workflow or connection from the Android app is needed.

### One-time setup

1. Create a **file-based** project with English as the source. Add German,
   Spanish, French, Italian, Dutch, Polish, Portuguese (Brazil), Russian,
   Turkish and Chinese Simplified. Pick only one variant per language.
   Odot uses the same two-letter file for all regions of a language.
2. In [Settings → Export](https://support.crowdin.com/project-settings/export/),
   enable **Skip untranslated strings**. Leave **Skip untranslated files**
   and **Export only approved translations** off. Otherwise incomplete
   catalogs can disappear or lose existing drafts. Review changes in PRs.
3. Open **Integrations → GitHub → Set Up Integration**. Choose **Source and
   translation files**. Authorize GitHub access for `driftywinds/odot` and
   select only `master`. Keep the default `l10n_` service branch prefix.
   Leave automatic selection of new branches off.
4. Use the existing root configuration. Verify the only source is
   `lib/src/i18n/odot/en.json` and exports are sibling JSON files named
   `de`, `es`, `fr`, `it`, `nl`, `pl`, `pt`, `ru`, `tr` and `zh` with the
   `.json` extension. Leave `lib/src/i18n/locales/` to OpenTodo imports.
5. Choose **One-time translation import after the branch is connected**.
   Under **Upload translations options**, allow translations matching the
   source (such as OK). Leave **Approve added translations**, **Always import
   new translations** and **Push Sources** off. Clear **Sync Schedule**
   during setup so you can inspect the import before exporting.

### Verify the first PR

1. Compare imported strings with the repo. Run `python tool/localize.py --check`
   for current per-language counts. Inspect a few Russian and German messages
   including `Your data` and a message with a placeholder. Check that
   incomplete translations are still missing rather than copied from English.
2. Have a translator improve one actual message in Crowdin. For example,
   review the German translation of `Run a backup now`. Preserve placeholders.
   Trigger a sync **to GitHub** or enable the hourly schedule. Importing
   unchanged files alone may produce no PR.
3. Expect a PR from `l10n_master` into `master`. Review the JSON diff and CI.
   If existing translations disappear, pause exports and check the import
   and export settings before merging. Avoid reimporting over contributors'
   work. Correct the translation in Crowdin and sync again.
4. Squash-merge after review and green checks. Delete the service branch
   after merging. Crowdin recreates it for the next export. Keep the sync
   schedule enabled for future changes. Users receive updates in app builds.

### Ongoing checks

PRs from branches beginning with `l10n_` run an additional
[export check](../tool/check_crowdin.py) against the PR base. They can only
update existing target files and must preserve existing keys. New exact
copies of English are flagged to catch accidental fallback text. For a
deliberate source match, review and land that entry in a separate maintainer
PR before syncing again. Add new languages or change English keys in regular
development PRs. Keep translation edits in Crowdin once connected.

The ordinary catalog checks and Flutter tests run on every PR. Review
account, backup and encryption messages in context before merging.

## Verification

The tests in [odot_translations_test.dart](../test/odot_translations_test.dart)
load the bundled catalogs, check placeholders and exercise the picker.
[Widget tests](../test/widget_snapshot_test.dart) check that translated headings
leave task data and section IDs intact. Test long translations on a narrow
screen, switch while Settings is open, then reopen Odot and check the widget.
