# Out of scope

Odot is a local-first **task and todo** app built on OpenTodo's data model and
sync. It is deliberately not a full OpenTodo client.

## The boundary

- **In scope:** tasks and everything that serves them — quick add, lists and
  views, dates, priority, estimates, subtasks, repeating tasks, reminders,
  history, widgets, sync, offline use and encryption.
- **In scope as organisation:** workspaces, projects, sections and labels, plus
  the project sharing and access controls already in the app. They exist to keep
  tasks organised.
- **Secondary:** notes. Task, project, standalone and daily notes are supported,
  but they are not a second product and Odot does not promise OpenTodo's full
  note surface.
- **Never supported:** every other OpenTodo product area. If it is not already
  in Odot and it is not tasks, their organisation, or notes, it is permanently
  out of scope: no milestone, no planned parity, and no plan to support it when
  a new upstream release adds it. Data for many of these areas already syncs
  through the replica; storing it is not a promise to build a surface for it.

This page is the standing product-scope decision, not a parity report. The
[parity report](parity-report.md) records what the code currently does,
[the impact history](IMPACT.md) tracks upstream compatibility, and the
[roadmap](../ROADMAP.md) contains only task-first work inside this boundary.

## Habits, routines and automation

Odot has no habit, routine or automation product. Not planned:

- **Habits** — habit schedules and days, targets and amounts, check-ins and
  skips, day notes, streaks, heatmaps, habit reminders, “ask how much”
  (`habit_ask`), graduated habits and habit views.
- **Routines** — scheduled multi-step routines, run history, failure
  notifications, routine emails, and the template library used to create
  projects from them.
- **Automation rules** — triggers, conditions, actions, run logs and proposals.
- **Webhooks and deliveries.**
- **Issue connections** — GitHub/GitLab issue import and follow-up links.
- **Email-to-task capture** — the IMAP inbox and its receipts.

## Goals and objectives

OpenTodo's goals and objectives product is out of scope: goal records, weights,
periods, objectives/planner views and goal progress reporting. Odot's planning
is the task list and the task-focused views around it.

## Custom fields

Custom-field definitions (`field`), task values (`fields.<id>`), default values,
per-field editors and filtering or grouping by custom fields are not planned.
Their data is accepted by the replica and encrypted with the rest of the
content; Odot will not add a custom-field UI.

## Time tracking

Time entries and everything around them are out of scope: the timer, running
entry, tracked-minute reports and CSV export, time-entry editing in Trash, and
time-based statistics.

## Calendars, time blocking and external schedules

Odot keeps its task-only month grid. Not planned:

- **External calendar sync** — Google, Microsoft, CalDAV, iCal feeds and
  subscriptions, other people's calendars, and calendar events inside Today.
- **Shared workspace calendars** and calendar account sync states.
- **Calendar views** beyond the existing month grid: week, day, year, multi-day
  spans and drag-to-reschedule calendars.
- **Time blocking** — frames, slots, free-time search and planning blocks.
- **Focus sessions and day planning** as a separate product surface.

## Places, locations and maps

Task locations, saved places, the map picker and map view, map-provider
settings, and location/geofence reminders are not planned.

## AI, assistants and integrations

Not planned:

- The in-app **AI assistant**, its proposals, memory, skills and settings, and
  AI-assisted capture.
- **Voice capture and speech-to-text**, including the camera/voice capture
  surfaces OpenTodo ships on Android and iPhone.
- The **MCP server and OAuth bridge**, the `ot` CLI, and the **device relay**
  for encrypted accounts.
- **Home Assistant**, **n8n**, the browser capture extension, the Obsidian
  plugin and the Markdown vault.

## Notifications, reminders and push

Odot's reminders are local to the device. Not planned:

- Server-side **notification inbox/bell** entries for assignments, mentions,
  routine failures or “ready to start” tasks.
- **Push notifications**, per-device push subscriptions, delivery checks and
  platform push services.
- **Notification channels** (ntfy, Pushover, Gotify, signed webhooks) and
  outbound notification delivery.
- The **weekly email digest** and other notification email.
- Reminder kinds beyond Odot's one relative reminder per task: absolute,
  deadline-relative and location reminders, multiple reminders per task,
  default-reminder rules, and extra firings on later missed occurrence days.
  (`repeat_minutes` on the relative reminder is supported.)

## Collaboration

### Supported today

Odot supports the primitive, server-backed sharing that is useful for tasks:

