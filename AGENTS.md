# AGENTS.md

## Agent skills

### Issue tracker

Issues live in GitHub Issues on `driftywinds/odot`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context. See `docs/agents/domain.md`.

## Agent workflow

Every task is one work item with one owner and one verification path. The owner
may be a single agent or a lead with subagents; the loop does not change.

### Roles

- **Lead** — owns the goal, scope, plan, integration and final answer. The lead
  merges and decides whether a release is needed.
- **Builder** — implements on one branch or worktree, adds tests, and hands back
  proof. A builder does not merge its own change.
- **Reviewer** — read-only. Checks the diff against the plan and this file. When
  no second agent is available, the lead re-reads the final diff in this role.
- **Release owner** — bumps the version, dispatches the release workflow,
  rewrites the notes and verifies the assets.

One agent may hold several roles. The lead always owns the final answer.

### The loop

```mermaid
flowchart LR
  I[Intake] --> R[Recon] --> P[Plan] --> B[Build] --> V[Prove]
  V -->|red| B
  V --> C[Review]
  C -->|changes| B
  C --> L[Land] --> W[Record]
  L -->|release| Rel[Release] --> W
```

### Stages

| Stage | Do | Done when |
| --- | --- | --- |
| **Intake** | Restate the goal in one sentence. Check version, HEAD and working tree. Pick the lane. Name the owner. | Goal, lane and owner are written down. |
| **Recon** | Read this file, `PRIVATE_AGENTS.md`, the newest `WORKLOG.md` entries and the relevant docs. Find the existing pattern before inventing one. List the files, APIs and tests you expect to touch. | Touchpoints and unknowns are listed; no edit has started. |
| **Plan** | Choose the smallest reversible change. Name the test or read-back that will prove it. Decide what is out of scope. Start the work-log entry. | Plan and proof are written; rollback is obvious. |
| **Build** | Branch or worktree. Implement, add or update tests, run the formatter. Keep unrelated cleanups out. | Diff is scoped and tests cover the change. |
| **Prove** | Run the cheapest checks locally, then the real gate: the PR's `analyze-and-test` job, a live-server read-back for data, or both. Treat an unrun claim as a hypothesis. | Green checks, or an explicit, documented exception. |
| **Review** | Compare the diff with the plan and this file. Check error paths, permissions, encryption, offline behaviour and docs. | Approved, or a concrete change list. |
| **Land** | Squash-merge, delete the branch, sync `master`. The lead integrates the final diff. | `master` contains the change and the tree is clean. |
| **Record** | Finish `WORKLOG.md`: goal, decisions with reasons, validation, release. Update `docs/IMPACT.md` and `README.md` when the server target or contract changed. | The entry explains what shipped and how it was proved. |
| **Release** | Bump semver, commit on `master`, dispatch the release workflow, poll it, rewrite the notes, verify assets and the prerelease flag. | Release URL, assets and checksum exist; notes describe user-visible changes. |

### Lanes

| Lane | Path |
| --- | --- |
| **Code** | Branch → PR → CI (format, analyze, tests) → review → squash-merge. Release only when the user-visible behaviour changed. |
| **Docs** | Branch → PR → format/link checks → merge. A post-merge work-log correction may go direct because it cannot affect the build. |
| **Data / demo** | Back up first, edit through the API, read back the result, record the rule. No repo change unless the data is documented. |
| **Research** | Primary sources, then `docs/IMPACT.md` or a note in the repo. No code. |
| **Release** | Version commit on `master`, workflow dispatch, notes rewrite, asset verification. Keep the prerelease flag unless asked otherwise. |

### Handoff contract

Every handoff — to a reviewer, a subagent or the next session — carries:

```text
Goal:
Scope / non-goals:
Branch + commit:
Files touched:
Proof (commands, CI run, read-back):
Open questions / risks:
Worklog state:
```

A reviewer receives the plan and the diff, not the conversation. A subagent
receives a self-contained task and returns the same contract.

### Rules

- One owner, one branch, one verification path. Parallel work only on
  independent files or areas; the lead integrates and reviews the final diff.
- Read before writing. Prefer the smallest change that fully solves the stated
  problem.
- Test the failure mode, not just the happy path.
- Evidence over assertion: a claim without a run, a read-back or a CI result is
  a hypothesis.
- Keep secrets in `PRIVATE_AGENTS.md` or `.tmp/`; keep them out of commits,
  logs, release notes and screenshots.
- Verification is CI, never a local Flutter build. Use a PR so `ci.yml` actually
  runs.
- **A PR's gate is `analyze-and-test`.** Wait for that job only. The
  `android-build` job runs on the same PR in parallel and is not waited on: a
  failure surfaces in the PR on its own, and blocking every review on a
  multi-minute APK build wastes the turn. Never merge past a *known* red build.
- **Android is the production line; iOS is experimental and unsupported.**
  Never change the Android build path, `ci.yml`'s `android-build` job or
  `release.yml` to serve iOS. The iOS IPA is built by
  `.github/workflows/release-ios.yml` on `workflow_dispatch` only, is sideloaded
  and never reaches the App Store. Do not add first-party iOS work, iOS fixes for
  third parties or an iOS CI gate unless someone explicitly asks for it. See
  `docs/ios-experimental.md`.
- The work log is part of done, not cleanup.
- Stop and ask for irreversible or product decisions: releases, supported-server
  range, data deletion, credentials, destructive git. Proceed with a documented
  assumption for reversible work inside the stated goal.

### Definition of done

- [ ] The stated goal is met and no unrelated change rode along.
- [ ] Tests, format and CI are green, or the exception is written down.
- [ ] The work log records the decisions and the proof.
- [ ] `IMPACT.md` / `README.md` are updated if the upstream target changed.
- [ ] The change is merged, and the release decision is explicit.
- [ ] The final answer states what shipped, how it was verified, and what remains.
