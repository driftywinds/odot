# Work log

## 2026-12-28 — Odot 1.9.18-dev1 for testing

The owner asked to test the late-repeat and list fixes from #71 on their phone.
Published [v1.9.18-dev1](https://github.com/driftywinds/odot/releases/tag/v1.9.18-dev1)
from be5d76a through the
[release workflow](https://github.com/driftywinds/odot/actions/runs/52309228056)
with diagnostics on; its tests passed. Pubspec stays 1.9.17+17. Verified the tag,
notes, prerelease flag and ARM64 checksum. Latest is still v1.9.17. The result on
the owner's phone remains open, and so does a stable 1.9.18.

## 2026-12-28 — Late repeats move alone

Fixed the known 1.9.17 issue where rescheduling an overdue repeat moved the
whole series, then the other in-scope differences listed in IMPACT.md.

- A late calendar repeat becomes an open occurrence record on the new day and
  the series goes to its next date, as OpenTodo does since 1.31. The date picker
  and swipe share `Repo.reschedule`, which returns the undo. A series that is
  not late, or repeats after completion, still moves as a whole.
- Open records were treated as finished history. One moved in OpenTodo's app had
  no reminder or widget row, and ticking it completed the series' next date.
  Reminders, widget, calendar, History, tick, reopen and delete now handle it.
- Records keep assignees and similar fields. Anytime subtasks wait with their
  parent, Today honours `start_time_hold`, and completing drops time blocks that
  have not started. Quick entry reads a trailing `now` and counts in words.

Left out: habits and take-turns rotation (out-of-scope.md), saved views in Today
and new quick-entry languages. The widget still ignores `start_time_hold`.

Merged [#71](https://github.com/driftywinds/odot/pull/71) at 8fec36d after CI
passed analysis and 998 tests with one skipped. The first run failed one
reminder test, which showed that an unmoved open occurrence must keep its
reminder; the code was changed. The new translations are drafts. Not released.
Device testing and a run against a live 1.31 server remain open.

## 2026-12-28 — Odot 1.9.17 stable

After the owner confirmed dev3 works on their phone, bumped pubspec to
1.9.17+17. Only the version and work log differ from dev3. The
[release workflow](https://github.com/driftywinds/odot/actions/runs/52300369092)
ran with diagnostics off at bcc318b. Verified the tag and downloaded all four
APKs and the AAB to check them against SHA256SUMS. Published the notes, which
cover everything since 1.9.16, and promoted
[v1.9.17](https://github.com/driftywinds/odot/releases/tag/v1.9.17) at the
owner's request. GitHub confirmed Latest and stable. Uploading the AAB to Play
remains with the owner.

## 2026-12-28 — Launch without waiting for the server

The owner's dev2 launch sat on the start-up spinner for a long time and opened
at once in airplane mode. `restore()` waited for the session, the server version,
the second factor and, without a cached key record, the encryption check before
opening the replica. Each of the first three can take 30 seconds or more. The
code is older than dev2.

- The replica opens first. The session, version and second-factor checks run
  behind the lists. Syncing still waits for the encryption check.
- An expired session still goes to sign-in, now after the lists have shown. The
  replica and encryption key stay, as before.
- A late answer is dropped once the account has signed out.

Merged [#70](https://github.com/driftywinds/odot/pull/70) at ae3a7a7 after CI
passed analysis and 952 tests with one skipped. Published
[v1.9.17-dev3](https://github.com/driftywinds/odot/releases/tag/v1.9.17-dev3)
via the [workflow](https://github.com/driftywinds/odot/actions/runs/52297184708).
Verified the tag, notes, prerelease flag and ARM64 checksum. Latest is still
v1.9.16. Launch time on the owner's device remains to be confirmed.

## 2026-12-28 — OpenTodo 1.31 follow-ups

Fixed the three follow-ups from the 1.31.0 review.

- "After completion" series always stand on their own due date, as upstream does,
  so a second completion in one day no longer leaves the task stuck. Reminders,
  the notification's Complete action and the date picker follow the same rule. A
  tap on an outdated row is still ignored.
- `workspace_priority_names` is encrypted. Turning encryption off now opens
  ciphertext that an older build left in the replica. An unlocked device does
  not unlock again after an update, so it would have been written back as is.
- Personal views and the assigned filters count `co_assignees`.

Left out: occurrence records still do not copy assignees, and rescheduling a late
repeat still moves the series.

Merged [#69](https://github.com/driftywinds/odot/pull/69) at d17361e after
[CI](https://github.com/driftywinds/odot/actions/runs/52288391662) passed
analysis and 948 tests with one skipped. The Android build passed too.
Published [v1.9.17-dev2](https://github.com/driftywinds/odot/releases/tag/v1.9.17-dev2)
via the [workflow](https://github.com/driftywinds/odot/actions/runs/52288869259).
Verified the tag, notes, prerelease flag and ARM64 checksum. Latest is still
v1.9.16. Device testing and a run against a live 1.31 server remain open.

## 2026-12-28 — Public Play listing and OpenTodo 1.31.0 impact

Replaced the closed-test and Google Group steps with the public
[Play listing](https://play.google.com/store/apps/details?id=com.dw.otda)
in README, play-listing.md and releasing.md. The listing page loads without
signing in.

Reviewed OpenTodo 1.25.2 through 1.31.0 from the release notes, sync schema,
E2EE content table, migrations and tagged OpenAPI files. Existing task sync
needs no change, so the documented target moves to v1.31.0 and the v1.5.0
minimum stays. Recorded three follow-ups in IMPACT.md: "after completion"
tasks that get stuck after two completions in one day, a missing encryption
field and co-assignee visibility. Reproduced the stuck task by running the
series functions with Dart and the guard from setCompleted. No live server
was run. Docs only, so no app code changed and no release is needed.

## 2026-12-21 — Crowdin translation PRs

Prepared native GitHub integration for the flat Odot JSON catalogs. Kept
English generation and OpenTodo imports separate. Added checks for unexpected
files, lost drafts and English filler on l10n_ PRs. Account connection and
first live sync remain with the owner.

Merged [#61](https://github.com/driftywinds/odot/pull/61) after [CI](https://github.com/driftywinds/odot/actions/runs/50826464934)
passed six temporary Git tests, analysis, 942 app tests and Android build.
One app test skipped. Verified the merged tree against CI and published
[v1.9.17-dev1](https://github.com/driftywinds/odot/releases/tag/v1.9.17-dev1)
from 2f80216 via the [workflow](https://github.com/driftywinds/odot/actions/runs/50827780676).
Verified the ARM64 checksum, tag, notes and prerelease status. Latest is
still v1.9.16. No app code or catalog content changed.

## 2026-12-21 — Odot 1.9.16 stable

After the owner tested dev2, bumped pubspec to 1.9.16+16 and kept the
Experimental language badge. Only the version and work log differ from dev2.
The [release workflow](https://github.com/driftywinds/odot/actions/runs/50820962563)
ran with diagnostics off at a8c983d. Verified the tag and downloaded all
four APKs and the AAB to check them against SHA256SUMS. Published the notes
and promoted [v1.9.16](https://github.com/driftywinds/odot/releases/tag/v1.9.16)
at the owner's request. GitHub confirmed Latest, stable and the full notes.

## 2026-12-21 — Your data and Russian

Filled the missing Your data subtitles for both account modes across ten
target languages. Translated backup warnings and export progress, fixed
mixed-language recovery and reply counts and corrected German settings copy.
Russian combines matching OpenTodo v1.25.1 messages with Odot translations
covering 1,005 IDs. Keep Experimental pending native review and device tests.

Merged [#60](https://github.com/driftywinds/odot/pull/60) after [CI](https://github.com/driftywinds/odot/actions/runs/50811717586)
passed analysis, 942 tests and Android build with one skipped test. The
merged tree matched CI. Published [v1.9.16-dev2](https://github.com/driftywinds/odot/releases/tag/v1.9.16-dev2)
from 0ffa52f via the [workflow](https://github.com/driftywinds/odot/actions/runs/50812881112).
Verified the tag, notes, prerelease flag and ARM64 download against SHA256SUMS.
Latest remains v1.9.15.

## 2026-12-21 — Experimental interface translations

Separated device language resolution from the app selection, added explicit
English and routed interface copy through 1,000 replaceable messages.
Documented offline editing and optional Crowdin setup. Native-speaker review
and physical device testing remain open. Keep translations Experimental.

Merged [#59](https://github.com/driftywinds/odot/pull/59) after green
[CI](https://github.com/driftywinds/odot/actions/runs/50798265669).
Analysis, 939 tests and the Android build passed. The live server test
skipped without credentials. Verified the merged tree matched CI.

Published [v1.9.16-dev1](https://github.com/driftywinds/odot/releases/tag/v1.9.16-dev1)
from fed895e via the [release workflow](https://github.com/driftywinds/odot/actions/runs/50799532543).
Verified the ARM64 APK against SHA256SUMS, confirmed the tag and prerelease
status, added testing notes and checked that v1.9.15 remained Latest.

## 2026-12-21 — Odot 1.9.15 dependency update

Verified both action pins against upstream tags. Squash-merged Dependabot
PRs #40 through #46 individually after green checks. Updated #46 against
master for [combined CI](https://github.com/driftywinds/odot/actions/runs/50723607319).
Analysis, 933 tests and Android build passed. The live pull skipped without
credentials. The merged tree matched CI. No Dependabot PRs remained open.

As requested, shipped one full [release](https://github.com/driftywinds/odot/actions/runs/50724427048)
from 2a6fedd with diagnostics off. Verified all four APKs and the Play bundle
against SHA256SUMS, published the dependency notes and confirmed GitHub
returned [v1.9.15](https://github.com/driftywinds/odot/releases/tag/v1.9.15)
as Latest stable.

## 2026-12-21 — Odot 1.9.14 stable

After device confirmation on dev3 and approval to promote, bumped only
pubspec.yaml at 79b3c2c. The app code matches dev3. [Release run 50722118298](https://github.com/driftywinds/odot/actions/runs/50722118298)
completed with diagnostics off. Verified the tag, downloaded all four APKs
and the AAB, and matched each SHA-256 against the published manifest.
Published and read back the notes covering changes since 1.9.13. Promoted
[v1.9.14](https://github.com/driftywinds/odot/releases/tag/v1.9.14) and
confirmed the GitHub Latest endpoint returned the published stable release.

## 2026-12-21 — Task swipe Undo placement

Anchor completion, reopening and tomorrow Undo messages above bottom
navigation. Test placement and action handling with the real add menu and
the floating snackbar theme, then verify in PR CI.

[PR #58](https://github.com/driftywinds/odot/pull/58) merged at 377bdf5.
[CI](https://github.com/driftywinds/odot/actions/runs/50719553005) passed
analysis, 933 tests and Android build. The live pull skipped without credentials.
[Release](https://github.com/driftywinds/odot/actions/runs/50720314593)
published [v1.9.14-dev3](https://github.com/driftywinds/odot/releases/tag/v1.9.14-dev3).
Verified the tag, notes, prerelease flag and downloaded ARM64 APK checksum.
Device testing remains open.

## 2026-12-21 — Instant task completion

Move the row on tap, serialize local writes and keep widget and reminder
refresh off the interaction path. Test rapid reversals, stale reads and
failed writes. Verify with PR CI before merging.

Merged [#57](https://github.com/driftywinds/odot/pull/57) at ad59143.
List and sheet checks now update before storage. The existing write listener
handles background refresh in the app. The standalone sheet releases input
before draining writes. [CI](https://github.com/driftywinds/odot/actions/runs/50716888528)
passed analysis, 932 tests and the Android build. The live pull skipped
without credentials. Verified the merged tree against fe9063a. Device timing
remains unverified. Published [v1.9.14-dev2](https://github.com/driftywinds/odot/releases/tag/v1.9.14-dev2)
from 8955a3c via [Release](https://github.com/driftywinds/odot/actions/runs/50717910468).
Verified the downloaded ARM64 APK against SHA256SUMS, the testing notes,
tag and prerelease flag. Latest stays at v1.9.13.

## 2026-12-21 — OpenTodo 1.25.1 compatibility fixes

Build from Odot 1.9.13 at e03a38c. Lead owns integration and release decision.
Start with encryption coverage and workspace-limited tokens. Independent
branches cover project lists and filters, parser parity, and rich notes.
Follow with reminder preferences and creator attribution. Preserve defaults
and avoid unsupported writes on older servers. Each change gets regression
tests, local formatting, review and GitHub CI. No live account changes.
Ask about a dev build after merging.

Merged in order after both GitHub jobs passed. Each PR was squash-merged
after review. The individual fixes and regression tests are in its commits.

- #52 · 11604fe · [account CI](https://github.com/driftywinds/odot/actions/runs/50711311146).
  Cover three more encrypted fields and reject limited tokens before adoption.
  Avoid a blind rewrite of previously migrated data.
- #53 · 857290a · [notes CI](https://github.com/driftywinds/odot/actions/runs/50711465045).
  Preserve embedded links and section targets when editing nearby text.
- #56 · 124e14b · [task CI](https://github.com/driftywinds/odot/actions/runs/50712459439).
  Preserve Android channel overrides and limit creator writes to creation
  on supported accounts.
- #54 · e57c178 · [quick entry CI](https://github.com/driftywinds/odot/actions/runs/50712629942).
  Parse time ranges and Simplified Chinese with mixed-script title tests.
- #55 · d710734 · [combined CI](https://github.com/driftywinds/odot/actions/runs/50713470728).
  Honor project and Inbox display preferences, collapse archived sections,
  and support named filters with version and stale-data checks. Document
  limitations in [IMPACT](docs/IMPACT.md#current-status).

Combined run passed analysis, 928 tests and Android build. The real-server
pull test skipped because CI lacks the server and token. No device or live
account verification.

After approval, dispatched [Release run 50714703591](https://github.com/driftywinds/odot/actions/runs/50714703591)
at 1279a89 with the dev version supplied by workflow input. Published
[v1.9.14-dev1](https://github.com/driftywinds/odot/releases/tag/v1.9.14-dev1)
with testing notes and diagnostics. Verified the tag, downloaded ARM64 APK
against SHA256SUMS, prerelease flag and unchanged Latest v1.9.13.

## 2026-12-21 07:12 — OpenTodo 1.23.1 through 1.25.1

Review Odot 1.9.13 against the published server releases and intervening
tags. Update the running impact record, README, sign-in guide and roadmap.
Docs only. No app change, server operation or release.

- [x] Compare tagged OpenAPI operations, sync schema, content table, client
  minimum, migrations and parser changes against v1.23.0 and Odot sources.
- [x] Record the unchanged core sync contract, workspace token limitation,
  missing encryption coverage and task display differences.
- [x] Verify 18 links, formatting and diff whitespace. Both PR jobs passed.

**Result.** [PR #51](https://github.com/driftywinds/odot/pull/51) merged at
434728d. [CI](https://github.com/driftywinds/odot/actions/runs/50709443838)
passed analysis, non-integration tests and Android build. Read back the
merged docs. Of 55 upstream named content fields, three are absent in Odot.
The support assessment is based on source comparison without a live sync.

## 2026-12-20 19:08 — Odot v1.9.13

The maintainer tested rapid widget entry in dev2 and confirmed it works
well. Release the tested Android changes with diagnostics off. Only the
work log changed between dev2 and the version bump.

- [x] Compare dev2 to master and bump the package to 1.9.13+13.
- [x] Build the full Android release and verify notes, assets and checksums.
- [x] Promote to Latest with explicit maintainer approval.

**Result.** [Odot v1.9.13](https://github.com/driftywinds/odot/releases/tag/v1.9.13)
is the latest stable GitHub release. The published notes cover rapid widget
entry, recurrence, statistics, sync, accessibility and choosing an APK.
The Play bundle is attached to GitHub. No store rollout was requested.

**Validation.** [Release 50632375433](https://github.com/driftywinds/odot/actions/runs/50632375433)
ran from annotated tag v1.9.13 at 70a80a9. Signing setup, non-integration
tests and builds succeeded. Downloaded all four APKs and the AAB, matched
each against SHA256SUMS and GitHub digests, then verified the final notes,
six assets, public page, cleared prerelease flag and Latest designation.

## 2026-12-20 18:53 — Odot v1.9.13-dev2

Publish the widget follow-up for testing on an existing Android launcher
widget. Keep the stable release unchanged and use the diagnostics-enabled
ARM64 dev workflow.

- [x] Dispatch [Release 50630766328](https://github.com/driftywinds/odot/actions/runs/50630766328)
  and confirm master at 9d0a1e7 includes PR #50.
- [x] Verify signing, tests, release notes, tag, prerelease flag and APK hash.

**Result.** [Odot v1.9.13-dev2](https://github.com/driftywinds/odot/releases/tag/v1.9.13-dev2)
published as a prerelease. The notes cover repeat entry, draft retry and
the device test sequence. Stable remains v1.9.12.

**Validation.** Signing configuration, tests and build succeeded. Confirmed
the tag at 9d0a1e7, read back the notes and checked the release page. The
downloaded APK matched SHA256SUMS and the GitHub asset digest. Launcher
timing and the reported flash still require device verification.

## 2026-12-20 — Rapid widget entry after dev1

The device recording shows repeated plus touches after saving around 3.2 s
and a blank sheet around 8.3 s. The user reports a flash of the prior text.
Dev1 isolated launches but left the old activity alive for up to five seconds.
The timing suggests a connection without proving which layer delayed taps.

**Result.** [PR #50](https://github.com/driftywinds/odot/pull/50) merged at
b80215a. Remove the window after the local write while retaining only its
refresh engine, version the widget intent and accept input while the replica
opens. The widget sheet skips animations. A pending save blocks pickers so
they cannot intercept dismissal. A failed replica open leaves the draft
available for retry.

**Validation.** The initial analysis flagged two constructor style issues.
After correcting them, [CI](https://github.com/driftywinds/odot/actions/runs/50630061322)
passed formatting, analysis, tests and the Android build. The Flutter test
checks dismissal before release, a fresh editable field during delayed refresh
and startup, and one write per submitted draft. The Android launch check
inspects source. Neither check reproduces the launcher or measures tap latency.
Repeat the recorded sequence on a device with an existing widget and check
that both tasks appear once and reminders still fire. Dev2 approved for testing.

## 2026-12-20 18:26 — Odot v1.9.13-dev1

Build the merged fixes for Android device testing. The dev tag supplies
the build name and enables diagnostics for the ARM64 APK. Keep the stable
version unchanged. Prioritize rapid widget entry in the testing notes.

- [x] Dispatch [Release 50627967540](https://github.com/driftywinds/odot/actions/runs/50627967540)
  from master at 6f8d851 and review the changes since v1.9.12.
- [x] Verify the build, release notes, prerelease flag and checksum.

**Result.** [Odot v1.9.13-dev1](https://github.com/driftywinds/odot/releases/tag/v1.9.13-dev1)
is a prerelease. The notes cover quick entry, recurring tasks, sync and
accessibility, omitting internal documentation changes. Stable stays v1.9.12.

**Validation.** The release tests and ARM64 build passed. Verified the tag
at 6f8d851, read back the edited notes, checked the release page and matched
the downloaded APK against SHA256SUMS and GitHub's asset digest.

## 2026-12-20 — Android audit and fixes

Lead owns integration and verification. Review 1.9.12+12 at 84a111e,
record findings in docs/audit-2026-12-20.md before code edits, then isolate
widget launches, flush composer edits and guard drawer ownership. Separate
branches cover sync, recurrence, statistics and accessibility. Each item
gets a regression check and a reversible commit. Verify formatting locally,
then PR analysis, tests and Android CI. Release pending user decision.

**Outcome.** All 12 findings have individual fix commits and regression
coverage in the PRs. Squash merges landed one at a time after both
analyze-and-test and android-build passed on each PR.

- [#47](https://github.com/driftywinds/odot/pull/47) · 159dc26 ·
  [CI](https://github.com/driftywinds/odot/actions/runs/50626715034).
  Separate Android tasks isolate rapid plus launches. Done parses the current
  input and a previous drawer cannot close the next during refresh.
- [#49](https://github.com/driftywinds/odot/pull/49) · 340330e ·
  [CI](https://github.com/driftywinds/odot/actions/runs/50626983750).
  Sync cleanup covers setup failures. Skips no longer inflate statistics
  or bridge streaks. Calendar shifts use civil days. Undo preserves earlier
  records and moves linked dates back with the occurrence.
- [#48](https://github.com/driftywinds/odot/pull/48) · d32d4aa ·
  [CI](https://github.com/driftywinds/odot/actions/runs/50627200024).
  Hidden actions leave keyboard traversal, chip removal is named and
  focusable, and calendar dates announce workload. The first run caught a
  redundant semantics handle. The rerun passed using the test framework's
  managed handle.

Local checks covered formatting and diff whitespace. CI ran per PR and
excluded integration tests. Device launcher timing, TalkBack, a DST-zone
runtime and live-server behaviour remain unverified. Defensive controls
were reviewed statically. No version bump or release.

## 2026-12-17 15:20 — Impact of OpenTodo v1.22.2 and v1.23.0

**Goal:** Check the new OpenTodo versions against Odot, update the target and
supported range, and record whether any compatibility work is needed.

**Decisions / findings from primary sources:**
- **v1.22.2 — published 16 December 2026.** API surface stays at 336 paths /
  483 operations; `docs/openapi.json`, `docs/sync.md`, `docs/api.md`,
  `docs/quick-add.md`, `docs/build-a-client.md`, `docs/stability.md`,
  `internal/sync/ops.go`, `internal/e2ee/contentfields.go` and the migration
  directory are byte-identical to v1.22.1. The server change is the web app
  banner carrying `?complete`; the rest is upstream client/CLI UI. No Odot
  change.
- **v1.23.0 — tagged 17 December 2026; GitHub release not published at check
  time.** Same 336 paths / 483 operations and byte-identical protocol,
  quick-add, sync schema, E2EE table and migration files. Changes are the
  Calma phone/tablet redesign and Luce/Notte default themes in upstream
  clients. No Odot change.
- Move Odot's target to **v1.23.0**; keep supported servers **v1.5.0 through
  v1.23.0**. `MinClientVersion` stays 1 and the latest server migration stays
  `0085`; nothing is required from Odot's replica, E2EE or UI code. v1.22.2 is
  the latest published GitHub Release; v1.23.0 is tagged with its release page
  still pending.
- Update the "Odot build" note to reflect that the v1.21.1/v1.22.1 follow-ups
  shipped in v1.9.11.

**Workflow:** branch → update `docs/IMPACT.md` and README target/range → verify
Markdown links → PR → CI → merge → work log.

**Trajectory:**
- [x] Record v1.22.2 and v1.23.0 in `docs/IMPACT.md`
- [x] Update the target in `docs/IMPACT.md` and `README.md`
- [x] Verify links, open PR, wait for CI, merge
- [x] Finish the work log with the proof

**Observed:**
- Independent read-only verification confirmed the same result: OpenAPI
  operation/schema sets are unchanged across all three tags, `internal/httpapi`
  and `internal/web` are identical from v1.22.2 to v1.23.0, and no used route
  changed contract.
- No new Odot client gap is opened; the upstream changes are UI/theme, CLI,
  Apple-platform and benchmark-fixture work already outside Odot's scope.

**Result:** merged as `1bdd5d1` (PR #39). `docs/IMPACT.md` records v1.22.2 and
v1.23.0 with no Odot change required; Odot's target moves to v1.23.0 and the
README target lines move with it.

**Validation:** primary-source git/API checks passed; local Markdown-link check
passed; CI PR #39 run `50022357193` green (`analyze-and-test` and
`android-build`). Documentation only.

**Release:** none — documentation only; no version bump or release dispatch.

## 2026-12-17 11:25 — Document OpenTodo features Odot will never support

**Goal:** Add one authoritative page listing the OpenTodo product areas Odot
will never ship, put it in the README docs table beside the impact history, and
state the task-first boundary that decides what stays out.

**Decisions:**
- **The boundary is the product, not the protocol.** Odot is a local-first
  tasks/todos app. Tasks — with workspaces, projects, sections and labels as
  their organisation — are the product; notes remain a secondary surface.
  OpenTodo product areas outside that boundary are permanently out of scope, no
  matter what their data already syncs.
- **Primitive sharing is supported; advanced collaboration is not.** Checked
  against the app: workspaces, shared projects with owner/admin/editor/viewer
  roles, invitations, public links, task pages, shared-project activity and
  per-task history are present. Assignment is only read for personal-view
  filtering (`assignee_id`, `today_assignees`); there is no assignee picker,
  assignee row, Assigned-to-me view, assignment notification or take-turns
  rotation. Comments, mention threads and presence have no UI.
- **Assignment is a scope choice, not a protocol wall.** `assignee_id` is an
  ordinary synced task field the server validates against project membership
  and role, and project members are already available to the app. A minimal
  assignee picker would therefore be a modest UI/sync change. The full upstream
  workflow — notifications, Assigned-to-me, quick-add assignment, take-turns —
  is the larger, unplanned product.
- The page is a product boundary, not a parity report: it points to
  `docs/parity-report.md` for code status and `docs/IMPACT.md` for upstream
  compatibility. Task-first roadmap work (for example Open Loops) stays governed
  by `ROADMAP.md` and is not cancelled by this page.

**Workflow:** branch → `docs/out-of-scope.md` → README docs-table row and a
consistent "Not planned" label → link from the roadmap/impact docs → format and
link checks → PR → merge → work log.

**Trajectory:**
- [x] Write the out-of-scope page with the supported/shared boundary and the
      never-planned OpenTodo areas
- [x] Add the README row below OpenTodo impact and align the README "Not yet"
      line
- [x] Link the page from the roadmap and impact-gaps sections
- [x] Run checks, open PR, wait for CI, review and merge
- [x] Finish the work log

**Observed:**
- The page treats task-first roadmap items (for example Open Loops) as inside the
  task boundary; it does not cancel them. Only OpenTodo product areas outside
  tasks/organisation/notes, plus advanced collaboration and advanced note
  surfaces, are declared never.
- Assignment was assessed against the current collaboration state, not assumed
  impossible: `assignee_id` already syncs, personal views already filter on it,
  and project members are available to the app.

**Result:** merged as `f809eb0` (PR #38). `docs/out-of-scope.md` is the standing
scope page; the README docs table lists it directly below OpenTodo impact, and
the README features line now says "Not planned" with the link.

**Validation:** local Markdown link check over the changed docs passed; CI PR
#38 run `49988525664` passed (`analyze-and-test` and `android-build`). No Dart
or Kotlin behaviour changed.

**Release:** none — documentation only; no version bump or release dispatch.

## 2026-12-17 10:15 — v1.9.12 tagged and released

**Goal:** Cut the next patch release after `v1.9.11`, carrying the quick-add
window release fix.

**Decisions:**
- **Next patch is `v1.9.12`.** `pubspec.yaml` moves to `1.9.12+12`; the tag
  supplies the version the workflow builds with.
- **Full release path.** The tag has no `-dev`, so the workflow built the
  universal and per-ABI APKs plus the Play bundle.
- **Prerelease flag left on.** `docs/releasing.md` makes promotion a separate,
  explicit decision; this request was to cut the release, not to mark it
  public/latest.
- **No iOS IPA dispatched.** `release-ios.yml` is `workflow_dispatch` only and
  was not requested.
- Notes rewritten from the generated PR list to the one user-facing widget fix.

**Workflow:** bump → commit → annotated tag → push `master` then the tag →
Release workflow on the tag → rewrite notes → record here.

**Trajectory:**
- [x] Bump `pubspec.yaml` to `1.9.12+12` and commit.
- [x] Tag `v1.9.12` and push `master` and the tag.
- [x] Watch Release run `49976558508`: tests green, full build green, six assets.
- [x] Rewrite and read back the release notes.
- [x] Verify assets, checksum list and the prerelease flag.

**Observed:**
- Release workflow run `49976558508` built from `b3db152`; test step succeeded.
- `SHA256SUMS` lists the universal, armeabi-v7a, arm64-v8a and x86_64 APKs and
  the `.aab` (five digests).
- The release body was read back after the PATCH; title stayed `Odot v1.9.12`,
  `prerelease=true` and `draft=false`.

**Result:** `v1.9.12` ships the quick-add window release fix from PR #37.

**Validation:** release run `49976558508` green; six assets present (four APKs,
the AAB and `SHA256SUMS`); checksum list read back; notes read back.

**Release:** https://github.com/driftywinds/odot/releases/tag/v1.9.12 — prerelease
flag still on, promotion left to the maintainer.

## 2026-12-17 09:50 — Widget arrow blocked after quick add

**Goal:** Make the widget's top-right open-app arrow respond immediately after
a task is created with the widget's "+" popup.

**Decisions:**
- **Cause: the QuickAdd window stays on top after its sheet closes.** The
  composer sheet pops after saving, but `QuickAddActivity` is transparent and
  still focusable while Dart awaits the widget push and reminder re-arm. Every
  launcher touch, including the arrow's `odot://upcoming` pending intent, lands
  on that empty window until `closeQuickAdd` runs. `TaskSheetActivity` already
  solves the same problem with a `release` step; the quick-add popup never had
  one.
- **Mirror the proven TaskSheet release protocol.** Add `release` to
  `QuickAddActivity`: make the window non-touchable and transparent, move it
  behind home, and keep a watchdog to finish it if Dart never closes it. Dart
  calls release as soon as the composer returns a created task, before the
  widget push and reminder re-arm; saves still complete in the popup isolate.
- No widget snapshot, database or server-contract change.

**Workflow:** branch → native/Dart change → format and analyze → PR →
`analyze-and-test` → review → squash-merge → work log.

**Trajectory:**
- [x] Add `release` to `QuickAddActivity` and its Dart bridge
- [x] Release the popup before the post-save widget/reminder work
- [x] Format, analyze, open PR and wait for CI
- [x] Review, merge and finish the work log

**Observed:**
- PR #37 CI run `49974707876`: `analyze-and-test` green (format, analyze,
  881 tests passed / 1 skipped), `android-build` green.
- The repository has no Android instrumentation test for Activity focus or the
  transparent-window transition; the new code mirrors the `TaskSheetActivity`
  release protocol that was validated on a device in v1.8.11. The on-device
  gesture is the remaining manual check.
- The quick-add watchdog is 5 s rather than TaskSheet's 2 s: the window is
  already out of the way, and the longer bound lets a slow reminder re-arm
  finish before the activity is removed.

**Result:** merged as `9db20fb` (PR #37). After a task is created from the
widget's "+", `QuickAddActivity` immediately becomes non-touchable, transparent
and moves behind home; the widget's open-app arrow can be tapped while the
widget push and reminder re-arm finish in the popup isolate.

**Validation:** local `dart analyze lib test` clean; local `dart format
--output=none --set-exit-if-changed lib test tool` clean; CI PR #37
`analyze-and-test` green (881 passed / 1 skipped) and `android-build` green. No
native UI test seam exists; on-device focus/tap-through check not run (no device
or ADB).

**Release:** shipped in `v1.9.12` — see the v1.9.12 entry above.

## 2026-12-17 09:38 — v1.9.11 tagged and released

**Goal:** Cut the next patch semantic release after `v1.9.10`, carrying the
OpenTodo v1.21.1/v1.22.1 follow-ups and the widget/app instant-sync fix.

**Decisions:**
- **Next patch is `v1.9.11`.** `pubspec.yaml` moves to `1.9.11+11`; the tag
  supplies the version the workflow builds with.
- **Full release path, not a dev build.** The tag has no `-dev`, so the workflow
  built the universal and per-ABI APKs plus the Play bundle.
- **Prerelease flag left on.** `docs/releasing.md` makes promotion a separate,
  explicit decision; the user asked for the release, not for it to go
  public/latest.
- **No iOS IPA dispatched.** `release-ios.yml` is `workflow_dispatch` only and
  was not requested.
- Notes were rewritten from the generated PR list into user-facing sections:
  recurring tasks, start time, reminders, home-screen widget, encryption and
  compatibility notes.

**Workflow:** bump → commit → annotated tag → push `master` then the tag →
Release workflow on the tag → rewrite notes → record here.

**Trajectory:**
- [x] Bump `pubspec.yaml` to `1.9.11+11` and commit.
- [x] Tag `v1.9.11` and push `master` and the tag.
- [x] Watch Release run `49972086402`: tests green, full build green, six assets.
- [x] Rewrite and read back the release notes.
- [x] Verify assets, checksum list and the prerelease flag.

**Observed:**
- Release workflow run `49972086402` built from `96d0a98`; test step succeeded.
- `SHA256SUMS` lists the universal, armeabi-v7a, arm64-v8a and x86_64 APKs and
  the `.aab` (five digests).
- The release body was read back after the PATCH; the generated PR list was
  replaced, the title stayed `Odot v1.9.11`, `prerelease=true` and `draft=false`.

**Result:** `v1.9.11` ships the E2EE content alignment, the new recurrence
forms, reopened subtasks on repeat, start time, repeating reminders and the
widget/app instant-sync fix.

**Validation:** release run `49972086402` green; six assets present
(four APKs, the AAB and `SHA256SUMS`); checksum list read back; notes read back.

**Release:** https://github.com/driftywinds/odot/releases/tag/v1.9.11 — prerelease
flag still on, promotion left to the maintainer.

## 2026-12-17 08:40 — Instant sync between the app and the home widget

**Goal:** Make a task added or edited on the home-screen widget appear in the main
app as soon as the app is next shown, and a task added in the app appear on the
widget at once, without waiting for a sync.

**Decisions:**
- **Cache invalidation through a replica epoch.** The app, the widget popups and
  the background isolates are separate Flutter engines, and on Android they share
  one sqflite single-instance connection, so `PRAGMA data_version` cannot see
  their writes. Every field write now bumps a `meta` epoch in the same
  transaction, and `OdotDb.entities` clears its Dart entity cache when the epoch
  it reads changes. Rejected disabling the cache: it is what keeps large
  accounts fast.
- **One batched native snapshot write.** `HomeWidget.saveWidgetData` commits
  SharedPreferences once per key and every project snapshot is written on every
  change; that was the delay. A new `com.dw.odot/widget` channel writes every
  snapshot in one commit and calls the widget renderer directly, with no
  broadcast. Background isolates that have no channel keep the existing
  `home_widget` path as a fallback.
- No schema, wire or server-contract change.

**Workflow:** branch → regression tests → format → PR → `analyze-and-test` →
review → squash-merge → work log.

**Trajectory:**
- [x] Add cross-engine entity-cache invalidation with a regression test
- [x] Add the batched widget snapshot channel and register it in the Flutter
      activities
- [x] Add a widget-push test and run the formatter
- [x] Open the PR, wait for CI, review and merge
- [x] Finish the work log with the proof

**Observed:**
- The main app's entity cache was the stale side of the widget → app delay: the
  popups and background isolates write through the same native sqflite
  connection, so neither the Dart revision nor `PRAGMA data_version` could tell
  the main app's cache about the write. The epoch row made every engine's cache
  notice at its next read; the existing resume reload then shows the task.
- The app → widget delay was the per-snapshot `HomeWidget.saveWidgetData`
  commits plus the broadcast redraw; one native batch replaces both.
- Tests added: `entity_cache_test.dart` ("a write through another replica
  instance reaches a warm cache") and `widget_push_test.dart` ("a widget push
  writes every snapshot in one native call").

**Result:** Merged as `bac5476` (PR #36). The app and widget now share task
changes through the replica epoch and one batched widget snapshot push; quick
add refreshes the widget before re-arming reminders.

**Validation:** local `dart format --output=none --set-exit-if-changed lib test
tool` clean; local `dart analyze lib test` clean. CI PR #36: `analyze-and-test`
green (format, analyze, 881 tests passed / 1 skipped, including both new
tests); `android-build` green.

**Release:** shipped in `v1.9.11` — see the v1.9.11 entry above.

## 2026-12-16 21:25 — Odot follow-ups from OpenTodo 1.21.1 / 1.22.1

**Goal:** Close the approved Odot-side items from the v1.21.1 and v1.22.1 impact
report — E2EE content alignment, the new recurrence grammar and quick-add
phrases, reopening subtasks on a repeating task, start time with the quick-add
`start` keyword, and repeating reminders — without localization or custom fields.

**Decisions:**
- **Five PRs, three dev releases.** dev7 = E2EE + recurrence grammar + reopen
  subtasks; dev8 = start time + quick-add `start`; dev9 = repeating reminders, so
  each surface can be tested on its own.
- **E2EE mirrors the server's generated table.** The table is copied from
  `internal/e2ee/contentfields.go` at v1.22.1, including the entity names the old
  list got wrong (`field`, `form`, `place`, `frame`, `user_prefs`) and the
  object-valued content fields (`task.origin`, `task.location`, `task.requester`,
  `place.geo`, `form.fields`) that encrypt as JSON. Rejected just adding
  `default_value` to the old `custom_field` row: the table had drifted in names
  and fields. A test pins the whole table so the next upstream field cannot be
  forgotten; `E2eeScope` treats a form as project-scoped.
- **Recurrence:** port the multi-day-of-month and every-N-months-on-an-ordinal-
  weekday forms from upstream `web/src/lib/recurrence.ts` with shared vectors.
- **Start time:** wall-minute deferral (upstream's `startClock`), clear
  `start_time` when `start` is cleared or parked in Someday, keep it on a date
  move, and port `startOnWords` for quick add. Occurrence records do not copy
  `start_time`, matching upstream's `recordFields`.
- **Repeating reminders:** derived firings from `repeat_minutes`, bounded local
  chain (Odot has no server push), editor option.
- **Existing encrypted accounts** are a known limit of this alignment: fields
  that were plaintext on the server before are sealed on their next edit, not
  retroactively; a catch-up rewrite can be added if needed.
- Localization and custom fields stay out of scope.

**Workflow:** each slice on its own branch → PR → `analyze-and-test` gate →
squash-merge → work-log update; a dev release after each approved group; release
notes rewritten per release; IMPACT gaps list updated when the items land.

**Trajectory:**
- [x] E2EE content-table alignment + test; PR #30 (`915aab5`); merged.
- [x] Recurrence grammar (multi-monthday, N-months-on-weekday) + vectors; PR; merged.
- [x] Reopen subtasks on repeat (completion + toggle); PR; merged.
- [x] dev7 release (`v1.9.11-dev7`) + notes; arm64-only APK + SHA256SUMS, the
      slim `-dev` build path proven.
- [x] Start time + quick-add `start`; PR #33; merged.
- [x] dev8 release (`v1.9.11-dev8`) + notes; arm64-only APK + SHA256SUMS.
- [x] Repeating reminders; PR #34; merged.
- [x] dev9 release (`v1.9.11-dev9`) + notes; arm64-only APK + SHA256SUMS.
- [x] IMPACT current-status, follow-up record and gaps list updated; PR #35;
      merged.

**Observed:**
- The content table had also been wrong on entity names (`custom_field`,
  `preferences`, `saved_location`, `calendar_frame`) and object-valued fields
  were never sealed by `seal` (non-String skipped); the alignment test is
  `test/e2ee_fields_test.dart`.
- `web/src/lib/recurrence.vectors.json` (v1.22.1) passes entry for entry on
  parse (137), next (121), first (26) and compatible (15); `preview`,
  `deadline` and `latest` sections are skipped because Odot has no matching API.
- Reopening subtasks follows the web's `completeTask`/`planReopenSubtasks`:
  only completion reopens (a skipped occurrence does not), and a descendant
  with its own rule or one in the Trash is left alone; un-ticking a series in
  Odot does not re-complete the reopened subtasks.
- Start time follows upstream `views.ts`/`startClock`: `isDeferred`/`isStarted`
  read a module wall-minute clock (`lib/src/data/start_clock.dart`) and the home
  screen rebuilds when a tick crosses a timed start; `Repo.setStart` clears
  `start_time` with the date or Someday and keeps it across date moves; records
  omit it, as upstream `recordFields` does. Quick add gains `startOnWords` in
  all seven languages; the 10 v1.21/v1.22 start vectors were added to the shared
  fixture (316 cases) and all pass. Composer cards show `Starts <date> [time]`.
- The task sheet's start menu now carries Start time rows (add/change/clear)
  and the start chip shows the time. `task_sheet_test`'s 50 ms series read can
  miss under concurrent load (failed once in a targeted multi-file run, passed
  alone and in the full suite).
- Repeating reminders are a bounded local chain, not upstream's server push +
  watcher: each fire is derived from the current occurrence's reminder time
  (`due` plus the offset; a snooze restarts it), armed ahead within the 14-day
  window and the 400-notification budget (60 on iOS) with occurrence reminders
  placed first, and stopped by completion or deletion because re-arm drops the
  task. Each repeat fire has its own alarm id but keeps the occurrence's
  `taskId|day` payload, so Complete/Snooze act on the same occurrence; a
  dismissal also cancels the other shade notifications for that occurrence.
  The editor offers Off and every 15/30 minutes, hour, 2, 4 hours, keeping a
  stored value outside that list as its own row. The reminder-choices sheet now
  scrolls (it overflowed a short test screen once a repeat row was added).
- Upstream `repeatReminder.ts` also contains missed-occurrence repeats and
  absolute/location reminder kinds; neither is ported: Odot manages one
  relative reminder per task and has no absolute reminder editor.

**Validation:**
- Slice 1: format clean, `flutter analyze` clean, `flutter test --exclude-tags
  integration` 843 passed / 1 skipped.
- Slice 2: format clean, `flutter analyze` clean, full suite 847 passed / 1
  skipped (new `test/rule_vectors_test.dart` + shared vectors fixture).
- Slice 3: format clean, `flutter analyze` clean, full suite 852 passed / 1
  skipped (3 completion tests + 2 repeat-sheet widget tests).
- Slice 4: format clean, `flutter analyze` clean, full suite 866 passed / 1
  skipped (10 start vectors, `test/start_time_test.dart`, composer start-card
  test).
- Slice 5: format clean, `flutter analyze` clean, full suite 879 passed / 1
  skipped (8 planner chain tests, 3 sheet tests, reminder-entity and label
  cases).
- Dev9 release run succeeded from `f049418` (PR #34 only since dev8); the
  `v1.9.11-dev9` tag's assets and rewritten notes were read back.

**Release:** `v1.9.11-dev7` at
https://github.com/driftywinds/odot/releases/tag/v1.9.11-dev7 and
`v1.9.11-dev8` at
https://github.com/driftywinds/odot/releases/tag/v1.9.11-dev8 and
`v1.9.11-dev9` at
https://github.com/driftywinds/odot/releases/tag/v1.9.11-dev9 — all three
rewritten and read back with `isPrerelease` still true and only
`odot-<tag>-arm64-v8a.apk` + `SHA256SUMS` (the slim `-dev` path). None promoted
to latest; `v1.9.10` stays the latest full release.

## 2026-12-16 17:10 — Impact of OpenTodo 1.21.1 and 1.22.1

**Goal:** Check the two new OpenTodo releases (13-14 and 16 December) against the
tags, say what each changes for Odot, and record OpenTodo **v1.22.1** as the
target.

**Decisions:**
- **Diff the tags, not the notes.** `docs/openapi.json`, `docs/sync.md`,
  `docs/recurrence.md`, `docs/api.md`, `docs/build-a-client.md`,
  `internal/sync/{ops,kinds,kindnames,entitychecks,status,recurring}.go`,
  migrations and `internal/httpapi/workspaces.go` were diffed between v1.20.0 and
  v1.22.1; Odot's side was checked by running its recurrence parser on the new
  rules and reading the content table, health probe, view rules and completion
  path. Summarising the release notes alone would have missed both the E2EE
  entity-name mismatch and the parse failure.
- **No sync compatibility break, no Odot release.** Wire protocol and
  `MinClientVersion` are unchanged; the releases only add fields, one REST
  operation per version, and two additive side-table migrations (`0084`, `0085`).
- **Four findings recorded, not fixed here** (report/research lane):
  1. Odot's E2EE content table names the entity `custom_field`; the op schema is
     `field`, and 1.21.1 adds the content field `default_value`. Enabling
     encryption through Odot leaves custom-field `name`/`options`/`default_value`
     plaintext on the server.
  2. Odot's rule parser cannot read `every 1st, 15th`-style rules or
     `every 6 months on the last weekday`; ticking such a task in Odot completes
     the whole series (the documented old-client fallback in `docs/recurrence.md`).
  3. The sign-in screen shows `v?` against a 1.21.1+ server because
     unauthenticated `/api/v1/health` no longer carries the version; post-login
     reads are unaffected.
  4. `start_time`, `reopen_subtasks` and `repeat_minutes` are ignored by Odot's
     views, completion path and reminder scheduler; app-link attachments are fine
     (Odot shares the URL text).
- **The OpenAPI "required: email, role, userId"** on the workspace member add is
  a generation artefact: the handler takes email or userId (`workspaces.go`), so
  Odot's email-only call still works.
- **Feature gaps update:** add Custom fields, Start time, Repeating reminders,
  Reopening subtasks, the two recurrence rule forms, Calendars/feeds, Czech and
  Swedish catalogues, and the post-1.5.0 quick-add words (`start`, `in 20 min`,
  `remind me at due time`).

**Workflow:** research lane (no code) → `docs/IMPACT.md` sections for 1.22.1 and
1.21.1, header, compatibility note and gaps; README target updated; work log
prepended → branch → PR → `analyze-and-test` gate → squash-merge. No release
dispatched.

**Trajectory:**
- [x] Fetch tags v1.21.1, v1.22.0, v1.22.1 and read both published release notes.
- [x] Diff OpenAPI (336 paths / 483 operations at 1.22.1, from 334 / 480) and the
      sync/op schema additions (six fields, two new kinds, one preference).
- [x] Verify migrations `0084_calendar_subscription_workspaces` and
      `0085_calendar_feed_without_habits`, and `MinClientVersion = 1`.
- [x] Check Odot: rule parser (two forms fail), E2EE entity key (`custom_field` vs
      `field`), pre-signin version (`serverVersionLabel('') == '?'`), view rules,
      recurring completion, reminder scheduler, link attachments, API call list.
- [x] Write the 1.22.1 and 1.21.1 sections and update target, supported range,
      gaps and README.

**Observed:**
- Odot's `e2ee/fields.dart` has used the key `custom_field` since before these
  releases while the server's sync entity has been `field` since v1.5.0 — a
  pre-existing gap surfaced by 1.21.1's `default_value`.
- Odot's `parseRule` rejects `every 1st, 15th` with `unexpected ","`,
  `every 10th and 25th` with `unexpected "and"`, and
  `every 6 months on the last weekday` / `every 3 months on the 2nd tuesday`
  with `unexpected "on"`; `every last sunday of march` and `every 2nd tuesday`
  still pass.
- The OpenAPI schema's `required` list for `POST /api/v1/workspaces/{id}/members`
  includes `userId`; the handler only requires one of email or userId.

**Validation:** tag diffs and source reads above; recurrence parser run with
`dart run` (Flutter 3.50.3 toolchain). No app code changed, so no tests were run
beyond CI's format/analyze gate on the PR.

**Result:** `docs/IMPACT.md` records both releases, target v1.22.1, supported
v1.5.0–v1.22.x, migrations 0084/0085 and the follow-ups; README target updated.

**Release:** none dispatched — no Odot build changes. Follow-up work items are
listed in the final answer.

## 2026-12-14 09:10 — A dispatch-only, sideloadable iOS IPA (experimental)

**Goal:** Produce a sideloadable Odot IPA from CI, on demand and versioned the
same way Android is, without ever putting the Android production line at risk and
without pretending Apple platforms are supported.

**Decisions:**
- **Separate workflow, `workflow_dispatch` only.** `.github/workflows/release-ios.yml`
  never listens to a `v*` tag, so tagging still starts exactly one release run.
  `release.yml` and `ci.yml` are untouched: no Android job, cache, secret or
  trigger changed. Proven by the diff touching only new files plus docs.
- **Sideloading, not distribution — so there are no Apple credentials.** iOS is
  ad-hoc signed (`codesign --sign -`): Flutter builds with `--no-codesign`, every
  nested framework gets a coherent signature, and the sideloader (Sideloadly,
  AltStore, SideStore, Feather, ESign) replaces it with the user's own Apple ID
  certificate at install time. No certificate, provisioning profile, team id or
  App Store Connect key exists in the repo or in secrets.
- **`CFBundleShortVersionString` drops the `-dev` suffix.** Apple accepts only
  three integers, so `1.9.9-dev6` is built as `1.9.9` while `ODOT_BUILD` keeps the
  full tag — diagnostics and About still show what was dispatched. `CFBundleVersion`
  is the workflow's `run_number`, so it increases on every upload.
- **The built `Info.plist` is read back and asserted** against the dispatched
  version and the run number, so a silent fallback to `pubspec.yaml` cannot ship.
- **A Podfile is committed.** Flutter exits with "Podfile missing" when a plugin
  needs CocoaPods and none exists. Here Flutter 3.50 handles eleven plugins over
  Swift Package Manager and `flutter_js` (podspec only) over CocoaPods, so the
  standard template Podfile is required for the mixed build. Verified against
  `packages/flutter_tools/lib/src/macos/cocoapods.dart` and `podhelper.rb` in the
  local 3.50.3 SDK.
- **`-dev` keeps its meaning.** Diagnostics turn on automatically, exactly as on
  Android; there is no ABI split to skip because iOS ships one arm64 IPA.
- **Docs say unsupported out loud.** `docs/ios-experimental.md` (build, sideload
  steps, known gaps), a section in `docs/releasing.md`, a README install line and
  a rule in `AGENTS.md` so a future agent does not "fix" iOS on its own.

**Workflow:** read the Android release path and the iOS project → confirm what a
sideloaded build needs → write the workflow, Podfile and docs → parse the YAML and
prove the version mapping locally → first dispatch is the real proof.

**Trajectory:**
- [x] Audit the iOS project: bundle id `com.dw.otda`, min iOS 15.0, no
      entitlements, no app group, no widget extension, no Podfile, iOS native code
      never compiled.
- [x] Confirm 11 of 12 plugins ship `Package.swift` and `flutter_js` does not, so
      the build is SPM plus one CocoaPod.
- [x] Write `.github/workflows/release-ios.yml`, `ios/Podfile` and the docs.
- [x] Parse all three workflows with the SDK's `yaml` package: `release-ios.yml`
      has `on: workflow_dispatch` only, one job, fourteen steps.
- [x] Drive the version mapping over real tags (table below).
- [x] Dispatch from `master` (run
      [49207305468](https://github.com/driftywinds/odot/actions/runs/49207305468),
      first attempt, `version=v1.9.10`): green in six minutes, 14/14 steps.
- [ ] Sideload the IPA on a device and record the result.

**Version mapping proof** (the same regexes the step uses, run over the repo's
real tag shapes):

| Input | version | `CFBundleShortVersionString` | diagnostics |
| --- | --- | --- | --- |
| `v1.9.10` | `1.9.10` | `1.9.10` | off |
| `1.9.9-dev6` | `1.9.9-dev6` | `1.9.9` | on |
| `v1.9.6-dev.2` | `1.9.6-dev.2` | `1.9.6` | on |
| `v1.9` | rejected | — | — |
| `1.2.3.4` | rejected | — | — |
| `junk` | rejected | — | — |

**Validation:** YAML parses (Dart `yaml` 3.1.4 against the 3.50.3 SDK's package
set); every `uses:` in the new workflow reuses the pinned SHA already in
`release.yml`; version mapping exercised as above.

**Dispatch proof** (run `49207305468`, first attempt, green in 6m):
- `flutter build ios --release --no-codesign` took 1m52s and did the mixed build:
  Flutter warned "The following plugins do not support Swift Package Manager for
  ios: flutter_js", then `Running pod install... 999ms`.
- The packaged IPA contains `Frameworks/flutter_js.framework/flutter_js` and its
  `flutter_assets/packages/flutter_js` assets, so the JS runtime is present
  rather than skipped by the SPM/CocoaPods split.
- `CFBundleIdentifier=com.dw.otda CFBundleShortVersionString=1.9.10
  CFBundleVersion=1` — the assertion step passed on the built `Info.plist`.
- `codesign --verify --deep --strict` reported "valid on disk" and "satisfies its
  Designated Requirement"; `_CodeSignature/CodeResources` is present for
  `Runner.app` and each framework.
- Release `v1.9.10` now carries `odot-1.9.10-ios.ipa` (13,100,319 bytes,
  `sha256:5044dc1e…`) and `SHA256SUMS-ios` (86 bytes). All six Android assets are
  intact, the handwritten release body survived the update and the prerelease flag
  is still on.

**Not yet proved:** that the IPA installs and runs on a device — the next step is
a sideload with Sideloadly, AltStore or SideStore. The two known runtime gaps are
recorded in `docs/ios-experimental.md`: no `UNUserNotificationCenter.delegate`, and
no App Group or widget extension for `home_widget`.

**Result:** a manual `Release iOS (experimental)` workflow that appends
`odot-<version>-ios.ipa` and `SHA256SUMS-ios` to the same `v<version>` release the
Android run creates. No secrets, no Apple account, no App Store, no change to the
Android path. Landed on `master` in `e9a988c` (fast-forward, no merge commit, no
version bump: this adds a build path, not user-visible app behaviour).

## 2026-12-13 20:40 — v1.9.10 tagged and released

**Goal:** Ship the composer work (cards, rail, cross, ISO dates) and the
duplicate-project fix as a normal release, with the refreshed README recording.

**Decisions:**
- **One release commit plus a tag.** `21ca5cc` refreshes `assets/parser.gif` and
  bumps `pubspec.yaml` to `1.9.10+10`; the tag `v1.9.10` supplies the version the
  workflow builds with, so nothing else needs touching.
- **Do not clear the prerelease flag.** `docs/releasing.md` makes promotion a
  separate, explicit decision; the user tagged the version but did not ask for it
  to go latest.
- **No dev build for this one**: the tag has no `-dev`, so the workflow took the
  full path, which also exercises the non-dev branch of the artifact change.

**Workflow:** commit → tag → push `master` then the tag → workflow on the tag →
rewrite notes → record here.

**Trajectory:**
- [x] Verify the new GIF: 720x400, 275 frames, first and last frames decode, and
  GitHub serves it as `image/gif` at the expected 3,859,365 bytes.
- [x] Bump the package version to `1.9.10+10`.
- [x] Commit, tag `v1.9.10`, push.
- [x] Watch run `49124620621`: full build, six assets.
- [x] Rewrite the notes from the commit list to the user-facing form.

**Validation:** release assets: universal, armeabi-v7a, arm64-v8a, x86_64 APKs,
the Play bundle and `SHA256SUMS`; body read back after the edit; `isPrerelease`
left true. README image checked at the raw URL, so the embed resolves.

**Result:** `v1.9.10` carries the composer rail, the card vocabulary, the cross,
ISO dates and the entity-cache fix.

**Release:** https://github.com/driftywinds/odot/releases/tag/v1.9.10 — prerelease
flag still on, promotion left to the maintainer. The arm64-only dev path is not
yet exercised; the next `-dev` tag will prove it.

## 2026-12-13 20:15 — Dev releases build one APK

**Goal:** A `-dev` tag is a build for the maintainer's own phone. Stop paying for
the universal APK, three extra ABIs and the Play bundle on every one of them.

**Decisions:**
- **`-dev` in the version selects the slim path.** The version resolver reports
  `dev=true|false`; the APK build, AAB build, AAB upload and AAB release step are
  gated on it. Rejected a separate workflow: one path keeps the signing, tests and
  notes handling identical.
- **Dev ships `arm64-v8a` only**, built with `--split-per-abi
  --target-platform android-arm64`, plus its `SHA256SUMS`.
- **Every other release is untouched**: universal APK, four ABIs, Play bundle.
- **Publishing globs the APKs** (`odot-<version>-*.apk`) and tolerates a missing
  `SHA256SUMS` (`fail_on_unmatched_files: false`), because a full release writes
  its sums after the AAB and attaches them with it, while a dev release writes
  them before publishing.

**Workflow:** branch → PR #28 → `analyze-and-test` gate → squash-merge. No release
dispatched: the change only proves itself on the next `-dev` build.

**Trajectory:**
- [x] Add the `dev` output to the version step.
- [x] Gate the full APK build, the AAB build, upload and release steps.
- [x] Add the arm64-only dev build and its checksums.
- [x] Glob the publish and artifact paths; tolerate the absent full-release sums.
- [x] Validate the YAML with `package:yaml`: 19 steps, five conditions as intended.
- [x] Document the rule in `docs/releasing.md`.
- [x] PR #28 merged (`136874b`).

**Validation:** workflow parsed successfully; `analyze-and-test` passed in 2m08s
on run `49122869108`. **Not yet proven by a dispatch** — the next `-dev` release
is the first arm64-only one and its asset list will confirm it.

**Result:** From the next dev tag, one APK and one checksum.

**Release:** none dispatched for this change; `v1.9.9-dev6` remains the build under
test.

## 2026-12-13 19:35 — Duplicate projects: the cache, not the data (dev6)

**Goal:** The same project still showed two or three times in the picker, the
sidebar and the workspaces list. Find the real cause and fix it.

**Decisions:**
- **The debug copy settled it in one line.** `rows: 6, distinct names: 2` with the
  *same two ids* listed three times each: storage was correct and the read was
  returning each entity three times. So it was a read/render bug one layer below
  the screens, not two rows and not the server — the hypothesis #22 could not
  confirm without the dump.
- **Cause: `OdotDb.entities()` let every overlapping reader populate the cache.**
  `putIfAbsent` then `if (all.isEmpty) { query; all.addAll(...) }` is not atomic
  across an `await`: home's parallel `_load()` reads all saw the empty list, all
  queried, and all appended the same entities. Three readers, three copies, and
  the "fixed itself later" was any write invalidating the cache.
- **Fix: one in-flight load per entity.** Readers await the pending query instead
  of starting their own; the loader owns the cache write; a result is cached only
  if `_entityRevision` did not move while it ran, so a write during a read cannot
  be papered over with stale rows.
- **Keep the #26 per-name dedupe** as a backstop for copies genuinely arriving
  from elsewhere. It was hiding this bug, not causing it.

**Workflow:** diagnosis from the user's dev5 log → failing regression test →
fix → full suite → PR #27 → gate (`analyze-and-test` only) → squash-merge →
`v1.9.9-dev6` → notes.

**Trajectory:**
- [x] Read the project-rows dump: same ids, three times.
- [x] Write `test/entity_cache_test.dart`; it failed with the row twice.
- [x] Share in-flight loads; guard the cache write on the revision.
- [x] Test passes; full suite 835 green.
- [x] PR #27 merged; `v1.9.9-dev6`.

**Validation:** Flutter 3.50.3: format clean, `flutter analyze` clean,
`flutter test --exclude-tags integration` 835 passed / 1 skipped. Before the fix
the new test failed with `p1` twice; after it, one. PR gate `analyze-and-test`
passed in 2m09s on run `49117746778`; the APK job was not waited on.

**Observed:** `rows` versus `distinct names` in the debug copy is what separated
"stored twice" from "rendered twice" — worth keeping in every future report. No
data cleanup is needed: nothing was duplicated in storage.

**Result:** One project id, read once, drawn once, in every surface.

**Release:** `v1.9.9-dev6` (prerelease) from `db0059a`, notes rewritten;
`v1.9.9-dev5` superseded.

## 2026-12-13 19:10 — Duplicate project rows: prevent, hide, and make the next one provable (dev5)

**Goal:** The same project appeared three times in the composer's picker and in the
workspaces list. Show one, stop making more, and leave evidence that names the
cause if it returns.

**Decisions:**
- **Not the server, not the display.** Both surfaces read the same repo calls and
  group `fields` rows by `entity_id`, so an identical name twice means two ids; a
  rendering fault could not move the "6 projects" header. Ruled out a second
  writer: creation has one path, one uuid per call, and the sync push/pull never
  remaps ids.
- **Prevent: create is idempotent per (workspace, folded name).** A second create
  returns the existing row instead of leaving a copy. Chosen over a guard in the
  dialog because the dialog is not the only way a create can be reached.
- **Hide: one row per (workspace, name) on read.** Live beats tombstoned, then the
  oldest wins, so the id the rest of the app already references stays visible.
  Rejected deleting the extra rows: the maintainer ruled out destructive repair
  before the cause is known.
- **Same name in another workspace stays a separate project** — dedupe is per
  workspace, not global.
- **Evidence in the debug copy.** The Settings report now ends with a raw project
  row dump (`rows`, `distinct names`, id/name/workspace/timestamps, pending ops),
  so the next sighting says whether it is a stored row or a drawing accident.

**Workflow:** map #19 → diagnosis (#22) → fix (#23) → PR #26 → gate
(`analyze-and-test` only) → squash-merge → `v1.9.9-dev5` → notes → map closed.

**Trajectory:**
- [x] Trace every project write and read path; rule out server, writer and display.
- [x] Make `createProject` idempotent per workspace and folded name.
- [x] Dedupe `projects()` / `allProjects()`; keep the oldest live row.
- [x] Add `Repo.debugProjectRows()` and append it to the Settings copy.
- [x] Eight tests in `test/project_dedupe_test.dart`.
- [x] PR #26; gate green; squash-merge; `v1.9.9-dev5`.
- [x] Close #22, #23 and the map.

**Validation:** Flutter 3.50.3: format clean, `flutter analyze` clean,
`flutter test --exclude-tags integration` 833 passed / 1 skipped. PR gate
`analyze-and-test` passed in 2m01s on run `49115720431`; the APK job was
deliberately not waited on, per the new `AGENTS.md` rule.

**Observed:** the in-memory test replica is shared across tests (`:memory:` is a
path and sqflite keeps one instance per path), which made the first dedupe runs
fail on cross-test data; the tests now close the DB in teardown.

**Result:** One row per project name in every surface, no new copies from
creation, and a one-line answer in the debug copy if it ever happens again.

**Release:** `v1.9.9-dev5` (prerelease) from `f689e6a`, notes rewritten;
`v1.9.9-dev4` superseded.

## 2026-12-13 18:55 — Rail revision: the picker rides in it (dev4)

**Goal:** Follow-up from testing dev3: pinning the project picker outside the rail
felt wrong — it took a fixed slice of the row and shrank the cards.

**Decisions:**
- **The picker leads the rail and scrolls with it.** One row, one movement, cards
  get the full width. Rejected keeping it pinned: the destination control is the
  first card to hand, not a separate column.
- **The picker is always present**, `Inbox` before anything parses, so the rail
  never starts empty and the project is reachable without typing `#`.
- **Unchanged:** `#project` still sets that card and draws none of its own; the
  edge mask, the follow-until-touched reveal and the cross all stand.
- **PR gating changed in `AGENTS.md`:** a PR waits on `analyze-and-test` only.
  `android-build` runs in parallel and its failure surfaces on its own; blocking
  every review on a multi-minute APK build wasted the turn.

**Workflow:** branch → PR #25 → `analyze-and-test` → squash-merge → `v1.9.9-dev4`
→ notes rewritten → stop for assent; duplicate-row work moves to dev5.

**Trajectory:**
- [x] Move the picker into the rail as its first item.
- [x] Test that it is the rail's first card before anything parses.
- [x] PR #25 merged (`87eea44`).
- [x] `AGENTS.md`: PR gate is `analyze-and-test`, recorded in `026fafe`.

**Validation:** Flutter 3.50.3: format clean, `flutter analyze` clean,
`flutter test --exclude-tags integration` 825 passed / 1 skipped. CI run
`49113383898` green; the rail was rendered to confirm the picker and cards move
together and the mask still reads.

**Result:** The composer is one rail; dev4 carries it.

**Release:** `v1.9.9-dev4` (prerelease) from `87eea44`, notes rewritten;
`v1.9.9-dev3` superseded. Duplicate-project diagnosis (#22) and fix (#23) are next
as dev5+.

## 2026-12-13 17:35 — Composer chip rail, and the duplicate-project effort charted

**Goal:** Stop the quick-add composer growing a row per two parsed phrases — the
input walked up the screen until the keyboard had no room — and chart the
duplicate-project bug as its own effort.

**Decisions:**
- **Picker fixed, cards in one rail.** The project picker answers "where does this
  land", so it never scrolls away; the cards scroll beside it in a constant 40 px
  row. Rejected a single rail containing the picker: the destination control would
  disappear exactly when the line is busiest.
- **`#project` sets the picker instead of drawing a card.** The card repeated what
  the picker already said. An unmatched `#name` keeps its muted card, because
  otherwise the line silently drops a project the person typed.
- **The rail only follows cards while untouched.** Once a drag happens the
  position is the person's; removal never moves it. Rejected always-follow, which
  yanks the rail back while someone is reading an earlier card.
- **A `ShaderMask` fades the ends, and it always stays in the tree.** Toggling it
  reparented the scroll view, recreated its position at 0 and cancelled the reveal
  animation; the identity gradient keeps the element tree stable. This was a real
  regression the tests caught.
- **Duplicate project rows are charted, not guessed.** Ruled out the server (the
  maintainer's account holds one of each) and the display path (both surfaces read
  the same repo call, which groups by `entity_id`, so a repeated name means two
  ids). Diagnosis waits on an in-app debug log captured from a clean start.

**Workflow:** wayfinder map #19 → decision ticket #20 (closed with the answers) →
build ticket #21 (claimed, shipped) → PR #24 → CI → squash-merge → `v1.9.9-dev3`
→ stop for the maintainer's assent.

**Trajectory:**
- [x] Chart the map and its four tickets, wired as sub-issues with blocking.
- [x] Resolve the rail decision ticket.
- [x] Build the fixed picker + scrolling rail with edge mask and reveal rules.
- [x] Merge the project chip into the picker.
- [x] Widget tests: merged project, rail exists, follows new cards, respects a
  person's scroll.
- [x] PR #24, CI green, squash-merged.
- [x] Release `v1.9.9-dev3` and rewrite its notes.
- [ ] Duplicate-project diagnosis (#22) — waiting on the maintainer's debug log.

**Validation:** Flutter 3.50.3: format clean, `flutter analyze` clean,
`flutter test --exclude-tags integration` 824 passed / 1 skipped. CI run
`49106787172`: `analyze-and-test` 2m05s, `android-build` 5m26s. The rail was
rendered from the real widget to check the mask and reveal before merging.

**Result:** The composer holds one row. `#project` no longer duplicates the
picker. Map #19 tracks the rest; #22/#23 are the duplicate-row work.

**Release:** `v1.9.9-dev3` (prerelease) from `dd6c59e`, notes rewritten to the
user-facing form; `v1.9.9-dev2` superseded.

## 2026-12-13 16:45 — Card cross, ISO dates, and two dev builds

**Goal:** Deliver the two cards' follow-ups — a cross that un-reads a phrase
without deleting it, and one date format across typed and picked values — and
give the tester a build for each stage.

**Decisions:**
- **The cross un-parses, it does not delete.** It calls the parser's existing
  `dismissChip`: the words stay in the line, the phrase turns plain and falls back
  into the title. Rejected deleting the text: a mis-tap would silently rewrite the
  sentence, and it needs its own caret handling.
- **The cross is the `ValueChip` one**, `Icons.close_rounded` at 17 px in the
  card's colour — the same control the manual chips already use. Rejected a typed
  `✕` glyph, which the user called out as looking hand-rolled.
- **Spans are re-anchored before the parse.** A card tapped inside the 180 ms
  debounce still dismisses the characters it was drawn from, via
  `rebaseDismissed` on both the card's spans and the standing dismissal list.
- **ISO on both sources.** `2026-12-14` whether typed or picked. The friendly form
  (`Wed, Dec 14`) was rejected: two formats for the same field became visible once
  both cards looked alike.
- **Dev builds carry the version.** The workflow takes `version` and builds with
  `--build-name`, so `pubspec.yaml` stays at `1.9.9+9` and no unrelated version
  commit is made for a prerelease.

**Workflow:** parser dismissal API → bridge spans → composer card → widget and
unit tests → PR → CI → merge → dispatch the dev release → rewrite its notes.

**Trajectory:**
- [x] Carry spans on `ParsedChip`; add `dismissSpans` beside `dismissChip`.
- [x] Wire the card cross to dismissal with re-anchoring before the parse.
- [x] Show the resolved ISO date on both the parsed and the picked date card.
- [x] Tests: cross removes the card and leaves the text; picked date matches ISO;
  a dismissed span drops its card but stays in the title.
- [x] PR #18, CI green, squash-merged.
- [x] `v1.9.9-dev1` published from `52e95b5` (the card change alone).
- [x] Rewrite the dev1 notes from the commit list to the user-facing form.
- [x] `v1.9.9-dev2` published from `79c7223` (card change + cross + ISO).

**Validation:** Flutter 3.50.3: `dart format` clean, `flutter analyze` clean,
`flutter test --exclude-tags integration` 820 passed / 1 skipped. CI run
`49100126711`: `analyze-and-test` 2m02s, `android-build` 5m01s, both green. The
cross was rendered from the real widget and inspected at 2× before the merge
(throwaway harness, deleted). Release run `49099532367` (dev1) succeeded;
`49100782294` (dev2) dispatched.

**Result:** PR #18 in `79c7223`. `v1.9.9-dev1` and `v1.9.9-dev2` are prereleases
for testing; the stable release decision is still open.

**Release:** `v1.9.9-dev1` — notes rewritten after the build, assets verified
(4 APKs, AAB, `SHA256SUMS`, keystore-signed, prerelease):
https://github.com/driftywinds/odot/releases/tag/v1.9.9-dev1.
`v1.9.9-dev2` — same six assets, same prerelease flag, notes rewritten:
https://github.com/driftywinds/odot/releases/tag/v1.9.9-dev2. Both bodies were
read back after the edit; neither was promoted to latest.

## 2026-12-13 16:20 — Composer cards say what each phrase was understood as

**Goal:** In the quick-add composer — the in-app sheet and the home-screen
widget popup, which run the same `NewTaskSheet` — make every parsed phrase card
show its attribute: the icon of the matching composer control, and the colour the
phrase already has in the typed line.

**Decisions:**
- **One card per attribute.** The `due` chip owns a date span and a time span, so
  `parseLine` now emits a date card and a time card, in the order the words were
  typed. Rejected a single card coloured by the date: it cannot be blue as a date
  and amber as a time, and the date would lose the time's amber.
- **One vocabulary for icons and colours** (`ui/parse_style.dart`): the six icons
  the bar already uses (event, schedule, timelapse, repeat, flag, account_tree)
  and a familiar app mark for the kinds with no button. Rejected keeping the
  sparkle as a fallback: the sparkle is the ambiguity being removed.
- **Cards are `ValueChip`s**, not Material `Chip`s: 40 px, radius 12, 17 px icon,
  12 % wash — one geometry with the Inbox and the manual chips beside them.
  Read-only, no cross: the parser's `dismissChip` bookkeeping stays unwired.
- **The colour adapts, the hue does not.** Each base hue keeps its channel ratio
  and moves only its value, in 2 % steps, until the label clears WCAG AA (4.5:1)
  against its own wash on the sheet surface. Rejected the fixed hexes: amber, lime
  and cyan measured ~2–3:1 on the light sheet. Rejected a second per-theme palette:
  two tables drift.
- **Manual picks share the pair.** A date chosen from the calendar button now
  looks exactly like a typed `tomorrow`, which is the uniformity the change is for.
- **Priority cards use the kind's orange, not `priorityColor`.** The card has to
  match the orange `p1` in the line; the icon bar keeps its red/amber/blue levels,
  where the colour encodes the level rather than the kind.

**Workflow:** parser → bridge → sheet, then widget and unit tests, then CI through
a pull request before merging.

**Trajectory:**
- [x] Carry the chip kind to the composer (`ParsedLine.chips` → `List<ParsedChip>`).
- [x] Split the `due` chip into date and time cards in typed order.
- [x] Add `parseKindIcon` and the contrast-adapting `parseKindColor`.
- [x] Draw parsed, unmatched and manual chips as `ValueChip`s with their own pair.
- [x] Add `parse_style_test.dart` and `quickadd_bridge_test.dart`; extend the
  composer widget test.
- [x] Update the chips and highlighting sections of `docs/quick-add-parser.md`.
- [x] PR #17, CI green, squash-merged.

**Validation:** Flutter 3.50.3 locally: `dart format --output=none
--set-exit-if-changed lib test tool` clean, `flutter analyze` no issues,
`flutter test --exclude-tags integration` 817 passed / 1 skipped. CI run
`49098538335` then passed `analyze-and-test` (1m55s) and `android-build` (5m42s).
Both themes were rendered to PNGs from a throwaway widget test and inspected
before the PR; that harness was deleted.

**Result:** Shipped in `8834ead` (PR #17). Every composer card now carries its
attribute's icon and the line's colour, in both the app and the widget popup.

**Follow-up:** a ✕ on a parsed card that calls `dismissChip` — text stays,
interpretation drops. Done in the 16:45 entry below.

**Release:** not started — a user-visible UI change, so a version bump is the
user's call rather than an automatic one.

## 2026-12-13 14:10 — Agent skills setup: issue tracker, triage labels, domain docs

**Goal:** Give the engineering skills a per-repo configuration: where issues
live, which label strings carry the five triage roles, and where the domain
glossary and ADRs belong.

**Decisions:**
- **GitHub Issues, not local markdown.** The remote is `driftywinds/odot`, PRs
  and releases already live there, and Issues is enabled. Local `.scratch/`
  files were rejected as a second, invisible tracker. PRs-as-a-triage-surface
  stays off, matching the template default.
- **Default triage label vocabulary.** The five role names are used as the label
  strings. The repo already had `wontfix`; `needs-triage`, `needs-info`,
  `ready-for-agent` and `ready-for-human` were created.
- **Single-context domain docs.** `lib/src/*` holds layers (api, data, e2ee,
  ui), not bounded contexts, so the repo gets one root `GLOSSARY.md` and
  `docs/adr/`, not a `GLOSSARY-MAP.md`.
- **`AGENTS.md`, not `CLAUDE.md`.** Neither existed; the user chose the
  tool-neutral name. The file now also carries the agent workflow (roles, loop,
  stages, lanes, handoff contract, rules, definition of done).
- **`gh` installed, not just documented.** The GitHub CLI was absent from this
  machine, so the tracker could not be driven at all. Installed 2.106.0 via
  scoop and authenticated from the existing Windows Credential Manager token.

**Workflow:**
- Explore the repo for existing tracker, glossary, ADR and agent-guide files.
- Write `AGENTS.md` plus `docs/agents/{issue-tracker,triage-labels,domain}.md`.
- Create the missing labels through `gh label create`.

**Trajectory:**
- [x] Explore remotes, docs, `.scratch/`, agent guides and installed skills.
- [x] Confirm the tracker, label vocabulary and agent-guide file with the user.
- [x] Install and authenticate `gh`; verify `gh repo view` from this directory.
- [x] Write `AGENTS.md` and the three `docs/agents/*.md` files.
- [x] Add the user's agent workflow section to `AGENTS.md`.
- [x] Create the four missing triage labels.
- [x] Commit directly to `master` — the user's explicit call, and the change is
  documentation and configuration only, so no build can be affected.

**Validation:** `gh repo view` prints `driftywinds/odot`; `gh label list` shows
all five role labels plus the pre-existing `wontfix`; `AGENTS.md` and
`docs/agents/*.md` were read back after writing. No code, test or build path
changed, so no CI run applies.

**Result:** Skills configuration is in place; the tracker is reachable.

**Release:** none — configuration only, no user-visible behaviour changed. One
commit on `master`; no version bump, no workflow dispatch.

## 2026-12-13 11:20 — v1.20 note fields: E2EE scope, anchor, and the shelf

**Goal:** Close the three client gaps from the v1.20.0 impact pass before any of
the new note features are relied on: note comments/attachments in the E2EE
resolver, the missing `comment.anchor` content field, and shelved notes showing
in the Notes list.

**Decisions:**
- **Fix the resolver, not the feature.** A note comment or note attachment now
  follows its `note_id` to the note's project when `task_id` is empty, then
  falls back to personal. `time_entry` keeps its task-only rule. This is the
  correctness fix: without it, sealing could rewrite content that must stay
  plaintext in a shared project.
- **`anchor` is E2EE completeness only.** Odot has no comment UI and this does
  not add one. The comment entity is already stored (the replica applies every
  op) and `body` is already in the content map; adding `anchor` means enabling
  encryption through Odot does not leave a note comment's quoted passage in
  plaintext. Rejected removing `comment.body` as "comments are out of scope":
  that would weaken encryption for data the server already holds.
- **Hide shelved notes only in the list.** `Repo.notes()` skips a non-null
  `shelved_at`; `note(id)` still opens one, matching upstream search. Rejected
  filtering in every caller: the list is the one place that means "the page".
- **Tests at the resolver and model boundary, not a new widget test.** The bugs
  were in pure scope/field logic and a repository predicate, so the tests need
  no device and run in the normal suite.

**Trajectory:**
- [x] Resolve `note_id` for comments and attachments in `E2eeScope.personal`.
- [x] Add `comment.anchor` to the E2EE content map with a comment explaining it
  is not a comment feature.
- [x] Filter `shelved_at` in `Repo.notes()` while keeping `note(id)` open.
- [x] Add `e2ee_scope_test.dart` and `notes_shelf_test.dart`.
- [x] Run format, analyze and tests through a pull request.
- [x] Squash-merge to `master`.

**Validation:** CI run `49073457574` passed format, analyze, the full test suite
and the Android build. The new tests cover the shared/personal note resolver,
the content map and the shelved-note list predicate. Release run `49078901840`
then passed its test step and built all six assets.

**Release:** [Odot v1.9.9](https://github.com/driftywinds/odot/releases/tag/v1.9.9),
tag on `5cf0aa1`, rebuilt as a prerelease with the release notes rewritten from
the commit list to the three user-facing fixes (shared-note scope, sealed
comment anchors, shelved notes). Universal APK SHA-256
`8673aa7112320d0f6c40b96962d531c469317235e3e09844c706d252ba90f12e`.

---

## 2026-12-13 11:03 — OpenTodo 1.20.0 impact: compatible, three client gaps

**Goal:** Check what the latest OpenTodo server releases (v1.19.0 and v1.20.0)
mean for Odot, write the finding into `docs/IMPACT.md`, and bring the README
target up to date.

**Decisions:**
- **Target moves to v1.20.0, support stays v1.5.0–v1.20.x.** The server is
  additive and `MinClientVersion` is still 1, so no Odot release is needed to
  keep syncing. Dropping older servers would be a separate policy decision, and
  the 1.x promise makes it unnecessary.
- **No client release.** The only compatibility work is optional correctness for
  v1.20's new note features; existing task, project, sharing and E2EE flows are
  untouched.
- **Three follow-ups ranked by risk rather than visibility.** First the E2EE
  scope hole for note comments/attachments (it can seal content that must stay
  plaintext in a shared project), then `comment.anchor` in the content map (a
  personal note's anchor would stay plaintext when encryption is enabled through
  Odot), then hiding shelved notes in the Notes list. Rejected treating these as
  required for compatibility: the data still syncs and is preserved; they are
  feature-correctness gaps.
- **v1.19.0 gets no separate section.** It was tagged but never published (a
  failed check) and its changes are in v1.20.0; the impact entry says so rather
  than inventing a release history.

**Observed:**
- API: **334 paths / 480 operations**, up one path and two operations; only
  `PUT`/`DELETE /api/v1/notes/{id}/presence` is new, nothing removed.
- Sync: same `/sync` request and response, `MinClientVersion` 1. Additive
  `comment.note_id`, `comment.anchor` (content), `comment.resolved_at`,
  `note.shelved_at`, the personal `resurface` entity and
  `user_prefs.notes_per_day`; a new in-memory `presence` live event.
- **Doc gap upstream:** `note.shelved_at` is in `internal/sync/ops.go` and the
  generated fixture but missing from the v1.20.0 `docs/sync.md` field table. It
  was verified against the schema fixture and OpenAPI rather than assumed.
- No migration; one startup `lateColumns` entry adds
  `task_pages.include_comments` automatically.
- The demo server already runs v1.20.0 and answered the sync read-back, which
  matches the tag diff.

**Trajectory:**
- [x] Fetch v1.19.0/v1.20.0 tags and diff the API, sync, recurrence and
  stability docs.
- [x] Diff the op schema fixture and the operations Odot calls.
- [x] Trace the three client-facing gaps to Odot code.
- [x] Write the v1.20.0 entry and update the target in `docs/IMPACT.md` and the
  README.
- [x] Record `otd` = OpenTodo server and the findings in `PRIVATE_AGENTS.md`.
- [x] Open the docs PR and merge on the user's instruction.
- [ ] (Deferred) rerun the full CI on the docs head.

**Validation:** Structural comparison against the tags, not the release notes:
OpenAPI paths/operations, component schemas, `docs/sync.md`, `docs/recurrence.md`
and `docs/stability.md`; `internal/sync/ops.go` and its schema fixture for the
op schema; the live v1.20.0 demo server for the API and account. Format is clean.
CI was not awaited on the user's instruction; this is a docs-only change and no
other file was touched.

**Release:** none — documentation only. PR #15, squash-merged as `4460af0`.

---

## 2026-12-13 10:45 — README polish, demo data refresh, and a Tailor assessment

**Goal:** Make the README follow the usual open-source shape (badges, features,
install, privacy, licence), refresh the demo account's dates so future
screenshots are not months stale, and decide whether Tailor is worth adopting
here. Also keep machine and demo-account notes out of Git in a private, ignored
file.

**Decisions:**
- **README — shorter and easier to scan.** Grouped the feature list under bold
  lead-ins, folded the status bullets into one line, added a compact "Design"
  section that names the patterns and links
  [architecture](docs/architecture.md) and
  [data model and sync](docs/data-model-and-sync.md) instead of explaining them,
  and moved the notices into the licence section. Rejected adding a contents
  list, a development section and long design prose: `docs/testing.md` and the
  other guides already own that material, and the README is a front door, not a
  manual.
- **Stale version fixed.** The install section said the target was v1.16.0 while
  the status line and `docs/IMPACT.md` say v1.18.0. Both now say v1.18.0.
- **Origin Tech badge** added under the store badges, linking to the listing
  (`https://origintech.live/products/odot`), as asked.
- **Demo data — one global shift, not per-task edits.** The sample dataset was
  authored around **2026-11-28** (the date in the current screenshots) and today
  is **2026-12-13**, so every `due.date` moved **+15 days**. That preserves every
  relative offset (overdue stays two days overdue, tomorrow stays tomorrow,
  "Morning run" stays at 06:30) with one rule that is easy to re-run. Rejected
  setting each task from "today": it would flatten the designed case mix that the
  screenshots exist to show.
- **Completion stamps refreshed too.** The three completed tasks had
  `completed_at` on 2026-11-28, which would leave "Done today" empty. They were
  re-stamped earlier today (UTC), preserving their order and staying in the past.
  This is a demo account; the alternative — leaving the section empty — makes the
  Today screenshot worse, and reopening/completing through the UI was not
  possible here.
- **Phone screenshots still untouched.** Retaking the four in-app screenshots
  needs a running Flutter build and a device; this environment has neither (and
  no ADB by instruction). The data is now correct for the next capture.
- **Widget screenshot replaced.** The old `assets/readme/widget.webp` still said
  "OTDA" and carried November dates. The new capture is cropped to the card and
  masked to its rounded corners with transparency, so no wallpaper or box edge
  shows; the caption and alt text now name the sections it actually renders
  (Today, Overdue, Tomorrow, This week).
- **Hero image replaced.** The new `assets/readme/hero.png` (2560×1280) carries
  the Odot wordmark, the in-app screens and the widget, and its alt text now
  describes that. The phone captures inside it are still the November set; only
  the widget pane shows the refreshed dates, so a later re-composite is the
  clean follow-up.
- **Tailor — not adopted.** It is a Go CLI for Go/Rust/Python/Shell/JS project
  scaffolding, with no Dart or Flutter support. Its value is generic community
  files plus repository settings; this repo already has bespoke CI, release
  workflow and docs. Default `alter` would add generic CONTRIBUTING, SECURITY,
  SUPPORT and CODE_OF_CONDUCT files (all four with `alteration: always`, so
  local edits are overwritten on every run), add Nix/just dev files, and create
  an active `Tailor` ruleset requiring a review plus CodeQL setup. The app
  itself is unaffected either way. Verdict and narrower alternatives are in the
  task report.
- **Private operating notes.** `PRIVATE_AGENTS.md` (gitignored) records the demo
  account, server version, the exact date-refresh rule, the no-local-build rules,
  token retrieval, the `ci.yml` trigger trap and the Tailor findings. It is
  deliberately untracked; the public repo only gets this work log.

**Trajectory:**
- [x] Inspect README, IMPACT, architecture, CI and demo data.
- [x] Write and ignore `PRIVATE_AGENTS.md`.
- [x] Shift demo due dates and completion stamps; verify by read-back.
- [x] Rewrite README shorter: grouped features, compact design note with links,
      docs table and the badge.
- [x] Check local links.
- [x] Replace the widget capture with a rounded, transparent crop and update its
      caption and alt text.
- [x] Take the new hero image and update its alt text.
- [x] Research Tailor against this repo.
- [x] Run the format check and CI through a pull request (PR #14).
- [x] Squash-merge to `master`.

**Validation:** Demo read-back: 21 due dates moved, 3 completion stamps moved;
2 overdue, 5 open due today (plus the completed dentist task), 3 done today; the
daily "Morning run" series reports a current occurrence on 2026-12-13 and
projected ones afterwards. `widget.webp` is a 1247×2092 crop of the card with an
alpha mask on the rounded corners, and `hero.png` is 2560×1280; README local
links resolve; the format check is clean. CI run `49070210769` passed format,
analyze, tests and the Android build on the final README and widget; the last
delta was the binary hero image only.

**Release:** none — documentation and demo data only. PR #14, squash-merged as
`6b171b1`.

---

## 2026-12-12 08:52 — v1.9.8: dependabot, and a gap in my own checks

**Goal:** Clear the open dependabot pull requests and cut a release with the
dependency updates.

**Found:** exactly one open dependabot PR (#13, `material_ui` 1.12.0 → 1.13.0);
the other ten (actions/checkout 7, upload-artifact 7, cache 6, setup-java 6,
action-gh-release 3, flutter-action, cupertino_icons 2.0.0, file_picker,
flutter_local_notifications, and the 1.12.0 material_ui bump) were merged earlier.

**Why #13 was red, and a correction to my own record.** Its `ci.yml` run failed on
`flutter analyze`, with three issues that were **ours**, not the bump's: two
directive-ordering problems from my import insertions in
`reminder_sheet_app.dart` and `test/font_variations_test.dart`, plus a `dart:ui`
import that 1.13.0 makes redundant. That means the "CI green" I claimed for
v1.9.6 and v1.9.7 was `release.yml` green — format, tests, Android build — and
**not** `analyze`, because `ci.yml` runs only on pull requests and on `main`,
never on `master` pushes or on a release dispatch. The lint debt had been
invisible for two releases.

**Fix:**
- Master: import ordering and the duplicate `material_ui` import.
- The PR branch: merged master into it and dropped the `dart:ui` import that
  1.13.0 makes unnecessary (the test keeps its own, since its `material_ui`
  import is a `show` list). CI on the branch then passed, and #13 merged as
  `4c82d85`; branch deleted.

**Result:** [Odot v1.9.8](https://github.com/driftywinds/odot/releases/tag/v1.9.8),
six assets, notes stating plainly that this is a rebuild on a new widget layer.
Universal APK SHA-256
`44bdefeb2b38501227e9d9abc6f9f03a5263ab0c42adcbd2e0eb901dc5101288`.

**Follow-up worth doing:** make `ci.yml` run on `master` pushes too (it says
`main`, which does not exist here), so analyze runs for direct pushes and release
commits instead of only for pull requests.

---

## 2026-12-09 08:05 — v1.9.7: why roundness looked broken

**Goal:** From a screen recording: the roundness slider moved the 30 px sample
and nothing else, in the preview and in the app.

**Investigation (not a wiring bug).** Measured the font rather than guessing:
`fontTools` to pin the axes and rasterise (Pillow/FreeType), then compared pixels.

- `ROND` has deltas on **487 of 1023 glyphs**; only `0`, `O` and `o` have none.
- Across the whole 0–100 range outlines move at most **0.08 em**: about 1 px at
  14 px, 2.3 px at 30 px. The axis is roughly linear (0.17–0.38 px per 25 steps).
- Per glyph at 14 px, share of inked pixels that change: `A` 57 %, `1` 18 %,
  `S` 9 %, `a` 6 %, `e`/`O`/`o` 0 %. At 30 px bold the `A` apex changes 42 %.
- So the sample's capital A at 30 px is where the axis lives; the app's body text
  is lowercase at 12–14 px, where it is sub-pixel. The plumbing was right all
  along (`variationsOf` sets all three axes; the theme signature includes them).

**Decision:** do not fake a bigger effect. Make the control honest and legible:
the roundness slider names what it rounds and where to look, the specimen leads
with a capital and a digit (`Aa S1`, `TODAY Sale 24`), and `docs/settings.md`
records the measurements so this is not re-investigated. Tests now pin the
plumbing that would have been the invisible failure: every text style from the
theme carries all three axes, a title outweighs body text at any base weight, and
the system font gets no variations.

**Result:** [Odot v1.9.7](https://github.com/driftywinds/odot/releases/tag/v1.9.7),
six assets. Universal APK SHA-256
`d49db2201ca0dd984d96113bd4bda0af9a5b8796607033feea4e0b709b53bbf4`.

**Validation:** branch CI green (`v1.9.7-dev.2`: format, analyze, tests, Android
build), then the release build on `master`. Two CI rounds were spent on my own
mistakes: a patch script that aborted before writing the `hint` field, and a test
import of `TextStyle` missing from a `show` list.

**Release:** v1.9.6 (font sliders) and v1.9.7 (this) both shipped today.

---

## 2026-12-08 19:50 — sidebar account card, second pass

**Goal:** The v1.9.2 card was still off: the picture sat to the right of the
icon column and the name/version started 4 px right of every row title.

**Root cause:** v1.9.2 centred the avatar in a 40 px box, but the icon column is
the 24 px `mark()` box (title x = 12 inset + 16 padding + 24 + 16 gap = 68;
icon centre x = 40). The avatar centre was at 48 and the text at 72.

**Fix:** the card now uses `_sidebarRowPadding`, a 24 px leading box (the 32 px
avatar overflows it equally on both sides via `OverflowBox`) and a 16 px gap.
Avatar centre = 40, name x = 68, same as the rows above.

**Also:** project rows no longer print `null` when a project has no entry in
`counts`; the bulk "Delete N" button and its action ignore selected projects
that have since disappeared (e.g. removed by a sync).

**Test:** `sidebar_account_test.dart` now asserts the avatar is centred on the
icon column and the name starts at the same x as the `Trash` title.

**Validation:** not run — no Flutter SDK in this environment.

---

## 2026-12-08 18:45 — v1.9.2: the sidebar account card

**Goal:** From a screenshot: the account picture and the sign-out icon at the
bottom of the sidebar were out of line with the name and with each other.

**Root cause:** the sidebar gives every leading a fixed 24 px box (`mark()` in
`home_screen.dart`) so all titles start at one x. The account row passed a
30 px avatar straight to `ListTile.leading`, and a leading wider than the tile's
computed box is *left-shifted* to centre it on that box. The picture therefore
sat ~3 px left of the name and leaned out of the row; the trailing
`IconButton` had its own padding again, so the two ends did not match.

**Decisions:**
- Replaced the `ListTile` with a drawn row: one 40 px box for the avatar
  (32 px picture), the name and version in an `Expanded` column, and a 40 px
  `IconButton` box on the end. Equal boxes and the same vertical centre means
  the three line up at any density.
- The whole card is now the sign-out target, keeping the existing confirmation
  dialog; the icon keeps its tooltip.
- Made `_AppDrawer` a public `AppDrawer` with a `forTest` factory so the layout
  can be asserted. The alternative — pumping the whole `HomeScreen` — needs a
  replica and a live cycle; the drawer takes everything it shows as parameters,
  so it can be pumped on its own.

**Observed:** there was no widget test for the drawer before this, and
`flutter test` still hangs in this environment, so the new
`test/sidebar_account_test.dart` is its first run in CI. The picture-alignment
assertion checks sizes and centre lines, not a rendering, so it holds without a
reference image.

**Result:** [Odot v1.9.2](https://github.com/driftywinds/odot/releases/tag/v1.9.2),
six assets, notes describing the fix in one paragraph.

**Universal APK SHA-256:**
`880d21f236943338b908496c66a4628c034a43c897a345e828a05c4e51d0efee`

**Validation:** analyze clean; format clean; 44 non-widget tests pass; release
build `success`; body and assets re-read by id. The new widget test waits on CI.
`prerelease=true`; `latest` remains v1.8.16.

**Commit:** `4179a03`.

---

## 2026-12-08 18:25 — v1.9.1: the language switch is experimental

**Goal:** Say plainly, in the app, that the language switch is not finished, and
ship that as 1.9.1.

**Decisions:**
- The row reads **Experimental** above **Language** (`_LanguageRow` in
  `lib/src/ui/settings_screen.dart`), not a paren next to the value: the row's
  value column is narrow and a long marker there would ellipsis away on a small
  phone. The marker uses the theme's tertiary colour and keeps the existing
  13 pt value style, so the row still lines up with every other settings row.
- The marker goes on the switch, not the feature: the runtime and the catalogues
  are done; what is missing is that 466 screen strings never reach `t()`. The
  marker comes off when the screens are extracted (`docs/localization.md`).

**Result:** [Odot v1.9.1](https://github.com/driftywinds/odot/releases/tag/v1.9.1),
six assets; notes replaced the generated commit list with what changed for a
person and the caveat behind the marker.

**Universal APK SHA-256:**
`740ab9029d0ebc9d7d00a49c52b90c01ddcb3393e8c73740994bc53abdc81a80`

**Validation:** analyze clean; format clean; the four localization suites
(29 tests) pass; release build `build: success`; body and assets re-read by id.
`prerelease=true`; `latest` remains v1.8.16.

**Commit:** `1ed77b3`.

---

## 2026-12-08 17:35 — v1.9.0 released

**Goal:** Ship the OpenTodo-runtime localization as 1.9.0, after CI.

**Trajectory:**
- [x] PR #12 opened against `master` from the throwaway branch, CI triggered by
      the pull request (branches alone do not run `ci.yml`).
- [x] Four CI rounds. Round 1 found a real defect (`friendlyDate` threw inside
      `task_sheet`/`reminder_sheet` builds); round 3 found another (the catalogues
      were never declared in `pubspec.yaml`, so they would not have loaded on a
      device); rounds 2 and 5 were test-harness problems: my own widget test
      raced, then deadlocked on a bundle read before pumping.
- [x] Deleted `test/i18n_widget_test.dart` and its test-only loader on the
      maintainer's call: it tested the helper, not the app, and stalled every run.
- [x] Final CI on `b26dc94`: `analyze-and-test` success, `android-build` success,
      788 passed, 0 failed. Squash-merged as `ecc99b5`; branch deleted both sides.
- [x] Version bumped to `1.9.0+1`, Release workflow dispatched with
      `version=v1.9.0`, `diagnostics=false`.

**Result:** [Odot v1.9.0](https://github.com/driftywinds/odot/releases/tag/v1.9.0)
with six assets; notes rewritten from the auto-generated commit list to what
changed for a person (ten languages, the Settings switch, dates, quick add,
system labels), including the honest caveats: the remaining screens are still
English, 简体中文 renders in the system font, Russian is not offered.
`prerelease=true`, as every workflow release is; `latest` remains v1.8.16.

**Universal APK SHA-256:**
`ac785324a49006c5a08768b87dfc1ab3c861c775ee1417b9f639c4442381b031`

**Validation:** release body re-read by id after the PATCH; six assets present;
`SHA256SUMS` downloaded and quoted above.

---

## 2026-12-08 14:40 — Localization on OpenTodo's runtime (Phase D + C)

**Goal:** Make the interface language real, using OpenTodo's own localization
runtime and catalogues rather than building a suite of our own, and let people
switch languages in Settings.

**Decisions:**
- **Port, do not invent.** `lib/src/i18n/` is a direct port of
  `web/src/lib/i18n/{catalog,format,locale,react,errors}.ts` and
  `web/src/locales/index.ts` at OpenTodo v1.17.2, and
  `lib/src/i18n/locales/<code>.json` is copied from `web/src/locales`. The
  English source text is the message id, as upstream. No new dependency, no new
  format, no extraction tooling. Rejected: growing the generated ARB pipeline
  (Route A) — that would have meant a second translation system.
- **Nine catalogues, `zh` and `tr` and `pl` included, `ru` left out.** Upstream
  marks Russian a machine draft; Allo has no Cyrillic at all. Chinese ships and
  renders in the system font until a font decision is made.
- **The language is a device preference** (`ui.language`, in
  `AppearanceController`), not the synced `user_prefs.language`. It is read
  before the first frame for every entry point, including the four Android
  activities that start their own engine.
- **`material_ui` gets the same locale.** `lib/src/localizations.dart` now
  supplies `shipped` as `supportedLocales` and passes `Locale(currentLanguage)`
  to `MaterialApp`; the generated `AppLocalizations` delegate is gone from the
  app's delegates. The #11 caveat (material_ui has its own
  `MaterialLocalizations` type) still governs which delegates are used.
- **Dates follow the language.** `Intl.defaultLocale` is set from the resolved
  locale; `friendlyDate` says `t('Today')` and formats in the locale;
  `longToday` uses `MMMMEEEEd`. English output is unchanged (`Fri`,
  `Dec 5`, `Jan 2, 2027`), so existing tests still pin it.
- **Quick add uses the interface language first** (`preferredLanguages` →
  `resolveLanguages`), which is what `quickadd/settings.dart` was written for
  but nothing passed.

**Observed:**
- Upstream keyed catalogues share 203 of our literals verbatim; everything else
  a screen says still needs an upstream source string before it can translate.
- `intl` 0.20.3 has no public `PluralRules`; categories come from
  `Intl.pluralLogic`, which is what its own messages use.
- The local Flutter SDK is at `W:\repos\WBD\.tmp\flutter-sdk\flutter` (3.50.0),
  and the tool needs `HOME`/`APPDATA`/`LOCALAPPDATA`/`TEMP` pointed inside the
  repo: the real profile directories are not writable for it.
- `flutter test` hangs in this environment after the first widget test, and
  `dart run test/…` cannot compile Flutter's own code, so the widget suites are
  left to CI. `flutter analyze` and the non-widget tests run locally.

**Workflow:** port the runtime and catalogues; boot the language in every
`main`; wire Settings, `MaterialApp` and the popups; make the dates and quick
add follow it; add `test/i18n_test.dart` and `test/i18n_widget_test.dart`; run
analyze, format and the non-widget tests; push a branch for CI.

**Trajectory:**
- [x] runtime + catalogues under `lib/src/i18n`
- [x] boot, entry points, `MaterialApp` locale, popups
- [x] Settings → Appearance → Language
- [x] dates, Intl default locale, quick-add languages
- [x] tests (`i18n_test`: 16 passing; `i18n_widget_test` for CI)
- [ ] CI green on `feature/otd-i18n` (branches do not run CI without a PR, and
      there is no token here to open one; `gh` is not installed either)
- [x] catalogue check (`i18n_catalog_check_test.dart`: parse, placeholders,
      plural branches, the messages the app uses)
- [ ] translate the remaining screens (466 literals) against upstream text

**Result:** the interface language works end to end for every string that exists
in the OpenTodo catalogues: navigation, Settings, the welcome heading, quick add,
dates and Material's own labels switch in Settings without a restart. Coverage
is the remaining work, tracked in `docs/localization.md`.
**Validation:** `flutter analyze` clean; `dart format --set-exit-if-changed`
clean; the 71 non-widget test files: **700 passed**, and the only 18 failures are
the `*_flow`/`sync_exchange`/`live_update`/`first_sync_measure` files that dial a
real OpenTodo server ("The remote computer refused the network connection"), which
fail the same way without these changes. `flutter test` cannot run widget files in
this environment (it hangs after the first one), so `i18n_widget_test.dart`
exists for CI.
**Release:** branch `feature/otd-i18n`, commits `4f53407`, `b7d4a50`, `531afa3`
(no tag yet). The generated ARB pipeline is retired from the app's delegates;
`lib/l10n/` and `l10n.yaml` stay untouched.

---

## 2026-12-08 13:10 — Localization: measured state, routes and plan

**Goal:** Give the localization project a factual starting point and a set of
routes to choose from, without changing app code.

**Observed:**
- The pipeline is already scaffolded (`l10n.yaml`, 7 ARBs, generated
  `AppLocalizations`, `material_ui` delegates from the #11 fix), but only **6 of
  17 keys** are used; the rest of the UI is 466 literal `Text('…')` calls in 33
  files, so a German phone currently reads German nav labels inside English
  screens.
- The multilingual quick-add parser never runs in the app: `parseLine` is called
  without `language:` (`new_task_sheet.dart:147`), so the parser always sees
  `['en']` even though 7 vocabularies are bundled and tested.
- Dates are locale-blind: `Intl.defaultLocale` is never set, so the `DateFormat`
  calls in `format.dart` always format `en_US`.
- The widget and reminder text are produced without a `BuildContext`
  (`widget/snapshot.dart`, `reminders/planner.dart`), and the Kotlin widget has
  its own literals, so those surfaces cannot just call `AppLocalizations.of`.
- `Allo` is Latin-only: 716 mapped codepoints, no Cyrillic, Greek, CJK, Hangul,
  Hebrew or Arabic.
- OpenTodo already ships 11 languages with catalogues keyed by the English source
  string, and the server reads the synced `user_prefs.language` for quick add,
  reminders, routines, CalDAV and the digest. 203 of our literals (376
  occurrences) exist verbatim in those catalogues, and its `i18n/errors.ts` is a
  ready per-code server error table.

**Decisions:**
- Documented four routes (grow the ARB pipeline; ARB plus a TMS; port OpenTodo's
  source-string catalogues; formatting-only interim) and recommended the interim
  formatting fix as Phase 0, then the ARB pipeline seeded by a one-time catalogue
  harvest. Rejected a hand-rolled per-locale Dart map: no plural handling and no
  tooling.
- Kept the first language set at the seven the parser speaks, because they are
  Latin-script and Allo-safe; `pl`/`tr` need vocabularies, `zh`/`ru` need a font
  decision.
- Recorded the open decisions (synced vs device language pref, language set,
  route) instead of choosing them: they change user-visible behavior and belong
  to the maintainer.

**Workflow:** inspected the app, the docs and the OpenTodo sources; measured the
strings, the font coverage and the test assertions; wrote `docs/localization.md`
and linked it from the README. No code, ARB or test changed.

**Result:** `docs/localization.md` holds the state, the routes and a phased plan
(Phase 0 plumbing, Phase 1 extraction, Phase 2 context-free surfaces, Phase 3
translations, Phase 4 quality), with effort estimates and risks.
**Validation:** facts measured from the working tree; no test or build run
because nothing executable changed.
**Release:** none.

---

## 2026-12-08 12:05 — v1.8.16 welcome localization fix

**Goal:** Ship the real fix for #11 as the stable 1.8.16 build.

**Result:** `material_ui` needs its own `MaterialLocalizations` delegates. The
welcome form used Flutter's delegate, so non-English locales (reported: `ru_RU`)
had no material localizations and the first `TextField` threw; release showed
the gray `ErrorWidget`. English was unaffected because `material_ui` installs
English defaults. Both the main app and popup shell now use
`material_ui`'s `GlobalMaterialLocalizations.delegates`; unsupported languages
fall back to English instead of whichever translation is first.

**Credit:** @nemo0823 supplied the diagnostics attachment that identified the
locale-specific `MaterialLocalizations.of` null.

**Validation:** analyzer clean; **767 passed, 1 skipped**; Russian-locale test
covers the failure.

**Release:** [Odot v1.8.16](https://github.com/driftywinds/odot/releases/tag/v1.8.16)
as a prerelease (diagnostics off); six assets. Issue #11 replied with the direct
APK link and @nemo0823 credited in the notes. The accidental 1.18.0 tag/release
was removed.

---

## 2026-12-08 11:55 — Issue #11 root cause: `material_ui` localization delegates

**Goal:** Use the user-supplied diagnostics to find the gray welcome card.

**Result from the report:**
- App `1.8.16-dev.1`, Android 17, locale **`ru_RU`**, recent servers **0**.
- The card threw while building the first `TextField`:
  `Null check operator used on a null value` at
  `MaterialLocalizations.of` (`material_ui/src/material_localizations.dart:718`).
- The app passed Flutter's `GlobalMaterialLocalizations` delegate, which
  implements Flutter's `MaterialLocalizations`, not `material_ui`'s distinct
  type. English worked only because `material_ui.MaterialApp` adds its English
  default. Russian resolved no material localizations, so every `TextField`
  threw and release replaced the form with the gray `ErrorWidget`.
- This also explains why clean installs did not reproduce it for us: the phone
  was in English. It was not server history or backup.

**Fix:**
- `lib/src/localizations.dart`: use `material_ui`'s
  `GlobalMaterialLocalizations.delegates` plus `AppLocalizations.delegate`, and
  fall back unsupported system languages to English.
- Use those delegates in both `main.dart` and the popup `MaterialApp`
  (`quick_add_app.dart`), since both use `material_ui`.
- Regression test: ConnectScreen in `ru_RU` must render the address field and
  not throw.

**Validation:** analyzer clean; **767 passed, 1 skipped**; Russian-locale test
passes.

**Release:** `v1.8.16-dev.2` diagnostics prerelease
([release](https://github.com/driftywinds/odot/releases/tag/v1.8.16-dev.2)).

---

## 2026-12-08 11:35 — Welcome-screen diagnostics behind a dev flag

**Goal:** Give issue #11 a build that explains the gray welcome card from the
user's own device without ADB.

**Implementation:**
- `ODOT_DIAGNOSTICS` compile-time flag, default **off** for ordinary releases.
  `-dev` tags enable it automatically; the manual Release workflow has a
  `diagnostics` checkbox.
- `Diagnostics` captures `FlutterError`, `ErrorWidget.builder`,
  `PlatformDispatcher`, guarded-zone errors and `debugPrint`, then persists to
  `debug.log` (2000 lines) and keeps a live buffer.
- Connect screen logs init, recent-server host/validity, build state, card layout
  and copy failures.
- **Copy debug logs** sits below the heading and outside the failing form card.
- Report includes build tag, OS/Dart/view/locale, redacted server hosts and
  preference keys — never values, passwords, tokens or full server paths.
- Docs: `docs/diagnostics.md`; README links it.

**Validation:** analyzer clean; **766 passed, 1 skipped**; button/report/flag
tests pass. The GitHub dev build ran the same suite and built with
`ODOT_DIAGNOSTICS=true` confirmed in the workflow log.

**Release:** [Odot v1.8.16-dev.1](https://github.com/driftywinds/odot/releases/tag/v1.8.16-dev.1),
kept as a **prerelease** (not latest); six assets.

---

## 2026-12-07 19:45 — Remove every automatic app-data backup path

**Goal:** Make an uninstall/reinstall start with an empty Odot container, with no
stale server list, theme, session or replica restored by the OS.

**Audit:**
- Android already had `allowBackup="false"` and
  `fullBackupContent="false"` from commit `8489ed6`; this task did not enable
  backup.
- Android 12+ `data_extraction_rules.xml` excluded only the `root` domain. Add
  every file/store domain, including device-protected storage, for both cloud
  backup and device transfer.
- Add explicit `hasFragileUserData="false"` and `restoreAnyVersion="false"`.
- iOS had **no** backup exclusion: Documents/Library/Application Support were
  eligible for iCloud and Finder backups. Exclude those containers at launch.
- Explicit user actions are unchanged: server data remains on the server, and
  Export / the local-backup card still write files only when the person asks.

**Validation:** XML parsed; backup-policy test passes; analyzer clean; full suite
**763 passed, 1 skipped**. iOS native code is not compiled on Windows.

**Release:** [Odot v1.8.15](https://github.com/driftywinds/odot/releases/tag/v1.8.15),
kept as a **prerelease** (not promoted to latest, per release policy); six assets.

---

## 2026-12-07 19:15 — Issue #11: gray welcome card

**Goal:** Explain and fix the blank gray rectangle on the welcome screen below
“Your tasks, your server.”

**Diagnosis:**
- A clean **v1.8.12 release** built in a separate test package on the same
  CPH2649IN/Android 17 renders the address field and Connect button normally.
  So the gray is not the layout or theme itself.
- The gray is Flutter's release `ErrorWidget`: a widget in the form subtree threw
  while building, and release paints the replacement solid gray. Debug shows the
  exception instead.
- The data-dependent throw is in the server-history chips:
  `Uri.parse(server).host`. A malformed/legacy `servers.recent` value throws
  during build and takes the whole form card down. A widget test against the
  v1.8.12 source reproduces that exception; the same test passes with
  `Uri.tryParse`.
- Separately, `BrandMark` loads `assets/app-icon.png`, but only
  `assets/logo.png` was listed in `pubspec.yaml`; the logo/preview asset was
  absent from every APK. That explains the missing mark at the top.

**Fix:**
- `_recentLabel` uses `Uri.tryParse`, with the raw server string as the fallback
  for a malformed value.
- Bundle `assets/app-icon.png`.
- Add `test/connect_screen_test.dart`: phone-sized layout plus a malformed
  recent-server case that must not throw.

**Validation:** analyzer clean; **761 passed, 1 skipped** (one unrelated
task-sheet case failed once under parallel load and passed both alone and on a
full rerun); connect-screen tests pass. The released v1.8.14 APK installs and
renders the fresh welcome form; SHA-256 matches `SHA256SUMS`.

**Release:** [Odot v1.8.14](https://github.com/driftywinds/odot/releases/tag/v1.8.14),
marked **latest**; six assets; release workflow `47836264873`.

---

## 2026-12-07 18:05 — Bare repeat in the shared composer

**Goal:** Make the widget composer stop saying it does not understand
`Balls Repeat for 25 days` / `Balls Repeat till 26/12/2026`.

**Observed:**
- The widget composer is **not** a separate parser. `quick_add_app.dart` builds
  the same `NewTaskSheet` as the app's plus button, and both call
  `parseLine` → `parseQuickAdd` in `lib/src/quickadd/`. There was no second
  grammar to synchronize.
- The screenshots omit the period word (`daily` / `weekly` / …). A bare
  `Repeat till …` or `Repeat for N days` had no rule for the parser to build, so
  it correctly left `Repeat …` in the title and only picked up the date.

**Decisions:**
- A bare repeat with an end now defaults to **daily**: `repeat till <date>` →
  `every day until <date>`; `repeat for 25 days` → `every day for 25 times`.
- A bare duration names its own period: `repeat for 3 weeks` → `every week for
  3 times`; months/years likewise. This avoids guessing an interval and gives
  the natural duration reading.
- An explicit period accepts a matching duration: `repeat daily for 25 days`,
  `weekly for 3 weeks`, `monthly for 6 months`, `yearly for 2 years`.
  A mismatched duration (`daily for 2 weeks`) deliberately stays in the title
  rather than inventing arithmetic.
- Slash-separated `daily/weekly/monthly/yearly` remains shorthand, not a literal
  phrase; one period is required.

**Workflow:**
- Added the bare-repeat and unit-duration rules to `recurrence.dart`.
- Added cases to `test/quickadd/recurrence_until_test.dart`.
- Updated `docs/quick-add-parser.md`.
- Ran analyze and the full suite; release v1.8.13 so the widget build carries it.

**Trajectory:**
- [x] Confirm both composers share `NewTaskSheet` + `parseLine`
- [x] Implement bare repeat and unit durations
- [x] Tests and docs
- [x] Analyze and full suite
- [x] Release v1.8.13 and mark latest

**Validation:** analyzer clean; **759 passed, 1 skipped**; all shared vectors
unchanged.

**Release:** [Odot v1.8.13](https://github.com/driftywinds/odot/releases/tag/v1.8.13),
marked **latest** (prerelease off), six assets; release workflow `47821563580`.

---

## 2026-12-07 17:50 — Recurrence until dates in quick add

**Goal:** Confirm and cover phrases such as
`repeat daily till 26/11/2027`, and close the parser gaps around them.

**Decisions:**
- The core phrase was already understood: `repeat` is an optional connector,
  `daily`/`weekly`/`monthly`/`yearly` are existing period words, and `until`/`till`
  already consumed a following date. I did not duplicate that grammar.
- Closed two real adjacent gaps found while probing: a sentence period/comma after
  the numeric date used to leave the end phrase in the title, and `until the
  <date>` left `until the` behind. Both are now consumed as part of the date tail.
- Kept slash-separated `daily/weekly/monthly/yearly` as documentation shorthand,
  not a literal grammar form. One period word is required; this is not a clash,
  just ambiguity that should not be guessed.
- No shared web vector changes: the new cases are Odot-side tests, so the ported
  vectors remain byte-identical to the web copy.

**Workflow:**
- Probed the parser against every period word, `until`/`till`, numeric/month-name
  dates, start phrases, and punctuation.
- Patched `dates.dart` and `recurrence.dart`; added
  `test/quickadd/recurrence_until_test.dart`; documented the forms.
- Run targeted quick-add tests, then the full suite.

**Trajectory:**
- [x] Probe existing behaviour
- [x] Patch punctuation and `until the` tail
- [x] Add recurrence-until tests and parser docs
- [x] Full suite and analyze
- [x] Commit

**Validation:** analyzer clean; **755 passed, 1 skipped**; all 306 shared
quick-add vectors pass unchanged.

**Release:** none requested; no version bump.

---

## 2026-12-07 17:35 — OpenTodo v1.17.2 impact check

**Goal:** Check the new OpenTodo release against Odot's server target and decide
whether a compatibility change is needed.

**Findings:**
- Newest OpenTodo release: **v1.17.2** (7 December 2026); 1.17.0/1.17.1 were
  tagged but never published.
- OpenAPI: **311 → 316 paths**; five additions only, no removals. `/api/v1/sync`
  and its schema are byte-identical.
- Sync fields added, all additive: project `desk`; task `request_status`,
  `requester`; field `workspace_id="*"`; new `form` entity; label/comment/place/
  view/user-pref additions; desks/forms errors.
- Server migrations `0079`/`0080` are additive; no new mandatory setting.
- Service desks are off by default and refused on E2EE accounts. Odot's unknown
  field/entity tolerance covers `form` and the new task/project fields.

**Decision:** no Odot compatibility code or release required. Updated target and
supported range to v1.17.2 / v1.5–v1.17.x. Desk/Forms, global fields, Inbox
sections, all-workspaces and Home Assistant places are optional features.

**Validation:** compared v1.16.0 and v1.17.2 `openapi.json`, `ops.go`,
`contentfields.go` and `docs/api.md`; docs updated. No app tests needed for a
documentation-only change.

**Release:** none.

---

## 2026-12-07 13:40 — Compact, 90% defaults

**Goal:** Make the app and widget start compact with 90% text for new/unchanged
installs.

**Decisions:**
- Appearance defaults: `density = compact`, `textScale = 0.9` (90%).
- Widget defaults: `textScalePct = 90`, `density = compact`; the Kotlin fallback
  in `WidgetStyle.read` matches.
- Existing saved choices are respected; only the fallback/default changed.
- Updated the widget default unit tests and added an appearance-default test.

**Validation:** analyzer clean; targeted tests pass; full suite **745 passed,
1 skipped**.

**Release:** [Odot v1.8.12](https://github.com/driftywinds/odot/releases/tag/v1.8.12),
marked **latest** (prerelease off), six assets; release workflow `47778275930`.

---

## 2026-12-07 13:20 — Widget popup: move the released window behind home

**Goal:** Stop the dismissed task-sheet window holding focus for its two-second
save window; the next widget tap must reach the launcher immediately.

**Diagnosis from live logcat (v1.8.10, CPH2649IN):**
- `TaskSheetActivity` was launched, then stayed top/focused while Dart was
  refreshing. It was removed only by the native 2 s watchdog; log:
  `watchdog: removing a window that did not close` at `13:14:45.17`.
- During that window `mCurrentFocus` stayed on `TaskSheetActivity`, so early taps
  on the next widget row were lost. The duplicate-row fix itself was working:
  the on-device widget shows each task once.

**Fix:**
- On `release`, also clear focus, set window alpha to 0, and call
  `moveTaskToBack(true)`, so home owns focus while Dart finishes saving.
- Restore alpha/flags in `onNewIntent` when a new row arrives.
- Keep the 2 s watchdog as a last resort; add `OdotPopup` logcat markers:
  `release: movedBack=...`, `close requested`, `watchdog: ...`.
- No Dart refresh removed: saves and reminders still complete in the popup
  isolate, but no longer hold the foreground.

**Validation:** Android debug build succeeds. v1.8.11 installed over v1.8.10 on
the CPH2649IN; the reported tap-through bug is no longer reproducible after
dismissing the sheet and tapping the next widget row.

**Release:** [Odot v1.8.11](https://github.com/driftywinds/odot/releases/tag/v1.8.11)
(prerelease flag kept, six assets, release workflow `47774902893`).

---

## 2026-12-07 12:00 — Widget tap overlay and duplicate rows

**Goal:** Make a widget-row tap leave no invisible window behind, and stop the
widget occasionally drawing every task twice.

**Decisions:**
- The row tap goes through `WidgetActionActivity` → transparent
  `TaskSheetActivity`. On dismiss, Dart releases the window (touch-through) and
  then refreshes widget/reminder surfaces before closing. If that refresh hangs,
  the transparent activity lived on; added a **2 s native watchdog** that always
  removes the task, bounded the Dart refresh, and removed the watchdog on a new
  row tap.
- The collection adapter URI included the **theme**. A style change therefore
  looked like a different adapter, which can leave the old adapter's rows next
  to the new one on some launchers. The adapter identity is now one stable URI
  per widget instance (`odot-widget://list/<id>`); the theme remains a layout
  change.
- Added defensive de-duplication by task id/day/series/occurrence in both the
  snapshot builder and the native `visibleRows`, with a `Log.w` diagnostic when
  a duplicate is dropped. Sections are de-duplicated too.
- `WidgetActionActivity` still uses `finish()`; `finishAndRemoveTask()` there
  risked removing the task holding the just-started sheet.

**Trajectory:**
- [x] Diagnose popup activity lifecycle
- [x] Add native watchdog + Dart timeout
- [x] Stabilise adapter identity
- [x] De-duplicate snapshot/native rows
- [x] Full suite, Android build and v1.8.10 release

**Validation:** analyzer clean; full suite **744 passed, 1 skipped**; widget
snapshot/ops tests pass; Android debug build succeeds. Release workflow
`47764517262` succeeded and every artifact hash matched `SHA256SUMS`. CI failed
on the release commit only at the format gate (parallel note/settings edits);
formatting was fixed in `2f08c16` and CI run `47767055816` is green.

**Release:** [Odot v1.8.10](https://github.com/driftywinds/odot/releases/tag/v1.8.10)
(prerelease flag kept). The release artifact predates the formatting-only fix;
no behavior differs.

---

## 2026-12-05 11:45 — Notes across the app

**Goal:** Reuse the Yjs task-note path for standalone notes, project notes,
daily notes and pending note appends; give them one list and editor.

**Decisions:**
- One `Repo.setNotes(entity, id, text)` for `task`, `project` and `note`; the
  sync pull loop now merges and projects all three entity types, not only tasks.
- Added a Notes destination in the drawer. It lists standalone notes, task
  notes and project notes; the same `NotesField` is the editor for all of them.
- “New note”, “Today’s daily note” and “Project note…” live in the Notes screen.
  A daily note is a `note` with `day`; today’s existing note is reopened instead
  of duplicated.
- Pending `appends.<id>` fields are folded into the Yjs document and cleared in
  one write, both when a note is opened and when a sync page contains an append.
- Mention links use OpenTodo’s `[title](?note|task|project=id)` grammar; the
  editor’s link button inserts one. Automatic rewriting of old mention labels
  when a target title changes is deferred; it needs the upstream Yjs mention
  operation rather than a text replace.

**Trajectory:**
- [x] Generic notes writer and pull merge
- [x] Standalone/project/daily notes UI
- [x] Appends fold
- [x] Mention link picker
- [x] Full suite and v1.8.2 release

**Observed:** OpenTodo’s `create_note` MCP response puts the new id at
`results[0].id`; `trash_note` takes `ids`. The MCP skill records both.

**Result:** v1.8.2 shipped with standalone, project and daily notes, pending
appends and mention insertion. Mention-label rewriting remains deferred.

**Validation:** analyzer clean; full suite **728 passed, 1 skipped**; rich-note
suite 7 passed; release workflow `47486835604` succeeded and all five artifact
SHA-256 hashes match `SHA256SUMS`.

**Release:** [Odot v1.8.2](https://github.com/driftywinds/odot/releases/tag/v1.8.2)
(prerelease flag kept, six assets verified).

---

## 2026-12-05 11:20 — Checklist sync, note editor and sync cadence fixes

**Goal:** Stop checklists reverting to plain bullets during live sync, make the
task-note card readable, stop background sync from flashing the refresh spinner,
and let the person choose how often the app polls.

**Decisions:**
- Root cause of the checklist loop: Odot wrote `list_item.checked` as the strings
  `"true"`/`"false"`; OpenTodo only accepts a boolean (its `attrsOf` drops
  non-booleans), so the web side rewrote every checklist as a plain list and the
  next pull did the same. Both the Yjs writer and projector now handle boolean.
- The Markdown projector now groups consecutive list items, does not indent
  top-level items, does not emit extra blank lines inside quotes/lists, and keeps
  ordered markers. A repeated fold is asserted idempotent.
- Task-note saves skip an unchanged `_savedNotes`, so closing the sheet no longer
  folds the same body twice.
- The task-note card uses a bordered surface, a proper header, a tool strip and a
  line-height text field. The in-preview button is “Preview” again (it collided
  with the sheet’s own “Done” action).
- Background polling no longer drives the app-bar spinner; only an explicit
  refresh does. The poll interval is device-local (`sync.interval_seconds`) with
  30 s / 1 min / 5 min / 15 min choices in Settings.

**Trajectory:**
- [x] Identify checklist attribute type mismatch
- [x] Fix projector/list grouping/formatting stability
- [x] Redesign notes editor
- [x] Suppress background sync spinner and add interval setting
- [x] Full suite
- [x] v1.8.1 release

**Observed:** The OpenTodo web client only treats `list_item.checked` as a
checklist when the value is a JavaScript boolean; a string value silently
becomes a normal bullet.

**Validation:** analyzer clean; full suite **726 passed, 1 skipped**; rich-note
tests cover boolean checklist attributes and idempotent projection. Release
workflow `47485632258` succeeded.

**Release:** [Odot v1.8.1](https://github.com/driftywinds/odot/releases/tag/v1.8.1).

---

## 2026-12-05 10:15 — Real Yjs rich-note parity via QuickJS

**Goal:** Merge OpenTodo's Yjs `notes_doc` documents instead of only writing the
Markdown `description` projection, and keep the outbox encrypted before queueing.

**Decisions:**
- Bundle Yjs 13.6.27 + lib0 (MIT) as one esbuild IIFE and run it in `flutter_js`
  (QuickJS on Android/Windows/Linux, JavaScriptCore on Apple). Rejected both
  available Dart Yjs ports: `yjs_dart` has no XML implementation, and `y_crdt`'s
  WASM WIT exposes no XML children/attributes/fragment insertion.
- Build documents with the upstream body layout (`b:<15-digit-ts>:<device>`),
  deterministic fold client id, and the same active-body rule.
- On write: fold Markdown into a new body, delete older bodies, project the doc
  to `description`, and write both fields in one SQLite batch.
- On pull: union the local and incoming docs before applying the page, queue the
  merged document plus its projection, then set the local description.
- Parser/projection currently covers paragraphs, headings, bullet/ordered and
  checklist lists, blockquotes, code blocks, strong/em/strike/code/link marks.
  Tables and images stay plain Markdown for now.
- Android needs `flutter_js`'s Kotlin JVM target aligned to its Java 11 target;
  the app keeps Java 17.

**Workflow:**
- Inspect upstream richtext.ts, build Yjs asset, wire Repo/TaskSheet/SyncEngine,
  test fold/project/merge and a real Repo write, build Android debug + release.

**Trajectory:**
- [x] Verify Yjs in QuickJS
- [x] Fold/project/merge bridge
- [x] Atomic note write and pull merge
- [x] Android debug and release builds
- [x] CI/full suite and v1.8.0 release

**Observed:** `flutter_js` emits a Kotlin JVM 1.8 vs Java 11 error on AGP 9;
aligned only that subproject. QuickJS needs a `crypto.getRandomValues` polyfill
and warns when Yjs XML is built before attachment (suppressed intentionally).

**Result:** shipped v1.8.0. Release workflow `47482308000` succeeded with all
four APKs, the AAB and `SHA256SUMS`; all five artifacts were downloaded and their
SHA-256 hashes match the published checksum list. `main` and `master` were synced.
Dependabot PR #10 (actions/checkout 4.4.0 → 7.0.1) had green CI and was merged as
`de5501b` after the tag; it is not part of the v1.8.0 artifact.

**Validation:** analyzer clean; full suite **723 passed, 1 skipped**; Android
debug and release builds succeeded; CI success on `787ce0d`.

**Release:** [Odot v1.8.0](https://github.com/driftywinds/odot/releases/tag/v1.8.0)
(prerelease flag kept, six assets verified).

---

## 2026-12-05 10:45 — Dependabot PR #10 merged

PR #10 bumped `actions/checkout` from 4.4.0 to 7.0.1 with green CI
(`analyze-and-test`, `android-build`). Merged as `de5501b`; no app changes.

---

## 2026-12-05 09:10 — Outbox sealing before queue

Aligned the outbox with the client guide: content fields are now encrypted
**before the SQLite write commits**, while the local `fields` row remains
plaintext for the lists and the documented local threat model.

- Added `OdotDb.outboxSealer`; `putFields` seals only the outbox `value`.
- AppState installs the sealer with `E2eeScope`, so personal task/project/note
  content is sealed and shared-project content stays plaintext.
- Sync's existing seal-before-send remains as a second guard for old rows.
- Regression test in `audit_f_test.dart` proves local value remains readable
  while the queued value is ciphertext.

**Rich notes:** investigated Yjs Dart support. `yjs_dart` has no XML element or
text implementation (fragment only), and `y_crdt`'s WASM binding exposes no XML
children, attributes or fragment insertion, so a correct `notes_doc` fold is not
possible with either without porting Yjs XML core. Odot continues to write the
supported `description` projection; no fake document writer was added.

**Validation:** analyzer clean; full suite **720 passed, 1 skipped**. CI and release passed; [Odot v1.7.8](https://github.com/driftywinds/odot/releases/tag/v1.7.8) published with all APKs, AAB and `SHA256SUMS`.

---

## 2026-12-05 08:35 — OpenTodo 1.16 and the official client guide

Checked OpenTodo **v1.16.0** against v1.15.0. It is a web/server-only billing
release: no migration, no new setting, same 311 `/api/v1` paths. The only API
delta is three additive fields: task `billable`, task `billing_text`, project
`billable`.

Reviewed the official [Build your own client](https://open-todo.app/docs/build-a-client/)
guide and recorded Odot's position in `docs/IMPACT.md`:

- Follows the full-offline requirements for per-field clocks, HLC, winner rule,
  durable outbox, cursor/generation, `latest_docs`, scopes, E2EE v1/v2 read path,
  unknown-field tolerance and refused-op recording.
- Deliberate gaps: no Yjs `notes_doc` merge (Odot edits `description`), no Billing
  UI for the new fields, and sealing at send rather than before queueing.
- Quick-add remains a bundled parser, which the guide permits.

No code change is required for 1.16 compatibility. Target/supported versions and
the README now say **v1.16.0 / v1.16.x**.

---

## 2026-12-05 08:30 — E2EE disable detection and sync runaway

**Problem:** Turning E2EE off in the web app left Odot's cached key record in
place, so Settings kept showing encryption as on and sync could keep re-sealing
outgoing fields. A repeated generation change could also keep the exchange (and
the sync spinner) running.

**Fix:**
- `AppState.refreshEncryption()` always asks the server for `/encryption/keys`
  with a 60s throttle; a deleted record clears the saved key and record.- Launch no longer trusts a cached record: it refreshes in the background, and
  resume forces a check before the next exchange.
- `syncNow` awaits an in-flight record refresh before sealing anything.
- The encryption Settings card listens to `AppState`, so it flips to Off without
  reopening the screen.
- A generation change is capped at two reseeds per exchange; a server that keeps
  invalidating its history now fails with `sync_generation_loop` instead of
  spinning forever.

**Validation:** analyzer clean; full suite **719 passed, 1 skipped**. CI passed; release `47470740515` needed one rerun for a transient Google Maven/AGP resolution failure, then published all APKs, AAB and `SHA256SUMS`.

**Release:** [Odot v1.7.7](https://github.com/driftywinds/odot/releases/tag/v1.7.7).

---

## 2026-12-04 17:20 — Dependabot queue resolved

Merged all nine open Dependabot pull requests into the default `master` branch
and fast-forwarded `main` to the same commit.

- Pub: `flutter_local_notifications` 23.0.3 → 23.0.4, `material_ui` 1.11.1 →
  1.12.0, `file_picker` 13.4.0 → 13.4.1, `cupertino_icons` 1.0.9 → 2.0.0.
- Actions: `subosito/flutter-action` 2.23.0, `actions/cache` 6.1.0,
  `actions/upload-artifact` 7.0.2, `softprops/action-gh-release` 3.0.5,
  `actions/setup-java` 6.3.0.
- All PR checks passed before merge; final `main` CI `47325526116` passed.
- Local verification: analyzer clean; full suite **719 passed, 1 skipped** on a
  clean rerun (one isolated task-sheet test flaked once in parallel, then passed
  both alone and in the full rerun).
- Local build/test artifacts cleaned afterwards.

---

## 2026-12-04 16:25 — Section G: tests, CI, metadata and release hygiene

**Goal:** Implement audit items 54–59, then ship v1.7.6 through GitHub.

**Decisions/implementation:**
- **Tests:** full suite now **719 passed, 1 skipped**, including `audit_g_test.dart` for the priority semantics and sync chip.
- **Lints:** enabled `unawaited_futures`, `use_build_context_synchronously` (error), `avoid_catches_without_on_clauses`, `prefer_const_constructors`, `always_declare_return_types`, `directives_ordering`, `cancel_subscriptions`, `close_sinks`; ran `dart fix` and fixed the two remaining catches.
- **CI:** `dart format --set-exit-if-changed` gate, APK artifact upload, third-party actions pinned to commit SHAs, Dependabot for pub and Actions.
- **Release:** SHA-256 checksums uploaded with the AAB; existing hard-fail signing check retained.
- **Metadata:** package renamed to `odot`, real description, version `1.7.6+1`.
- **Spec:** moved the 1.3 MB generated `spec/` materials to the `docs` branch; main documents how to check them out.
- **Tests for regressions:** audit A tests cover reseed, poison ops, far-future clock, idempotency and coalescing.

**Validation:** `dart analyze lib test` clean; `dart format` clean; full suite **719 passed, 1 skipped**. CI `47317544051` passed. The first release attempt hit a transient Google Maven resolution failure for AGP 9.3.1; a rerun of release `47317555705` succeeded and published `SHA256SUMS`.

**Release:** [Odot v1.7.6](https://github.com/driftywinds/odot/releases/tag/v1.7.6); notes updated through the release-notes skill.

---

## 2026-12-04 16:05 — Section F: code structure and naming

**Goal:** Implement audit items 46–53, then ship v1.7.5 through GitHub.

**Decisions/implementation:**
- **AppState split:** extracted `AppearanceController` (all appearance prefs) and `SyncController` (poll timer, backoff, foreground, live lifecycle). `AppState` composes both; session/account logic stays in the composition root.
- **Pref helper:** added typed `BoolPref`/`StringPref`/`DoublePref`/`IntPref`; appearance and lock setters use them instead of repeated try/prefs/catch blocks.
- **No dummy server:** `NoServerClient` throws `local_only` on every transport call; local mode no longer constructs `127.0.0.1:1`.
- **Deduplication:** `StoredAccount`/replica-name helpers, one `_descendantsOf` BFS for move/complete/trash/restore/purge, one `ApiClient._execute` for timeout/redirect/cookie policy, and the duplicate `now` removed.
- **File splits:** `home/sync_chip.dart`, `settings/local_backup_card.dart`, `appearance_controller.dart`, `sync_controller.dart`, `prefs.dart`.
- **Typed task fields:** `position`, `recurrence`, `seriesId`, `occurrenceDate`, `skipped`; repo uses them instead of `raw[...]`.
- **Widget error:** `afterDataChanged` records `widgetError`; Settings shows it.
- **Naming:** `OdotDb`/`OdotApp`/`OdotPalette`, `odotLog`, `ODOT/` tags, `ic_stat_odot`, `odot-debug.log`, `com.dw.odot/*` channels. DB names, storage keys, device prefix, package id and widget provider class stay unchanged for compatibility.

**Validation:** `dart analyze lib test` clean; full suite **715 passed, 1 skipped**; `audit_f_test.dart` covers typed preferences and `NoServerClient`. User-reported fixes folded in: completed-row right swipe reopens, completed rows reject the tomorrow swipe, armed reminders collapse behind a disclosure. CI `47314316251` and release `47314323330` succeeded.

**Release:** [Odot v1.7.5](https://github.com/driftywinds/odot/releases/tag/v1.7.5); notes updated through the release-notes skill.

---

## 2026-12-04 15:10 — Section E: UX and quality of life

**Goal:** Implement audit items 38–45, then ship v1.7.4 through GitHub.

**Decisions/implementation:**
- **Swipe:** task rows are dismissible horizontally — right completes with haptic feedback and Undo; left moves to tomorrow with Undo. The existing long-press menu still handles delete.
- **Accessibility:** completion circles announce priority; tap targets are 48dp; appearance text scaling now composes with the platform scaler via `TextScaler.clamp` instead of flattening it.
- **Localisation:** added `gen-l10n` infrastructure with ARB files for the parser's seven languages (en/de/es/fr/it/nl/pt), Material delegates, and localised bottom navigation, FAB and Settings title.
- **Sync chip:** compact AppBar chip (Offline / waiting / rejected / synced) opens a detail sheet with pending, last sync, rejected reason, quarantine count and Retry now.
- **Reminders:** visible battery-optimisation/battery-settings link already existed; added a per-priority reminder filter and the full armed-reminder list.
- **Backup:** local JSON backup/restore in Settings, including attachment bytes; a Home nudge when a local-only account has no backup in 30 days.
- **Lock:** FLAG_SECURE/lock delay from Section B, plus an Android app shortcut that opens `odot://lock` and locks immediately.
- **Home details:** `super.initState()` is first; the sync chip shows the locked state.

**Validation:** `dart analyze lib test` clean; full suite **715 passed, 1 skipped**. Generated l10n files and `l10n.yaml` are committed. First build exposed literal shortcut labels and regenerated l10n deprecation infos; fixed with string resources and an l10n header. CI `47308546266` and release `47308555310` then succeeded.

**Release:** [Odot v1.7.4](https://github.com/driftywinds/odot/releases/tag/v1.7.4); notes updated through the release-notes skill.

---

## 2026-12-04 14:40 — Section D: performance

**Goal:** Implement audit items 31–37, then ship v1.7.3 through GitHub.

**Decisions/implementation:**
- **Theme rebuild:** cache `AppThemes` behind an appearance signature; sync/pending notifications no longer rebuild both ThemeData trees.
- **Entity cache:** `OtdaDb.entities` caches decoded maps by entity and invalidates on every field write/apply/purge. `maxTs` gets a `fields_ts` index (DB v3).
- **Reseed cost:** one batched `queueExistingFields` transaction replaces one insert per field.
- **Clock:** `next()` is serialized and persists `clock.last` before advancing memory, so concurrent ticks are distinct and survive a kill.
- **Home load:** eight independent reads start together; removed the per-record debug loop.
- **Polling:** one-shot 30s timer with exponential backoff to 5 minutes; background pauses polling/live and resume restarts both.
- **Outbox:** `sent` is a `Set<String>` (O(1) skip), not a list scan.

**Validation:** `dart analyze lib test` clean; full suite **715 passed, 1 skipped**; new `audit_d_test.dart` covers cache invalidation and concurrent clock persistence. CI `47302910350` and release `47302918650` succeeded.

**Release:** [Odot v1.7.3](https://github.com/driftywinds/odot/releases/tag/v1.7.3); notes updated through the release-notes skill.

---

## 2026-12-04 14:05 — Section C: E2EE cost and transport hardening

**Goal:** Implement audit items 28–30 (C1 skipped), and rename the deep-link scheme to `odot://`.

**Decisions/implementation:**
- Local replica decryption now runs in worker isolates in 250-row chunks; only successful plaintext rows return, DB writes/progress stay on the main isolate.
- Attachment encrypt/decrypt runs in `Isolate.run` with a 64 MB cap (encrypted envelope allowance) and a size check on download; hashing uses `package:crypto` instead of a second PointyCastle SHA-256 path.
- Cleartext HTTP remains accepted only for local/private hosts, now with a visible warning in the credential step and explicit `usesCleartextTraffic="true"`; public servers still require HTTPS.
- Deep links, widget intents, notification/rearm links and manifest filters now use **`odot://`** / `odot-widget://`; package id/storage keys stay `com.dw.otda`.

**Validation:** `dart analyze lib test` clean; attachment/file-crypto/e2ee-replica/crypto tests passed (22 tests). C1 untouched. CI `47299953622` and release `47299967240` succeeded.

**Release:** [Odot v1.7.2](https://github.com/driftywinds/odot/releases/tag/v1.7.2); notes updated through the release-notes skill.

---

## 2026-12-04 13:20 — Section B: reminders, widget and Android

**Goal:** Implement audit items 16–26, then ship v1.7.1 through GitHub.

**Decisions/implementation:**
- **Reminder reach:** 14-day window, 400 Android / 60 iOS cap. Added `ReminderRearmReceiver` + `ReminderRearmScheduler`: a daily inexact AlarmManager pass plus BOOT/TIMEZONE/package-replaced triggers wakes the Dart background isolate through `otda://refresh`.
- **Scheduling cost:** `DebugLog` buffers lines and flushes once; armed lines are verbose-only; plan signatures skip unchanged notifications; settings are read once per re-arm; shade cleanup walks active notifications by payload instead of hashing every task/day.
- **Time zone:** fallback to UTC is now visible as a Settings warning and `lastError`.
- **Exact alarms:** removed the restricted `SCHEDULE_EXACT_ALARM` permission; alarm-clock mode remains the default and the existing exact/inexact fallback covers the rest.
- **Widget:** tap commits run off the main thread, `markRefreshing` uses `apply`, style reads use typed prefs instead of copying `prefs.all`.
- **Privacy/app lock:** documented local plaintext and widget snapshot limits; added FLAG_SECURE via the Android channel, selectable lock delay (immediate/30s/1m/5m), and hide-in-recents setting.
- **Release safety:** tag/workflow-dispatch builds now fail if the keystore is missing instead of falling back to debug signing.
- **Receiver safety:** `otda://` host/path validation; completion broadcasts are ignored while app lock is enabled.

**Validation:** `dart analyze lib test` clean; full suite **713 passed, 1 skipped** before cleanup. Local build artifacts removed on request; build verification is via GitHub. First Android build exposed a Kotlin `Thread {}` lambda syntax error; fixed, CI `47296122618` then passed and release `47296130084` succeeded.

**Release:** [Odot v1.7.1](https://github.com/driftywinds/odot/releases/tag/v1.7.1); notes updated through the release-notes skill.

---

## 2026-12-04 12:40 — Audit remediation train (Sections A–G)

**Goal:** Fix all 59 items in `Odot_review_2026-12.md` except C1 (v2 E2EE writes), one tagged release per section, starting at v1.7.0.

**Decisions:**
- One section = one commit + one `v1.7.x` tag + one Release workflow run. No section starts until the previous build is green and its notes are updated.
- C1/item 27 is the only item intentionally skipped.
- Pragmatic implementations are acceptable where the audit asks for a policy or UX capability, but every item must have code, a test, or a documented decision — not a silent omission.

**Section A — correctness (items 1–15):**
- Reseed now forces another page before completeness; regression test pins the cursor re-read.
- Malformed/undecryptable ops are quarantined and skipped; rejected ops are recorded with their reason instead of vanishing.
- API timeouts cover body reads, the event stream has an idle watchdog, overlapping exchanges share one future, and a generation reseed cannot claim a half-empty copy.
- Idempotency-Key is sent, sub-path base URLs are preserved, cookies parse Max-Age/Expires, device ids use UUID v4, clock observations beyond +24h are ignored, and DB v2 adds upgrade/index/quarantine/rejected tables.
- Multi-field writes are transactional; sign-out warns about unsynced changes and 401s confirm via `/auth/me` before showing session-expired.

**Validation:** `dart analyze lib test` clean; full suite **713 tests passed, 1 skipped**; new `audit_a_test.dart` covers reseed, poison ops, clock cap, cookies, idempotency, sub-paths and in-flight coalescing.

**Release:** [Odot v1.7.0](https://github.com/driftywinds/odot/releases/tag/v1.7.0) — release `47289129281`; notes updated through the release-notes skill; APKs/AAB verified.

---

## 2026-12-04 07:05 — OpenTodo 1.14.0 compatibility check

**Goal:** Check whether OpenTodo 1.14.0 needs an Odot change and move the documented target to 1.14.0.

**Decisions:**
- Fetched the v1.14.0 release notes and compared `docs/openapi.json` against v1.13.3: 311 paths in both, no added/removed paths, no changed operations, no schema additions/removals. The only schema delta is the new `Error.code` example `note_ahead`.
- 1.14 has no migration and no new setting. Odot's notes editor writes `description`; it does not replace `notes_doc` through the REST/MCP note route, so `note_ahead` is outside its sync path.
- Theme-link import/paste and rich-note repairs remain upstream web/API features, not compatibility breaks. Added the theme library to the feature-gap list.
- Updated README target and `docs/IMPACT.md` current status/history to 1.14.0, supported through 1.14.x.

**Validation:** upstream v1.14.0 release notes and OpenAPI diff inspected; no app code or tests changed.

**Release:** docs only; no build.

---

## 2026-12-03 12:35 — Real release notes and a reusable skill

**Goal:** Replace v1.6.3’s bare Full Changelog body with notes that describe the widget changes, and make that part of every release.

**Decisions:**
- Release notes describe user-visible additions/changes/fixes since the previous tag; internal refactors, CI-only changes and tests are omitted unless they affect installation or behaviour.
- The GitHub API PATCH by release id is used because PATCH on `/releases/tags/<tag>` returns 404 even though GET works.
- Added the project skill `.dsh/skills/release-notes/SKILL.md`; it triggers after every `v*` Release workflow, collects commits plus WORKLOG context, updates the body, verifies assets and records the result.
- v1.6.3 notes now cover priority-coloured rings/dots, the darker widget surface and the refresh/package-id caveats. Older releases are left as historical.

**Validation:** v1.6.3 body read back from the API; title and assets unchanged. Filled the previous ten releases (`v1.5.6`–`v1.6.2`) from their commits and work-log entries and verified each body through the API.

**Release:** notes updated on [v1.6.3](https://github.com/driftywinds/odot/releases/tag/v1.6.3) and the previous ten releases; docs/skill only, no new build.

---

## 2026-12-03 09:15 — Widget priority rings and darker surface

**Goal:** Make the widget’s completion circles priority-aware like the app and darken the widget background.

**Decisions:**
- The snapshot now carries `priority` (default 4) per task; `WidgetRow.Task` parses it and the native row tints both the open ring and the completed dot from the same fixed palette as `priorityColor()`: P1 `#E5484D`, P2 `#F08A24`, P3 `#3E8BE0`, P4 the theme’s secondary grey.
- Added theme-aware `widget_priority_*` colors and an id on the done dot so `RemoteViews.setInt(..., "setColorFilter", ...)` can recolour it.
- Dark and system-night surfaces moved from `#242424` to `#171717`; light stays white and the background-opacity setting still applies.
- Snapshot test pins priority propagation.

**Validation:** `flutter test test/widget_snapshot_test.dart` passed; local `flutter build apk --debug` passed (Kotlin/RemoteViews compile).

**Release:** [Odot v1.6.3](https://github.com/driftywinds/odot/releases/tag/v1.6.3); CI `47029979756`, release `47029986638`.

---

## 2026-12-03 08:25 — README download badges

**Goal:** Show GitHub download counts beneath the Obtainium and Google Play buttons.

**Decisions:** Use the same shields.io badge URLs as scrobr, pointed at `driftywinds/odot` and its releases pages; keep the existing install badges unchanged.

**Validation:** inspected README markup.

**Release:** docs only.

---

## 2026-12-03 08:15 — Play closed-test install instructions

**Goal:** Tell Play Store testers exactly how to join the test and install Odot.

**Decisions:**
- README’s Install section now leads with the two-step Google Group → Play testing flow, using the same Google account, and keeps Obtainium/source as alternatives.
- The durable copy lives in `docs/play-listing.md` under **Closed testing access**; `docs/releasing.md` links to it for maintainers handing out access.
- Both the group email and the public group URL are given; the package id stays `com.dw.otda`.

**Validation:** docs link check by inspection.

**Release:** docs only, no build.

---

## 2026-12-02 20:25 — Publish APKs before the AAB

**Goal:** Make each release’s APKs downloadable as soon as the APK build finishes, then add the AAB to the same prerelease after it builds.

**Decisions:**
- The APK build is followed immediately by the GitHub prerelease publish, before the AAB build. The upload-artifact step moved after the publish so it cannot delay access.
- The AAB build then publishes into the existing release with `softprops/action-gh-release`; no second release is created. Release notes are generated on the first publish only.
- The prerelease remains a prerelease after the AAB is attached, matching the previous release policy.

**Workflow:** APKs → prerelease → APK artifact → AAB → AAB artifact → add AAB to release.

**Trajectory:**
- [x] Rewrite the release workflow
- [x] Validate YAML/diff
- [x] Push and verify v1.6.2 partial release timing

**Validation:** `v1.6.2` release run `46907654652`; APK assets appeared while the run was still in progress, and the AAB was attached to the same prerelease. The workflow completed successfully.

**Release:** [Odot v1.6.2](https://github.com/driftywinds/odot/releases/tag/v1.6.2), tag `v1.6.2`.

---

## 2026-12-02 20:10 — Use the white launcher mark in-app

**Goal:** Replace the remaining dark in-app logo shown on onboarding, About and the other brand marks.

**Decisions:**
- `BrandMark` now renders `assets/app-icon.png` directly instead of drawing a dark tile around the bare check. That makes onboarding, About, MFA and sync-gate marks match the launcher exactly.
- `assets/logo.png` is replaced with the same white icon so no stale dark asset remains, even though `BrandMark` no longer reads it.
- Fingerprint prompt was already correct and was not touched.

**Validation:** `dart analyze lib test` clean.

**Release:** [Odot v1.6.1](https://github.com/driftywinds/odot/releases/tag/v1.6.1) shipped; CI `46905212054`, release `46905225107`.

---

## 2026-12-02 19:35 — Widget title, offline sync chrome, white icon

**Goal:** Remove the last OTDA widget title, hide refresh/sync affordances for local accounts, and apply the new white app icon everywhere; start the v1.6.x line.

**Decisions:**
- The widget header’s fallback text lived in Kotlin (`snapshot.name.ifBlank { "OTDA" }`), not the XML; changed both that and the widget config title to Odot.
- Local accounts hide the top-right sync button, disable `RefreshIndicator` through its notification predicate, and suppress the “synced just now” line. The gesture is not merely a no-op.
- Rendered `assets/app-icon.svg` (white background, green check) with `@resvg/resvg-js`: 512 README icon, Android legacy/round/adaptive foreground densities, and every iOS AppIcon size. Set the adaptive background to white; circular Android round icons were masked from the 512 render.
- Restored `assets/logo.png` (the in-app brand mark) because the adaptive foreground’s safe-zone scale makes it too small for the 44px mark; the launcher/README icon is the changed asset.

**Workflow:** Fix Kotlin label sources, gate sync UI on `isLocalOnly`, regenerate icon assets, analyze, test, then tag **v1.6.0** (first of the v1.6.x line).

**Trajectory:**
- [x] Widget header/config title
- [x] Disable pull-to-refresh, sync button and sync line offline
- [x] Regenerate launcher, adaptive and iOS icons from the new SVG
- [x] Analyze and targeted tests
- [x] Full suite and v1.6.0 GitHub build

**Validation:** `dart analyze lib test` clean; full suite passed 706 tests (1 skipped).

**Release:** `v1.6.0` built successfully (CI `46900835132`, release `46900848611`):
https://github.com/driftywinds/odot/releases/tag/v1.6.0

---

## 2026-12-02 19:46 — Offline chrome and sidebar version

**Goal:** Hide sync chrome for local accounts and show Odot’s version in the sidebar instead of the missing server version.

**Decisions:**
- Pull-to-refresh is disabled by `RefreshIndicator.notificationPredicate`, not by leaving a no-op refresh that still animates. The top-right sync button is removed while local, and the “synced …” line is suppressed.
- The sidebar reads `PackageInfo.version` and shows `Odot <version>` while local; the normal `OpenTodo <server version>` line returns after sign-in.
- The local sidebar card has no sign-out action; Settings carries “Sign in to sync” and the offline account explanation.

**Validation:** `dart analyze lib test` clean; full suite passed 706 tests (1 skipped).

**Release:** part of `v1.6.0`; shipped.

---

## 2026-12-02 19:00 — Offline mode, local sign-in choices, Odot rename

**Goal:** Make the app usable without an OpenTodo server, let a local account join a server without losing control of its data, allow an account to be removed and kept locally, and rename the app to Odot without changing the package id.

**Decisions:**
- A local account is a normal `StoredAccount` with `AuthMethod.local`; it uses `otda-local.db` rather than a user-id database. Detaching an online account keeps its existing database file, so local mode is the same replica, not a copy.
- `SyncEngine.localOnly` skips every exchange and the live socket but leaves the outbox intact. Those queued operations become the first push if the person later signs in and chooses merge.
- Local sign-in offers **merge** (push outbox, pull server log) and **replace local** (open the server replica). A third “replace server with this device” is shown disabled: deleting a whole remote account is not an atomic API operation and could destroy shared/other-device data. This is recorded as a deliberate limitation.
- Encryption is disabled while local; app lock and biometrics stay available. This keeps the device lock independent of the server account.
- Renamed the visible app to **Odot**, including widget/release titles, README/docs and platform labels. Package id `com.dw.otda`, bundle id, `otda://` scheme, storage keys and class names stay unchanged to preserve installs, links and data. The GitHub remote moved to `driftywinds/odot`.
- Release asset names moved to `odot-*`; existing `otda-*` assets remain available on older releases.

**Workflow:** Reuse the existing replica and sync engine with a local-only flag; add onboarding and settings entry points; add the local sign-in chooser; hide/disable server-only settings; then rename user-facing strings and verify package ids, tests and builds.

**Trajectory:**
- [x] Offline account, local replica and local engine
- [x] Onboarding “Use the app offline”
- [x] Local sign-in merge/replace choice
- [x] Settings: sign in, use without account, grey encryption, keep app lock
- [x] Odot rename in app, widget, release, README/docs and remote
- [x] Analyze and targeted offline tests
- [x] Full test suite
- [x] Push and GitHub build

**Observed:**
- Global case-insensitive string replacement also touched internal identifiers (`otdaLog`, `OtdaDb`, package ids, notification icon and device prefix); restored those before analysis.
- The repository rename means old release URLs redirect, but the remote is now `https://github.com/driftywinds/odot.git`.
- The first full run had one flaky `task_sheet_test` case; it passed alone and the full suite passed on rerun (706 tests, 1 skipped).
- CI `46893702230` passed; release `46894636577` passed on the first run.

**Validation:** `dart analyze lib test` clean; `flutter test --exclude-tags integration` passed 706 tests (1 skipped).

**Release:** commit `247dc57`; CI `46893702230` succeeded. Tag `v1.5.11` published as **Odot v1.5.11**:
https://github.com/driftywinds/odot/releases/tag/v1.5.11
Assets are `odot-1.5.11-*.apk` and `odot-1.5.11.aab`.

**Result:** Offline accounts, local sign-in merge/replace, detach-to-local, disabled encryption while local and retained app lock are shipped. The app, widget and release are branded Odot; `com.dw.otda`, `otda://`, storage keys and database filenames are unchanged. The “replace server with this device” choice remains deliberately unavailable because no atomic remote-account replacement exists.

---

## 2026-12-02 18:15 — Reorder Done today and widget sections

**Goal:** Put Done today last in Inbox and the widget; in the widget put Today above Overdue and keep Pinned first.

**Decisions:**
- Widget order is now Pinned, Today, Overdue, Tomorrow, This week, Later, Anytime, Done today.
- Inbox order is Pinned, Today, Upcoming, Anytime, Someday, Done today.
- Deadline grouping also puts Done today last; the previous helper had it first.
- Updated the native `SECTION_ORDER` as well as the Dart snapshot builder, because the widget's pending-tap overlay uses it.

**Workflow:** Change both section orders, update the ordering tests/docs, run analyze and the full suite, then push and build through GitHub.

**Trajectory:**
- [x] Reorder widget sections and native overlay order
- [x] Reorder Inbox sections, including deadline grouping
- [x] Update tests and widget docs
- [x] Analyze and run the full test suite
- [x] Push and run GitHub build

**Validation:** `dart analyze lib test` clean; `flutter test --exclude-tags integration` passed 704 tests (1 skipped).

**Release:** commit `9edc46f`; CI `46884609876` succeeded. The first release run
`46885423978` failed on a transient Gradle Maven resolution (`commons-codec`,
`javawriter`, `jsr305` missing); rerunning the failed job succeeded. Tag `v1.5.10`
published with universal/per-ABI APKs and the AAB:
https://github.com/driftywinds/OTDA/releases/tag/v1.5.10

---

## 2026-12-02 17:05 — OpenTodo 1.13 parity slice and v2 encryption plumbing

**Goal:** Add complete Loop/next-action scope to the roadmap, implement deadline
grouping and quick filters, add read plumbing for OpenTodo's `enc:v2:` ciphertexts,
then build through GitHub rather than locally.

**Decisions:**
- Quick filters follow OpenTodo's exact contract: one synced `user_prefs.quick_filters`
  string; comma-separated ids; `-` hides an entry; missing ids append shown; unknown
  ids are preserved on write. Rejected a device-only order because the upstream value
  is account-synced.
- The active quick filter and deadline grouping are per-device presentation state,
  stored under `ui.*` meta. The *layout* is synced; the active choice is not.
- Deadline grouping uses `Task.deadline`, not `due`, and is offered in Inbox, Today
  and project lists. Upcoming keeps its existing day grouping.
- `enc:v2:` lands as read-only plumbing: parse the 8-byte timestamp, require it to
  equal the operation timestamp, use the v2 AAD, and keep writing `enc:v1:`. Rejected
  switching writes before OpenTodo does.
- Build/release is a GitHub workflow run, not a local Gradle build, per the user's
  clarification.
- Added the project skill `.dsh/skills/work-log/SKILL.md`; this file is the live
  record it maintains.

**Workflow:**
- Read OpenTodo 1.13 schema and the web quick-filter/format code.
- Implement pure list-option helpers, wire the view-options sheet, add tests.
- Add v2 crypto helpers and tests from OpenTodo's vectors, then document.
- Add the full Loop/next-action roadmap milestone.
- Run analyze and the test suite, push, then run the GitHub workflow/release.

**Trajectory:**
- [x] Locate OpenTodo 1.13 API and quick-filter contract
- [x] Add work-log skill and this entry
- [x] Roadmap: full Loop/next-action milestone
- [x] Implement deadline grouping
- [x] Implement quick filters and layout editor
- [x] Implement `enc:v2:` read plumbing and docs
- [x] Analyze, test, push, run GitHub build
- [ ] GitHub CI/release result and test APK

**Observed:**
- Upstream quick-filter contract is `user_prefs.quick_filters`: ids in order,
  comma-separated, `-` hides, missing ids append shown, unknown ids kept on write.
- `enc:v2` uses `stamp(8, big-endian) || nonce(12) || sealed+tag`, with AAD
  `"opentodo/e2ee/v2\0" + entity + "\0" + entityId + "\0" + field + "\0" + stamp`.
- OpenTodo's own apps still write v1; OTDA therefore reads v2 but keeps writing v1.
- While extracting DSH documentation, `README.md` and `index.js` were accidentally
  written into the repo root. Restored README from HEAD and removed index.js before
  any commit; no user content lost.

**Validation:** `dart analyze lib test` clean; `flutter test --exclude-tags integration`
passed 704 tests (1 skipped). GitHub CI run `46875144369` succeeded; release
workflow `46876152166` succeeded.

**Release:** commits `5a3f4f0` (views), `30b69e9` (E2EE v2), `6ae8e3f` (docs/skill).
Pushed to `main`/`master`; tag `v1.5.9` published at
https://github.com/driftywinds/OTDA/releases/tag/v1.5.9 with universal, per-ABI
APKs and the AAB.

**Result:** Deadline grouping and duration quick filters are usable; the custom
quick-filter query step remains open. `enc:v2` is read-safe and documented, but
writes deliberately stay v1. The full Open Loops/Next milestone is in the roadmap,
not implemented.