- **Workspaces** — switch, create and rename; see members and groups; invite a
  person by email; see and revoke pending invitations; leave or transfer
  ownership; move a project between workspaces. Groups are read-only.
- **Project sharing** — add a member by email, view the owner, change a
  viewer/editor/admin role, remove a member; accept, decline or revoke project
  and workspace invitations.
- **Public access** — project public links (view or tick, list or board layout,
  expiry) and single-task pages (view, reply or tick, expiry).
- **Shared-project activity** and per-task change history.
- **Assignment-aware personal views** — personal lists hide tasks assigned to
  someone else and can opt into showing them (`assignee_id`,
  `co_assignees` / `today_assignees`).

Shared projects are never end-to-end encrypted, and an account with encryption
enabled cannot share a new personal project. Group grants are read-only in
Odot; managing groups and grants remains a server/web-app job.

### Never planned

- **Task assignment as a workflow** — an assignee picker, assignee rows, an
  **Assigned to me** view, assignment from quick add, assignment notifications
  and take-turns rotation. Reading `assignee_id` and `co_assignees` for the
  personal-view filter above is the only support Odot keeps.
- **Comments** — task and note comment threads, replies, reactions, `@mentions`
  and note-passage anchors. Comment data is already accepted by the replica and
  covered by the E2EE table; Odot will not surface it.
- **Presence and real-time collaboration** — live cursors, who-is-viewing
  indicators, collaborative task editing beyond the field-level sync, and
  pass-the-turn editing.
- **Notification surfaces for collaboration** — assignment, mention, turn and
  comment notifications, an in-app notification inbox and push delivery.
- **Advanced membership administration** — invite links that create accounts,
  group management, editing group grants and custom access beyond the existing
  project roles.
- **Note collaboration** — comments on notes, note public pages and shared-note
  presence.

**Assignment is a scope choice, not a protocol wall.** `assignee_id` is an
ordinary synced task field; the server validates it against the project's
membership and the writer's role, and the app already has the project member
list. A minimal assignee picker would therefore be a modest UI and sync change.
It is the full workflow around it — assignment notifications, Assigned-to-me,
quick-add assignment and take-turns — that is a different product. Odot will
not build either.

## Notes — secondary, not a parity target

Task notes, project notes, standalone notes, daily notes, Markdown, checklists,
task/project/note mention links, note appends and Yjs merge are supported. The
[notes map](NOTES_MAP.md) is the code-level record.

Not planned:

- Images embedded inside notes and images inside note/comment content;
  attachments stay separate files.
- Note public pages and note comments.
- Backlinks, unlinked mentions, a note graph, note tokens/filters and rewrite of
  mention labels after a rename.
- Note templates, note labels, favourites/pinning, bulk note actions and
  turning notes into tasks.
- Note presence, live collaborative editing UI and other upstream note-product
  surfaces.

Daily notes also do not grow a template or a “project for daily notes” setting.

## Files and platform extras

- File and image **attachments** are supported and open or share through the
  system. **Link attachments**, an in-app PDF/document viewer, camera capture
  and voice recordings are not planned.
- **Apple Watch**, **Siri shortcuts**, native **iPad** screens, an iPhone widget
  and iPhone push are not planned. Odot's iOS build remains experimental and
  unsupported; see [iOS (experimental)](ios-experimental.md).
- The OpenTodo **web/PWA interface**, browser extension, desktop-only layouts
  and printing lists are not planned. Odot's client is the Android app, with
  the experimental iOS sideload build.

## Server administration and data migration

The Server tab keeps the administration it already has: users and roles,
invitations, reading the audit log, backup status and running a backup, and the
storage figure. Not planned:

- Server **backup restore**, backup destinations and the rest of the server
  settings UI (SMTP, branding, theme editing, storage configuration, audit
  verification/export and similar operator screens).
- **Import** wizards and converters (Todoist, Asana, Linear, Vikunja, CSV, own
  export re-import), import previews and undo.
- The project **template library** and saving/creating projects from templates.
- The public **demo instance** or a multi-tenant host console.

## Anything not listed

The boundary above is the rule: if an OpenTodo feature is not already in Odot
and is not part of tasks, their organisation, or the secondary notes surface,
it is out of scope whether or not this page names it. Compatibility with its
data is still maintained through the replica and E2EE tables, so the server can
add such a feature without breaking Odot; that is not a plan to ship it.
