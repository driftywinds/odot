# OpenTodo impact on Odot

One running compatibility record, kept up to date after each OpenTodo release.
**Do not create a new `opentodo-x.y-impact.md`; add a new entry here.**

Last checked: **13 December 2026** against OpenTodo **v1.20.0**.

## Current status

- **Odot target:** OpenTodo **v1.20.0** (`/api/v1`).
- **Supported servers:** OpenTodo **v1.5.0 through v1.20.x**.
- **Odot build:** current release works without a compatibility change.
- **Server migrations:** none. v1.20.0 adds one startup column
  (`task_pages.include_comments`, default 0) through `lateColumns`; there is no
  versioned migration and no new mandatory setting.

The OpenTodo 1.x promise still holds: routes, task fields and error codes are
added, not removed or changed. Odot keeps its field-level local replica and
tolerates fields it does not display.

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

The v1.5-era `/api/v1` routes Odot calls remain present through v1.20.0. Unknown
fields are preserved in `Task.raw`, `Project.raw` and the other decoded maps, so
an upstream-only field does not require a client migration.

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

These are product gaps, not compatibility breaks:

- **Habits** — no Habits screen, habit cards, check-in states, skips, targets,
  day notes, streaks or habit reminder form.
- **Time entries** — the synced data is accepted by the replica but there is no
  time-entry UI or Statistics view.
- **Locations map** — no map surface.
- **Theme library / Paste theme** — instance themes and accents work, but not the
  upstream theme-link import or paste-theme editor.
- **Loop / next-action view** — no Loop home or Next view.
- **Upstream Inbox widget and iPhone push** — Odot has its own widget and no
  iPhone push relay.
- **Custom quick-filter queries** — duration filters and their synced order are
  implemented; the upstream query step is not.

## Maintenance rule

When OpenTodo releases again:

1. Add a dated section at the top of **this file**.
2. State the API diff, migrations, and whether Odot needs a compatibility change.
3. Update the target in this file and in `README.md`.
4. Update the feature-gap list and `ROADMAP.md` if the release changes a gap.
5. Delete no history; superseded details stay in this file.
