# OpenTodo impact on Odot

One running compatibility record, kept up to date after each OpenTodo release.
**Do not create a new `opentodo-x.y-impact.md`; add a new entry here.**

Last checked: **28 December 2026** against OpenTodo **v1.31.0**.

## Current status

- **Target and support.** OpenTodo **v1.31.0**, with core task sync supported
  from **v1.5.0 through v1.31.0**. Source review of Odot **v1.9.16** found
  no required protocol or local database change for existing task operations.
  This check did not run a live server or exercise an upgrade.
- **Upgrade order.** Odot v1.9.16 writes none of the fields added since 1.25.1,
  so moving a server from 1.25.1 to 1.31.0 does not depend on an Odot update.
  Server migrations now run to `0088` and `MinClientVersion` stays at 1.
- **1.31.0 follow-ups.** Fixed after 1.9.16: stuck repeats, one encryption field
  and co-assignee visibility. See
  [the 1.31.0 entry](#1252-to-1310--21-to-27-december-2026).
- **Credentials.** Use a session or a token permitted to sync the account.
  A [workspace-limited token](sign-in.md#workspace-limited-tokens) can pass
  identity verification but cannot sync.
- **Encryption follow-up.** Read the
  [field coverage caveat](#encryption-field-coverage-since-1240) before turning
  encryption on or off in Odot. It affects 1.9.13 with saved queries or custom
  forms, and versions through 1.9.16 with per-workspace priority names.

### Odot after 1.9.13 — 21 December 2026, shipped in 1.9.14

The server release entries below describe the original 1.9.13 review.
The following client changes supersede those findings.

- **Accounts.** New sign-ins reject workspace tokens before account adoption.
  A restricted sync error on an existing account points to the credential.
  Personal encryption now covers saved queries, form brand and introduction.
  Shared scopes keep their existing rules. No automatic historical rewrite.
- **Projects.** Open tasks in archived sections move to a collapsed group in
  project lists. Synced `sub_projects` includes live descendants in the same
  workspace. Inbox and project lists respect undated-first in supported date
  layouts. Label and saved-view layouts remain outside this change.
- **Filters.** View options can apply named queries within the current list.
  Try `p1 & today` or `@work | tomorrow`. A query with an unsupported term
  stays unavailable. Creating, changing or removing a definition requires
  a recognized server version from 1.24.0 and well-formed settings. Changes
  preserve other entries and unknown keys. As with other synced preferences,
  concurrent edits on separate devices can overwrite one another.
- **Reminders.** An explicit `reminder_sound` of `off` reschedules reminders
  on a separate quiet Android channel. The existing channel remains the
  default. Android channel overrides still apply.
- **Attribution.** On a recognized 1.25.0+ server, new tasks including widget
  tasks carry the account ID. Recurring copies preserve a known creator.
  Offline creation can reuse verified support for the same account and server.
  No existing task is backfilled.
- **Editing.** [Quick entry](../PARSER_USE.md#times-and-estimates-are-different)
  handles clock ranges and Simplified Chinese phrases. Editing surrounding
  Markdown preserves embedded note links and their section targets. Odot
  still lacks a full upstream block editor.

## Official client-guide check — 5 December 2026

Reviewed against OpenTodo's [Build your own client](https://open-todo.app/docs/build-a-client/)
guide. Odot is a **Path 3 (full offline)** client.

**Followed already:**
- Per-field clock, hybrid logical clock persisted before use, winner rule, tombstones.
- Durable outbox, cursor and generation; a generation change reseeds stored clocks and rereads from zero.
- `latest_docs` on first copy; `backfill_ack`; `clock_skew`.
- Personal/project scopes; shared projects stay plaintext.
- E2EE v1 envelope with `enc:v1:` and reads of `enc:v2:`; the server never decrypts.
- Unknown fields/entities are tolerated, and refused ops are recorded with their reason.
- Rich notes are real Yjs documents: Odot folds its Markdown into `notes_doc`
  under the write clock, projects the document back to `description`, merges
  concurrent documents before applying them, and queues the merged document. A
  bundled Yjs build runs in QuickJS on Android/desktop and JavaScriptCore on
  Apple platforms; tables and images remain plain Markdown text in the Odot
  editor.

**Deliberate gaps / optional work:**
- New 1.16 billing fields are stored but not shown; no Billing UI.
- Odot now seals content **before the outbox write**, so queued ops are
  ciphertext while `fields` stays plaintext. The local SQLite threat-model note
  still applies to the replica.
- Odot bundles its own quick-add parser instead of calling
  `POST /api/v1/quick-add/parse`; the guide allows either approach.

No guide change is required for OpenTodo 1.20 compatibility.

## Version history

### 1.25.2 to 1.31.0 — 21 to 27 December 2026

Six published releases: [1.25.2](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.25.2),
[1.26.0](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.26.0),
[1.27.0](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.27.0),
[1.28.0](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.28.0),
[1.29.0](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.29.0) and
[1.31.0](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.31.0).
1.30.0 and 1.30.1 were tagged but never published. Their changes are in 1.31.0.
See the [source comparison](https://github.com/OpenTodoApp/OpenTodo/compare/v1.25.1...v1.31.0).

**Verdict:** existing task sync needs no change. Three Odot follow-ups, listed
first below, are fixed after 1.9.16.

| Release | API paths / operations | Migrations | Effect on Odot |
| --- | --- | --- | --- |
| 1.25.2 | 338 / 487 | none | None. Fixes to upstream's own native lists. |
| 1.26.0 | 338 / 487 | none | New display preferences are ignored. |
| 1.27.0 | 338 / 487 | none | Label icons sync but are not drawn. |
| 1.28.0 | 338 / 487 | none | None for servers that have an owner. |
| 1.29.0 | 339 / 488 | none | None. Adds `POST /api/v1/tasks/query`. |
| 1.31.0 | 347 / 498 | `0086` to `0088` | The follow-ups below. |

No path or operation was removed. The new ones cover task queries, habit
partners and routine hooks, none of which Odot calls.

**Fixed in Odot after 1.9.16**

These describe 1.9.16 and earlier.

- **"After completion" repeats can get stuck.** Complete an `every 3 days after
  completion` task twice on one day and its due date rests on a day that already
  has a record. Upstream 1.31.0 now keeps that date on purpose. Odot steps past
  it in `currentOccurrence` ([series.dart](../lib/src/data/series.dart)), then
  `setCompleted` ([repo.dart](../lib/src/data/repo.dart)) treats every later
  tick as stale and ignores it. A run of the series functions reproduced this
  with completions in Odot alone. Odot now follows upstream: such a series
  always stands on its own due date, and its reminder there is armed too.
- **Encryption coverage.** 1.31.0 adds `user_prefs.workspace_priority_names`
  to the content table and Odot's [field list](../lib/src/e2ee/fields.dart)
  lacks it. Turning encryption on in Odot leaves those names in plaintext.
  Turning it off leaves them as ciphertext after the key record is gone. Only
  accounts that set priority names per workspace are affected. The field is now
  covered, and turning encryption off also opens ciphertext that an older build
  left in the replica.
- **Several assignees.** `task.co_assignees` holds everyone after the first
  person. Odot reads only `assignee_id`, so personal views hide the task from
  a co-assignee by default, and the `assigned:me` filter misses it. Both now
  test the union. There is still no assignee picker.

**Fixed in Odot after 1.9.17**

These describe 1.9.17 and earlier.

- **Rescheduling a late repeat** moved the whole series, so moving an overdue
  yearly task also moved next year's date. Now only the late occurrence moves,
  as in upstream's Schedule sheet: it becomes an open record with the new date
  and a copy of the relative reminder.
- **Occurrences moved in another client** were treated as finished history. They
  had no reminder and no widget row, the calendar also showed them on the old
  day, and ticking one completed the series' next date instead. Deleting one
  marked it done or left the series alone.
- **Occurrence records** now keep the assignees, day part, span, location and
  custom fields of their series.
- **Anytime** listed subtasks whose parent is in Someday, starts later or is
  blocked. They now wait with their parent.
- **Wait for start times** (`start_time_hold`) was ignored in Today.
- **Time blocks** that had not started stayed on a completed task.
- **Quick entry** did not read a trailing `now` or counts in words ("in two
  weeks").

**Behaves differently**

- **Today.** Odot ignores `today_view`, the saved view an account can add to
  Today, because it has no saved views. The home-screen widget lists a task due
  today before its start time even when `start_time_hold` is on.
- **Time blocks.** Upstream keeps the last block in `due`, which Odot shows.
  `time_blocks` is preserved and has no screen.
- **Take-turns tasks.** Completing one in Odot does not pass it to the next
  person. `rotation` is preserved.
- **Tasks linked to events.** The server moves `due` and Odot receives it as an
  ordinary change.
- **Habits.** Odot has no habit surface and lists habits as repeating tasks. An
  **Avoid** habit can therefore look overdue. Ticking it records a clean day.
  A slip can only be logged in OpenTodo.
- **Quick entry.** Odot's parser does not read Ukrainian, Catalan or Swedish.
- **Completed groups, card covers, tab bar and workspace looks.** The new
  preferences sync and are ignored.

**Server owners.** Since 1.28.0 a server with no owner asks for the setup code
from its log by default. Create the owner in the web app first. Servers that
already have an owner are unaffected.

### 1.25.1 — 20 December 2026

[Release notes](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.25.1)
and [source comparison](https://github.com/OpenTodoApp/OpenTodo/compare/v1.24.0...v1.25.1).
The v1.25.0 tag did not produce a public release. Its server changes shipped
in v1.25.1. Both tags have the same server code under `internal/`.

- **API.** Still 338 paths and 487 operations. The existing Task, Label and
  View schemas gain fields. Away can select workspaces and map lookup gains
  provider options. The OpenAPI diff for `POST /api/v1/sync` changes only
  example cursors. The [operation schema](https://github.com/OpenTodoApp/OpenTodo/blob/v1.25.1/internal/sync/ops.go)
  does change. No migration or new E2EE content field since 1.24.0.
- **Creator attribution.** [Sync rules](https://github.com/OpenTodoApp/OpenTodo/blob/v1.25.1/docs/sync.md)
  allow nullable `task.created_by`. Server-side creation can supply it, but
  sync does not fill it in. Odot creates tasks via sync without that field,
  so upstream can show an unknown creator. Existing tasks still sync. Any
  future implementation should set it only at creation, carry it into series
  records and avoid backfills that can trigger `created_by_set`.
- **Ordering.** Odot does not apply `undated` on labels, saved views or
  project preferences, or `user_prefs.inbox_undated`. A list set to show
  undated tasks first upstream can appear in a different order here.
- **Client differences.** Upstream adds Simplified Chinese quick entry and
  richer notes, including callouts and embedded notes. Odot uses its own
  parser and Markdown editor. Do not assume rich blocks round-trip through
  an Odot edit without a mixed-client test. Upstream Android keyboard and
  widget fixes do not modify Odot's separate Flutter and Android code.

### 1.24.0 — 18 December 2026

[Release notes](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.24.0)
and [source comparison](https://github.com/OpenTodoApp/OpenTodo/compare/v1.23.1...v1.24.0).

- **API.** 336 → 338 paths and 483 → 487 operations. Four form-logo
  operations account for the increase. No removals. Existing backup
  settings, public form responses and section writes expand. No migration.
  Setup token files and additional backup retention options are optional.
- **Identity and sync.** The [API guide](https://github.com/OpenTodoApp/OpenTodo/blob/v1.24.0/docs/api.md)
  now permits a limited `GET /api/v1/me` response for workspace-scoped
  tokens. Odot's `AuthService.withToken` checks that endpoint. A subsequent
  `POST /api/v1/sync` still fails with HTTP 403 `token_restricted`.
- **Lists and reminders.** Odot can still show tasks from archived sections
  in the ordinary project list. It ignores `section.archived_at` and
  `project_prefs.sub_projects`. An upstream project may therefore show
  fewer archived tasks or more descendant tasks. Muting reminders upstream
  with `user_prefs.reminder_sound` does not silence Odot's Android channels.
- **Quick entry.** OpenTodo can derive the due time and estimate from a range
  such as `15:00-16:30`. In Odot, [enter the time and estimate separately](../PARSER_USE.md#times-and-estimates-are-different).
  Saved queries use a different field from the filter order.
- **Forms.** The synced logo version, accent, brand and introduction are
  additive. Odot has no service desk editor. Two form fields still matter
  to the account-wide encryption process described below.

### 1.23.1 — 17 December 2026

[Release notes](https://github.com/OpenTodoApp/OpenTodo/releases/tag/v1.23.1)
and [source comparison](https://github.com/OpenTodoApp/OpenTodo/compare/v1.23.0...v1.23.1).
This was the published Calma release after the v1.23.0 tag failed checks.
The first-sync performance fix is in the upstream client. No change under
`internal/`, no migration and no change to the 336 paths or 483 operations.
Odot's own first-copy implementation is unaffected.

### 1.23.0 — 17 December 2026

Calma: a calmer phone and tablet OpenTodo — a four-icon phone tab bar, Projects
as cards, Today's Habits row, Upcoming's pinned week, a simpler task page and a
floating rail/task panel on touch tablets — plus the new default themes **Luce**
(light) and **Notte** (dark) across the upstream clients. One right-click menu
fix in lists.

Checked against the tag: `docs/openapi.json`, `docs/sync.md`,
`docs/quick-add.md`, `docs/api.md`, `docs/build-a-client.md`,
`docs/stability.md`, `internal/sync/ops.go`, `internal/e2ee/contentfields.go`
and `internal/store/migrations` are byte-identical to v1.22.2. The API surface
remains **336 paths and 483 operations**, `MinClientVersion` is still **1**,
and no migration was added.

- **API and sync:** no added, removed or changed operation; no new op field,
  quick-add grammar, E2EE content field or migration.
- **Server:** no protocol change; the only `internal/` changes are test
  fixtures (the upgrade fixture and theme templates) and the MCP block view.
- **Clients:** the phone/tablet redesign and the Luce/Notte themes are upstream
  UI; Odot's own Android UI and theme remain independent.
- **Release state:** v1.23.0 is tagged (`be2eb55`, "Prepare 1.23.0") and its
  changelog entry is dated today; the GitHub release page was not yet
  published when this was checked.

**Effect on Odot: none required.** Current builds sync against v1.23.0. The
release opens no client gap and requires no UI or theme change.

### 1.22.2 — 16 December 2026

The upstream Apple Watch app gets its icon and reaches TestFlight/the App
Store, the iPhone app asks about a complete link, the first visit becomes a
full-page setup, Review can sit beside Inbox and Today, and the calendar gains
a task right-click menu. The CLI gains sub-projects and a date-only task drop
is fixed.

Checked against the tag: `docs/openapi.json`, `docs/sync.md`,
`docs/quick-add.md`, `docs/api.md`, `docs/build-a-client.md`,
`docs/stability.md`, `internal/sync/ops.go`, `internal/e2ee/contentfields.go`
and `internal/store/migrations` are byte-identical to v1.22.1. The API surface
remains **336 paths and 483 operations**, `MinClientVersion` is still **1**,
and no migration was added.

- **Web banner:** `internal/httpapi/appbanner.go` and `internal/web/appbanner.go`
  only add `?complete` to the web app banner for `/task/<id>?complete`; the CLI
  `--parent` addition and the rest are client/CLI or test-fixture work, not a
  server API change.
- **Clients, CLI and Apple platforms:** the remaining work is upstream client
  UI, onboarding, watch/iOS and calendar-UI work. No sync, E2EE, quick-add or
  database shape changed.

**Effect on Odot: none required.** Current builds sync against v1.22.2. The
watch, iPhone native screens and CLI surfaces remain outside Odot's scope and
open no task-first client gap.

### Odot follow-ups to 1.21.1 / 1.22.1 — 16 December 2026

Shipped for testing in `v1.9.11-dev7`, `-dev8` and `-dev9` (PRs #30–#34; the
work log has the details):

- **E2EE** mirrors the 1.22.1 content table (entities `field`, `form`, `place`,
  `frame`, `user_prefs`, …) and seals JSON object content (`task.origin`,
  `task.location`, `task.requester`, `place.geo`, `form.fields`); a form follows
  its project's scope. Fields already plaintext on an encrypted account are
  sealed on their next edit, not retroactively.
- **Recurrence** reads and rolls several days of the month and every N months on
  an ordinal weekday; the 1.22.1 shared rule vectors pass.
- **`reopen_subtasks`** reopens completed subtasks without a rule of their own
  (not trashed ones) when a series rolls, with a repeat-sheet toggle.
- **`start_time`** defers Today until that minute on the start day, is cleared
  with the date or Someday and kept across date moves; the task sheet can edit
  it. Quick add reads `start`/`starts` in all seven vocabularies.
- **`repeat_minutes`** (15–1440) repeats a task's relative reminder every N
  minutes while the task is open: the reminder editor's "Remind again" row,
  armed ahead within the local notification budget.

Still open: the cosmetically hidden pre-sign-in version (`v?`), the product
gaps at the end (custom fields UI, habits, …), and the pre-existing reminder
limits: Odot manages one relative reminder per task, so upstream's
absolute/deadline/location reminder kinds and its derived repeat on later
missed occurrence days are not ported.

### 1.22.1 — 16 December 2026

An Apple Watch app, Siri shortcuts, native iPad screens, a quieter first run for
new accounts, Swedish, group by assignee, `start` in quick add, workspace on a
view's rows, the camera in the Android app, an NFC link that completes a task,
calendar account sync states, a task feed without habits and clearer token
guidance. **One additive side-table migration (`0085`).** `v1.22.0` was tagged
but never published (a failed check); its changes folded into this release.

Checked against the tag: `docs/openapi.json`, `docs/sync.md`,
`docs/quick-add.md`, `docs/api.md`, `docs/build-a-client.md`,
`internal/sync/ops.go` and `internal/httpapi/quickadd.go` were diffed between
`v1.21.1` and `v1.22.1`.

- **API surface: 336 paths and 483 operations, up from 482.** One operation
  added, none removed: `PATCH /api/v1/calendar-feeds/feed` (`includeHabits`).
- **The sync wire protocol is unchanged**, and `MinClientVersion` is still 1.
  - `user_prefs.tips` — comma-separated one-time suggestion ids (`habit`,
    `repeat`); clients keep ids they do not know.
  - A view's `hidden_props` may carry `+workspace`, the opt-in token for showing
    a row's workspace. Clients ignore unknown property names, as before.
  - `task.start_time` (from 1.21.1) is now written by quick add with a start
    date, e.g. `Write report start friday 9am`.
- **Quick add's grammar gains `start` / `starts` before a date**, with an
  optional time after it, per language. `starting` still gives a recurrence
  rule its first date.
- **The client guide answers its open questions:** poll no more often than every
  30 s, or every 5 minutes with the live stream; the generated OpenAPI op schema
  types `value` as any JSON and does not require `actor`/`seq`; a server ignores
  unknown `features`. Odot already follows all three.
- **Server: migration `0085_calendar_feed_without_habits`** adds one side table
  (server-only, never synced). No new mandatory setting.
- **Official apps only:** the Apple Watch app, Siri, native iPad screens, the
  Android camera and the NFC completion link.

**Effect on Odot: none required.** Current builds sync against v1.22.1. Two
optional parity items are new data or new product surface:

- **Swedish** (`sv`, a community translation) joins the catalogues Odot does not
  port yet (Czech from 1.18.0); Odot's ten shipped interface languages are
  unchanged, and it ports seven quick-add vocabularies.
- **The quick-add `start` keyword** is not in Odot's port (and neither are the
  recurrence phrases for the two rule forms added in 1.21.1, below); Odot sets a
  start date in the task sheet. See the gaps list at the end of this file.

### 1.21.1 — 14 December 2026

Shared workspace calendars, repeating tasks that grow up (reopen subtasks,
several days of the month, every N months on an ordinal weekday, completed
history and an editable completion time), repeating reminders, a start time,
custom-field defaults, app lock / mutual TLS / image and PDF viewing in the
official Android app, the server version hidden from visitors, and security
fixes. **One additive side-table migration (`0084`).** `v1.21.0` was tagged but
never published (a failed check); its changes folded into this release.

Checked against the tag: `docs/openapi.json`, `docs/sync.md`,
`docs/recurrence.md`, `docs/api.md`, `docs/build-a-client.md`,
`docs/stability.md`, `internal/sync/{ops,kinds,kindnames,entitychecks,status,recurring}.go`
and `internal/httpapi/workspaces.go` were diffed between `v1.20.0` and `v1.21.1`.

- **API surface: 336 paths and 482 operations, up from 334 and 480.** Two
  operations added, none removed: `GET /api/v1/views/{id}/tasks` (the tasks a
  saved view matches, in its sort) and `PUT /api/v1/daily-notes/{day}` (open or
  create a day's daily note).
- **The sync wire protocol is unchanged**, and `MinClientVersion` is still 1, so
  a v1.21 server accepts every 1.x client. The op schema adds six fields and two
  value kinds:
  - `task.start_time` — `"HH:MM"` (00:00–23:59) or null, the wall time a dated
    `start` begins at; on that day the task stays out of Today until then. Read
    only while `start` is a date, and cleared by the app in the batch that makes
    `start` null or `"someday"`.
  - `reminder.repeat_minutes` — whole minutes 15–1440 or null; once `fire_at`
    has passed, a time reminder fires again every that many minutes while its
    task is open. Firings are derived on each device and on the server, never
    written.
  - `task.habit_ask` (boolean) and `task.reopen_subtasks` (boolean): ask how much
    at a habit check-in; reopen completed subtasks when a repeating task rolls.
  - `field.default_value` — **content** (encrypted on an encrypted account): the
    value a task created where the field applies starts with.
  - `goal.weight` — a sub-goal's share of its parent's progress.
- **Attachment URLs may be app links** (`obsidian://…`, etc.), not only
  http(s); `entitychecks.go` accepts them through `origin.IsAppLink`, and public
  pages show them as plain text. Downloads and uploads are unchanged.
- **`POST /api/v1/workspaces/{id}/members` accepts `userId`** beside `email`, to
  add the caller's own agent account. The generated OpenAPI now lists both as
  required, but the handler takes either (`workspaces.go`); Odot's email-only
  call is unaffected.
- **The server version is hidden from signed-out visitors** (#2827):
  `/healthz`, `/api/v1/health`, `/api/v1/auth/status` and
  `/api/v1/openapi.json` return an empty `version` unless the request carries a
  session or API token. The field stays present; the OpenAPI description now
  says the API's own version, `1`.
- **Failed sign-ins and quick-add parses now send `Retry-After`** on their 429
  answers.
- **Server: migration `0084_calendar_subscription_workspaces`** — one side table
  holding the workspace a subscribed calendar is shared with; server-only, never
  synced, no new mandatory setting. Calendar subscriptions themselves are server
  tables under `/api/v1/calendar-feeds`, not sync entities.
- **Not applicable to companion clients:** the official apps' app lock, client
  certificates and attachment viewer, the web board's assignee columns and
  drag-pan, and the calendar subscription management UI.

**Effect on Odot: no sync compatibility change, but four findings and four
optional behaviour gaps.** Current builds work against v1.21.1; the supported
range extends to v1.22.x.

1. **Custom-field definitions are not covered by Odot's E2EE content table.**
   Odot lists the entity as `custom_field` (`lib/src/e2ee/fields.dart`); the op
   schema's entity is `field` (`name`, `options` and now the content field
   `default_value`). `lifecycle.migrate` and `seal` match by the synced entity
   name, so enabling encryption through Odot leaves a custom field definition's
   `name`, `options` and `default_value` plaintext on the server. Odot creates
   no custom fields itself; this shows on accounts whose fields were defined in
   the web app, and it is the same completeness class as the 1.20.0
   `comment.anchor` fix. Fix: key the entry `field` and include `default_value`.
2. **Two new recurrence rule forms do not parse in Odot** (`lib/src/quickadd/rule.dart`):
   several days of a month (`every 1st, 15th` / `every 10th and 25th`) and every
   N months on an ordinal weekday (`every 6 months on the last weekday`,
   `every 3 months on the 2nd tuesday`). `parseRule` fails (`unexpected ","`,
   `unexpected "and"`, `unexpected "on"`). A task carrying one still syncs and
   displays (`recurrenceLabel` shows the raw rule) but `setCompleted` treats it
   as a one-off: ticking it completes the task and ends the series instead of
   rolling to the next occurrence. That is exactly the documented old-client
   behaviour in `docs/recurrence.md` (a 1.0 device shows such a rule as text and
   completing ends the series), so it is degraded rather than corrupted — but
   it is the one place a v1.21+ task behaves differently in Odot. Extend the
   ported grammar and shared vectors.
3. **The pre-sign-in version label reads `v?`.** Odot's connect screen calls
   `/api/v1/health` unauthenticated and shows `serverVersionLabel(version)`; on
   v1.21.1+ that response carries an empty version. After sign-in `AppState`
   re-calls health with the session and Settings/Home show the real version.
   Cosmetic: hide the label before sign-in or say it appears after sign-in.
4. **`start_time` is ignored.** Odot's view rules start a task at the beginning
   of its `start` day, so a task with `start_time: "09:00"` appears in Today all
   day instead of from 09:00. Odot also never clears `start_time` when it sets
   `start` to null (the server accepts it; the field is read only while `start`
   is a date).
5. **`reopen_subtasks` is ignored.** Ticking a repeating task in Odot rolls the
   series without reopening completed subtasks that have no rule of their own
   (the web app reopens them in the completion batch).
6. **`repeat_minutes` is ignored.** Odot schedules one local notification from
   `fire_at`; a repeating reminder set in the web app rings once in Odot.
7. **App-link attachments open by sharing their URL text**, with no scheme
   check, so `obsidian://…` rows arrive and open without error; nothing to fix.

**No change needed for:** `goal.weight` (Goals is out of scope), `habit_ask` (no
Habits UI), `user_prefs.tips`, `hidden_props` tokens, the daily-note and
view-tasks routes, the rate-limit headers, or the official-app features.

### 1.20.0 — 12 December 2026

A security release from December's audit, and a notes release: the Stream
journal, voice notes, live Markdown, passage comments, Resurface and Shelve,
note-to-task links and native iPhone/tablet screens. **No migration.**

Checked against the tag: `docs/openapi.json`, `docs/sync.md`,
`docs/recurrence.md`, `docs/stability.md` and `internal/sync/ops.go` were diffed
between `v1.18.0` and `v1.20.0`. `v1.19.0` was tagged but never published (a
failed check); its changes are folded into this release.

- **API surface: 334 paths and 480 operations, up from 333 and 478.** One path
  added, none removed: `PUT`/`DELETE /api/v1/notes/{id}/presence` (who has a
  note open; in memory, never the op log). `GET /api/v1/export` adds a
  `resurface` array; `Note.shelved_at` and the `own_key_missing` error code are
  additive.
- **The sync wire protocol is unchanged.** `/api/v1/sync` keeps the same
  request and response, and `MinClientVersion` is still 1, so a v1.20 server
  accepts every 1.x client. `docs/sync.md` adds only:
  - `comment.note_id` (the note a passage comment is on, instead of `task_id`),
    `comment.anchor` (the commented passage; content, encrypted on an encrypted
    account) and `comment.resolved_at`;
  - `note.shelved_at` — this is in `internal/sync/ops.go` but is missing from the
    v1.20.0 `docs/sync.md` field table, so it was verified against the generated
    schema fixture and OpenAPI schema;
  - a `presence` live event. It is not an op and is held in memory only.
- **The op schema also adds** the personal `resurface` entity (`next_day`,
  `step`, `seen_day`) and `user_prefs.notes_per_day`. Both are additive; a client
  that ignores them keeps converging.
- **Security:** the fixes are server-side and do not change the client contract:
  deactivated accounts stop writing, agent accounts can only be added by their
  owner, attachments open only as plain media types, stored tokens are bound to
  the address they were entered for, removing someone from a workspace also
  ends their access to its sub-projects, and the build moves to Go 1.27.5.
  Odot needs no change, but v1.20.0 is the recommended server upgrade.

**Effect on Odot: none required for compatibility.** Current builds sync and
work against v1.20.0. Four new things can reach an Odot replica without a screen
of their own — note comments, note attachments and voice recordings, shelved
notes and the personal `resurface` record. Odot's unknown-field and unknown-entity
tolerance preserves all of them. Three client gaps were fixed in **v1.9.9** so
those features can be relied on:

1. **E2EE scope for note comments and note attachments.** `E2eeScope.personal`
   used to resolve a comment or attachment only through `task_id`. A note comment
   or note attachment has an empty `task_id` and a `note_id`, so it was classified
   as personal even when its note is in a shared project; with sealing on, the
   incoming-plaintext pass or the enable/disable migration could seal content that
   must stay plaintext for the other members. It now resolves `note_id` to the
   note's project before falling back to personal.
2. **`comment.anchor` is content.** It is now beside `comment.body` in
   `lib/src/e2ee/fields.dart`; without it, an anchor on a personal note was not
   sealed when encryption was enabled through Odot and stayed plaintext on the
   server. This is E2EE completeness only — Odot still has no comment UI.
3. **Shelved notes still showed.** `Repo.notes()` now also filters
   `shelved_at == null`, so a note shelved in the web app leaves Odot's list too.
   `note(id)` still opens it, as upstream search does.

**No change needed for:** the `presence` event (Odot's live parser reacts only to
`ops` and drops unknown event names), `origin.kind = "note"` (Odot stores origin
but does not render it), `resurface` and `notes_per_day` (unused), and the new
attachment media-type rule (Odot downloads attachments; a refused upload shows
the server's error).

**Not applicable to a companion client:** the Stream, voice capture and
transcription, the note writing tools, native iPhone and tablet screens, and the
server-side enforcement of the security fixes.

### 1.18.0 — 10 December 2026

Goals as their own space, agent accounts for AI assistants (and A2A delegation to
a remote agent), calmer settings, request forms with files and email
confirmation, and the app in Czech.

Checked against the tag rather than the notes: `docs/openapi.json`,
`docs/sync.md`, `docs/recurrence.md` and `docs/stability.md` were diffed between
`v1.17.2` and `v1.18.0`, and every operation Odot calls was compared field by
field.

- **API surface: 17 paths added, 0 removed; 0 operations removed.** The additions
  are `/agents` (with tokens, projects, disable/reactivate, `a2a`), `/goals`,
  `/goal_links`, `/goal_metric_entries`, `/forms/confirm`,
  `/projects/{id}/forms` and `/settings/a2a`.
- **The operations Odot uses changed additively only**, no removed field and no
  type change in any of them (`POST /api/v1/sync`, `GET /api/v1/me`, workspaces,
  members, grants, transfer, leave, comments):
  - `POST /api/v1/sync`: `members[].kind` on workspaces and memberships —
    `agent` for an agent account, omitted for a person (`Kind` is
    `json:"kind,omitempty"` in `internal/sync/members.go`, fed by
    `auth.AccountKindAgent`).
  - `GET /api/v1/me`: `time_format` (`"12h"`, `"24h"`, `"system"`).
  - `POST /api/v1/tasks/{id}/comments`: optional `visibility` (`""` or `public`,
    the desk's public replies).
- **The sync wire protocol is unchanged.** `docs/sync.md` is byte-identical
  between the two tags, so no entity or field was added to the op log: goals,
  agent accounts, forms and A2A are server tables behind REST, and Odot's
  field-level replica is unaffected.
- **`MinClientVersion` is still 1**, so no client is turned away by the new
  server.
- **Server: migrations `0081`, `0082`, `0083`**, additive. No new mandatory
  variable; A2A is off until the owner turns it on.

**Effect on Odot: none required.** Current builds work against 1.18.0 and the
supported range extends to v1.18.x. Two things now reach an Odot screen that did
not before, both harmless: an agent account can be a project or workspace member
and can be assigned a task, so it appears in member and assignee lists as a
person. `members[].kind` is there to label it.

**Deliberate gaps (optional work, in order of value):**

1. **Czech.** `cs` is a community catalogue reviewed by a native speaker, and
   Odot's runtime and catalogues are upstream's, so shipping it is a copy of
   `web/src/locales/cs.json` plus one line in `lib/src/i18n/locales.dart` (marked
   community, as upstream lists it).
2. **Latvian and Russian quick add.** Upstream now bundles `lv` and `ru`
   vocabularies; Odot ports seven. The ROND-safe font question is settled for
   Russian since Allo 1.2.4 covers Cyrillic.
3. **Quick-add parity:** `in 20 minutes`, `remind me at due time` (a reminder that
   fires at the due time and moves with the task) and the monthly day-of-month
   fix (#2698) are in upstream's grammar and not yet in Odot's port.
4. **`members[].kind`** in the sharing and workspace member lists, to show an
   agent account as an agent.
5. **`/me.time_format`** is a fallback for a device that has not pulled
   `user_prefs.time_format` yet; Odot already syncs that preference, so this is
   only useful before the first pull.
6. **Arabic and Japanese** catalogues now exist upstream, but Allo has neither
   script; they would render in the system font. Not offered until there is a
   font decision.

**Not applicable to a companion client:** the Goals space, A2A delegation, agent
tokens, request-form pages, native screens and the Android widget additions.

### 1.17.2 — 7 December 2026

The first published 1.17 release (1.17.0 and 1.17.1 were tagged but not
published): all-workspaces views, Inbox sections, global custom fields, sharing
with sub-projects, assignment from quick add, per-device notification categories,
Home Assistant zones, and server-side service desks/request forms.

- Server: **migrations `0079` and `0080`**, both additive; no new mandatory
  setting. Service desks are off until the owner enables them.
- API: **316 paths**, up from 311. The five additions are
  `/settings/desks` (GET/PUT), `/forms/{id}/link` (POST/GET/DELETE),
  `/forms/{token}` (GET), `/forms/{token}/submit` (POST) and
  `/places/home-assistant` (PUT). No paths or operations were removed.
- Sync: the `/api/v1/sync` path and its request/response schema are unchanged.
- Schema additions: `project.desk`; `task.request_status` and `task.requester`
  (`requester` is E2EE content); `field.workspace_id = "*"` for global fields;
  a new `form` entity; `label.hidden_props`; `comment.visibility`;
  `place.managed_by`; view-level `hidden_props`; `user_prefs` fields for
  all-workspaces and hidden properties; `focus_flow_ratio`; `unlinked_mentions`;
  and new error codes for desks/forms. All are additive.
- UI: web/native app features only; the server also adds the Android Project
  widget metadata, but that widget belongs to OpenTodo's own Android app.
- Data: existing task/project/note/comment shapes are unchanged.

**Effect on Odot:** **none required for compatibility.** Odot's sync path,
field-level replica and `/api/v1` calls are unchanged. It tolerates the new
fields/entities by design. `form` rows are stored but not shown; Inbox sections,
global fields and all-workspaces views are ignored by Odot's own screens; a task
with `requester`/`request_status` still opens and edits normally. Service desks
are off by default and refused on E2EE accounts, so they cannot appear in an
encrypted Odot account.

**Optional, not required:** add a Desk/Forms UI, global-field support, Inbox
section grouping, workspace-wide views, Home Assistant place management, or
per-device push notification categories. These are feature work, not a
compatibility release. Adding `requester` (and `form` content fields) to Odot's
E2EE content table would be harmless hardening, but Odot never writes those
fields and does not display them today.

### 1.16.0 — 4 December 2026

Billable tasks and invoice text. Billing is off until enabled in the web app's
profile settings.

- Server: **no migration and no new setting**.
- API: **same 311 paths and operations**; two task fields (`billable`,
  `billing_text`) and one project field (`billable`) are added. All are additive.
- UI: web/server only. The Android and iPhone apps are unchanged.
- Data: no stored shape changes.

**Effect on Odot:** none required. Odot ignores unknown fields by design, so the
new billing fields neither break sync nor the task list. Odot has no Billing
controls yet; if that is wanted, it is a new feature, not a compatibility fix.

### 1.15.0 — 4 December 2026

A quieter navigation and task-page pass: Loop home, Daily check and Calendar Year
are gone, Next/Waiting/Someday/Assigned live in Anytime and built-in views, and
menus/rows/headers share one system.

- Server: **no migration and no new setting**.
- API: **no delta at all** — the v1.14.0 and v1.15.0 `openapi.json` files have the
  same 311 paths, the same operations and the same schemas. Only `info.version`
  changes.
- UI: navigation, menus, task-page sections and keyboard shortcuts changed; old
  links open the equivalent new place.
- Data: stored tasks, projects, sections, labels, views, focus and pins are
  unchanged.

**Effect on Odot:** none required. Odot talks to `/api/v1`, not to the web UI, and
its 1.14-compatible routes and field names are byte-for-byte the same in 1.15.
The changed web navigation and shortcuts remain server/web-only; Odot's own
Today, Upcoming, Inbox and project views continue to work. No release is needed
for this upstream version.

### 1.14.0 — 4 December 2026

Themes can be opened from a link or pasted from a theme file/VS Code theme, and
long notes were repaired.

- Server: **no migration and no new setting**.
- API: no paths or operation shapes changed. The only OpenAPI delta is the new
  `note_ahead` error code when a REST/MCP/`ot` note replacement has a plain-text
  copy older than the note document.
- Notes: long notes near the size limit sync/save again; non-Latin notes count
  UTF-8 bytes, so devices stop repeating a refused append.
- UI: theme library links, Paste theme on Appearance, Close the day no longer
  offers to move another member's unticked task.

**Effect on Odot:** drop-in. Odot writes the `description` field and never
replaces `notes_doc` through the REST/MCP note route, so `note_ahead` does not
touch its sync path. The theme link/paste library and rich-note repair remain
server/web-only features; no Odot change is required.

### 1.13.3 — 2 December 2026

First published 1.13 release; 1.13.0, 1.13.1 and 1.13.2 were tagged but never
published.

- Server: migration `0078` adds indexes for fast Trash purging.
- API: adds `Project.no_next_action`, `/api/v1/settings/push/apple-relay`, and
  `/api/v1/import/jobs/{id}/items`; the `/api/v1/push/apple` registration routes
  arrived in 1.12.
- No task, sync or encryption shape changes.
- UI: tighter frame, quick filters, group by deadline, Today completed-tasks
  option, habit cards, Loop explanations, time-entry Statistics, Locations map,
  Inbox widget and richer native widget rows.

**Effect on Odot:** drop-in. `no_next_action` is preserved but unused. No app
change required. Grouping by deadline, quick filters and the Loop view remain
feature gaps. See [Roadmap](../ROADMAP.md).

### 1.12.0 — 29 November 2026

Mostly fixes:

- calendar Day/Week views on computers;
- Android opening its offline copy when the server is unreachable;
- moving tasks to the Inbox;
- **Done on a repeating notification** now completes the occurrence actually
  due and leaves an occurrence already completed elsewhere alone;
- iPhone widget completion, readable encrypted exports and comment restoration;
- new `enc:v2:` ciphertext format that upstream apps can read;
- API groundwork for iPhone push under `/api/v1/push/apple`;
- migration `0077` adds the iPhone push registration table; it only adds.

**Effect on Odot:** no compatibility change. Odot's notification action already
keys completion by the reminder's day, so the upstream wrong-occurrence fix does
not require a matching change. The new `enc:v2:` format is the exception — see
below.

### 1.11.0 — 28 November 2026

The phone web UI was redesigned, the old phone screens and their switch were
removed, and **Habits** became complete: week board, past-day check-ins, tiny
versions, skip days, targets/amounts, day notes, streaks and a year heatmap.

**Effect on Odot:** no API change; phone UI is upstream web UI and does not
affect Odot. Habits remains a native Odot feature gap. v1.10.2 and v1.10.3 were
web-only touch fixes.

### 1.10.x — 26–27 November 2026

Phone layouts for calendars, boards, timeline, Inbox processing, Updates,
Habits, Notes, Routines and Statistics; touch-readable tooltips; timeline
buttons. 1.10.0 was never published; 1.10.1 carried it.

**Effect on Odot:** no API change; no app change. Server-served phone screens do
not affect Odot's Flutter UI.

### 1.8 / 1.9 — 26 November 2026

1.8 was prepared but never published; its changes shipped in 1.9.0.

- 1.8's dashed-range quick-add rule was ported to Odot.
- 1.9 added `complete_subtasks = keep`, assignment-aware views,
  `today_assignees`, workspace feature switches, series occurrence records and
  the series-date guard.
- Odot implemented the 1.9 client behaviours: kept subtasks, assignment filtering,
  workspace Calendar/Reviews switches and refusing to move a series onto a
  recorded date.

**Effect on Odot:** no API break; client work was implemented in Odot v1.4.7.
Remaining 1.9-era polish: assignee rows, an **Assigned to me** view, workspace
feature administration and workspace custom-field UI.

### 1.6 / 1.7 — 24 November 2026

OpenAPI description, health-check and first-run changes, admin token scopes and
MCP guidance, and assignment/status push subscriptions. There were no changes to
the task, project, sync or encryption shapes Odot uses.

**Effect on Odot:** no migration, no code change; unknown additive fields stay
opaque in the replica.

## Compatibility notes

### API surface Odot relies on

The v1.5-era `/api/v1` routes Odot calls remain present through v1.31.0. Unknown
fields are preserved in `Task.raw`, `Project.raw` and the other decoded maps, so
an upstream-only field does not require a client migration.

### Encryption field coverage since 1.24.0

The [upstream content table](https://github.com/OpenTodoApp/OpenTodo/blob/v1.25.1/internal/e2ee/contentfields.go)
adds **`user_prefs.quick_queries`, `form.brand` and `form.intro`**.
Odot 1.9.13's [field list](../lib/src/e2ee/fields.dart) lacks all three.
The [account rewrite](../lib/src/e2ee/lifecycle.dart) selects rows by that
list. It can skip existing values when enabling or disabling encryption.
This matters even without an editor for those values. Existing task titles
and notes retain their previous field classification.

Use a client that covers these fields for encryption changes on affected
accounts. The post-1.9.13 change covers enable, disable, unlock and queued
writes. An upgrade alone cannot repair previously skipped values. Review
earlier migrations separately before making further encryption changes.

OpenTodo 1.31.0 adds **`user_prefs.workspace_priority_names`**, which Odot
covers after 1.9.16. On 1.9.16 or earlier, use OpenTodo's web app to turn
encryption on or off for an account that names priorities per workspace.

### Encryption: `enc:v1:` and `enc:v2:`

Odot currently writes **`enc:v1:`** and reads both v1 and **`enc:v2:`**. OpenTodo
1.12 introduced the v2 format, which binds a ciphertext to its operation
timestamp:

```text
enc:v2: + b64url(stamp(8) || nonce(12) || AES-256-GCM(...) || tag(16))
AAD = "opentodo/e2ee/v2\0" + entity + "\0" + entityId + "\0" + field + "\0" + stamp
```

The current OpenTodo apps still write v1, so there is no immediate break. Odot's
v2 read path verifies the stamp against the operation timestamp; writes stay v1
until OpenTodo switches. See [the v2 envelope guide](e2ee-v2.md).

### Notification completion

Odot's reminder action stores the occurrence day in the notification payload and
calls `completeOccurrence(task, day)` after checking that the day's record is
still open. It does not need the upstream 1.12 notification fix.

## Remaining feature gaps

These are product gaps, not compatibility breaks. The standing product-scope
decision for the OpenTodo areas Odot will not support is in
[Out of scope](out-of-scope.md).

- **Habits** — no Habits screen, habit cards, check-in states, skips, targets,
  day notes, streaks or habit reminder form, and no "ask how much" (`habit_ask`).
- **Custom fields** — definitions (`field`) and values (`fields.<id>`) sync into
  the replica and encrypt with the rest of content, but there is no field
  editor, so no default-value UI (`field.default_value`) or per-field UI.
- **Reminder kinds and missed-occurrence repeats** — Odot manages one relative
  reminder per task; upstream's absolute, deadline and location reminder kinds,
  and the extra fire a relative reminder makes on each later missed occurrence
  day, are not ported. (`repeat_minutes` is honoured; see "Odot follow-ups".)
- **Calendars and calendar feeds** — no calendar view or iCal feed UI; shared
  workspace calendars are server-only state.
- **Language catalogues** — Czech (1.18.0) and Swedish (1.22.1) are not ported.
- **Quick-add words after 1.5.0** — `in 20 minutes` and `remind me at due time`.
- **Time entries** — the synced data is accepted by the replica but there is no
  time-entry UI or Statistics view.
- **Locations map** — no map surface.
- **Theme library / Paste theme** — instance themes and accents work, but not the
  upstream theme-link import or paste-theme editor.
- **Loop / next-action view** — no Loop home or Next view.
- **Upstream Inbox widget and iPhone push** — Odot has its own widget and no
  iPhone push relay.
- **Quick filters** — named filters support a subset of upstream expressions.
  Built-in order still uses `quick_filters` separately.
- **List preferences** — label and saved-view ordering remain open.

## Maintenance rule

When OpenTodo releases again:

1. Add a dated section at the top of **this file**.
2. State the API diff, migrations, and whether Odot needs a compatibility change.
3. Update the target in this file and in `README.md`.
4. Update the feature-gap list and `ROADMAP.md` if the release changes a gap.
5. Delete no history; superseded details stay in this file.
