<p align="center">
  <img src="assets/app-icon.png" alt="Odot" width="120">
</p>

# Odot

**A local-first task manager for [OpenTodo](https://github.com/OpenTodoApp/OpenTodo), with your data on your own server — or on no server at all.**

Odot keeps the server's data model on the device, so every screen works offline
and every device converges. Choose *Use the app offline* on the welcome screen
and sign in later when you want to sync.

<p align="center">
  <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/driftywinds/odot">
    <img src="https://raw.githubusercontent.com/driftywinds/driftywinds/refs/heads/main/Images/custom_badge_obtainium.png"
      alt="Get it on Obtainium" height="75">
  </a>
  <a href="https://play.google.com/store/apps/details?id=com.dw.otda">
    <img src="https://raw.githubusercontent.com/driftywinds/scrobr/main/assets/google-play-badge.png"
      alt="Get it on Google Play" height="75">
  </a>
</p>

<p align="center">
  <a href="https://origintech.live/products/odot" target="_blank">
    <img src="https://origintech.live/badge.svg" alt="Odot — featured on Origin Tech" width="200" height="44">
  </a>
</p>

<p align="center">
  <a href="https://github.com/driftywinds/odot/releases">
    <img src="https://img.shields.io/github/downloads/driftywinds/odot/total?style=for-the-badge&cacheSeconds=3600"
      alt="Total downloads">
  </a>
  <a href="https://github.com/driftywinds/odot/releases/latest">
    <img src="https://img.shields.io/github/downloads/driftywinds/odot/latest/total?style=for-the-badge&cacheSeconds=3600"
      alt="Latest release downloads">
  </a>
  <a href="https://github.com/driftywinds/odot/releases">
    <img src="https://img.shields.io/github/v/release/driftywinds/odot?include_prereleases&style=for-the-badge&label=release"
      alt="Latest release">
  </a>
</p>

<p align="center">
  <img src="assets/readme/hero.png"
    alt="Odot wordmark beside Inbox, Today and Upcoming on Android phones, with the home-screen widget"
    width="100%">
</p>

<p align="center">
  <sub><i>Your tasks, on your server — pinned work, a daily plan and a widget that stays in step.</i></sub>
</p>

## Features

- **Tasks** — projects, sections, labels, priorities, deadlines, start/Someday,
  estimates, energy, subtasks, repeating occurrences and a Trash with restore.
- **Views** — Inbox, Today, Upcoming, Anytime, Someday, History, Search, a month
  calendar and project lists.
- **Sharing** — workspaces, project roles, invitations and public links.
- **Capture** — quick add, reminders, the Android home-screen widget and a
  quick-add popup.
- **Security** — end-to-end encryption, app lock, TOTP two-factor, per-task
  history and JSON/ZIP export.
- **Notes** — Markdown with headings, lists, quotes, code, tables, links and
  tappable checklists.
- **Not planned** — comments, images inside notes, an in-app PDF viewer, note
  public pages, and the device relay; see [out of scope](docs/out-of-scope.md).

`com.dw.otda` · OpenTodo **v1.25.1** (`/api/v1`), compatible with **v1.5.0+** ·
Android and iOS (widget, quick-add popup and exact alarms are Android only).
See [the impact history](docs/IMPACT.md) for the server range.

## Design

Three layers around one local SQLite replica: a repository as the only write
path, field-level last-writer-wins sync, pure logic for the parser, views,
recurrence, reminders and widget snapshot, and thin platform edges.

Read [architecture](docs/architecture.md) for the layers and the Android process
model, and [data model and sync](docs/data-model-and-sync.md) for the conflict
rule.

## Quick add

<p align="center">
  <img src="assets/parser.gif"
    alt="Odot's quick-add sheet highlighting the date, time, priority, project and estimate while a task is typed"
    width="560">
</p>

<p align="center">
  <sub>Type it the way you say it — date, time, priority, project and estimate light up as you go.</sub>
</p>

Type `call Sam tomorrow 3pm p1 #work 30m` and the composer highlights every
piece before anything is saved. The parser runs on the device. [How the parser
works](docs/quick-add-parser.md).

## Screens

<p align="center">
  <a href="assets/readme/overview.png">
    <img src="assets/readme/overview.png"
      alt="Today, Inbox, Upcoming and the workspace drawer across four Android screens"
      width="100%">
  </a>
</p>

<p align="center">
  <sub>Today, Inbox, Upcoming and the workspace drawer — one local replica, every screen in step.</sub>
</p>

<table align="center">
  <tr>
    <td align="center" width="33%">
      <a href="assets/readme/inbox.jpg">
        <img src="assets/readme/inbox.jpg" alt="Inbox with pinned tasks, Done today and the rest of the day" width="220">
      </a>
      <br>
      <sub><b>Inbox</b><br>Everything, in one place</sub>
    </td>
    <td align="center" width="33%">
      <a href="assets/readme/today.jpg">
        <img src="assets/readme/today.jpg" alt="Today with pinned tasks, overdue items, timed tasks and Done today" width="220">
      </a>
      <br>
      <sub><b>Today</b><br>Pinned, overdue and done</sub>
    </td>
    <td align="center" width="33%">
      <a href="assets/readme/upcoming.jpg">
        <img src="assets/readme/upcoming.jpg" alt="Upcoming grouped by Tomorrow, Tuesday, Wednesday and Thursday" width="220">
      </a>
      <br>
      <sub><b>Upcoming</b><br>The days ahead</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <a href="assets/readme/projects.jpg">
        <img src="assets/readme/projects.jpg" alt="The navigation drawer showing projects, views and account actions" width="220">
      </a>
      <br>
      <sub><b>Projects</b><br>Projects and navigation</sub>
    </td>
    <td align="center" width="33%">
      <a href="assets/readme/workspaces.jpg">
        <img src="assets/readme/workspaces.jpg" alt="Workspaces screen showing the Personal workspace and its projects" width="220">
      </a>
      <br>
      <sub><b>Workspaces</b><br>Projects, members and access</sub>
    </td>
    <td align="center" width="33%">
      <a href="assets/readme/settings.jpg">
        <img src="assets/readme/settings.jpg" alt="Settings with account details, two-factor authentication and date preferences" width="220">
      </a>
      <br>
      <sub><b>Settings</b><br>Account, security and dates</sub>
    </td>
  </tr>
</table>

### The widget

<p align="center">
  <a href="assets/readme/widget.webp">
    <img src="assets/readme/widget.webp"
      alt="Odot home-screen widget with Today, Overdue, Tomorrow and This week sections"
      width="300">
  </a>
</p>

<p align="center">
  <sub>Today, overdue and the days ahead — without opening the app.</sub>
</p>

## Documentation

| Guide | What it covers |
| --- | --- |
| [Architecture](docs/architecture.md) | The three layers, the Android process model, and the repository map. |
| [Data model and sync](docs/data-model-and-sync.md) | The local replica, op log, hybrid clock and conflict rule. |
| [Quick-add parser](docs/quick-add-parser.md) | The grammar, examples and how to add a phrase or language. |
| [E2EE v2 envelope](docs/e2ee-v2.md) | Timestamp-bound ciphertexts and the read path. |
| [Reminders](docs/reminders.md) | The pure planner, Android alarms and snooze handling. |
| [Home-screen widget](docs/home-screen-widget.md) | Snapshots, native rendering and tap actions. |
| [Settings](docs/settings.md) | Account preferences versus device-only settings. |
| [Localization](docs/localization.md) | Experimental languages, translation files and [Crowdin translation PRs](docs/localization.md#crowdin-translation-prs). |
| [Play Store testing](docs/play-listing.md#closed-testing-access) | Joining the tester group and installing the Play build. |
| [Sign-in](docs/sign-in.md) | Sessions, API tokens and the platform keystore. |
| [Testing](docs/testing.md) | Local commands, test groups and the integration server. |
| [Diagnostics](docs/diagnostics.md) | Welcome-screen logs and the `ODOT_DIAGNOSTICS` flag. |
| [Releasing](docs/releasing.md) | CI, the release workflow and signing secrets. |
| [iOS (experimental)](docs/ios-experimental.md) | The unsupported sideload IPA: workflow, version mapping and sideloading. |
| [API spec](docs/api-spec.md) | Regenerating the API notes. |
| [OpenTodo impact](docs/IMPACT.md) | Every upstream release and remaining gaps. |
| [Out of scope](docs/out-of-scope.md) | OpenTodo features Odot will never ship — habits, goals, time tracking, calendars, automation, push, advanced collaboration and more. |
| [Work log](WORKLOG.md) · [Roadmap](ROADMAP.md) | Decisions, validation and what comes next. |

## Install

- **Android — Google Play closed test:** join
  [otda-testers@googlegroups.com](https://groups.google.com/g/otda-testers), then
  open [play.google.com/apps/testing/com.dw.otda](https://play.google.com/apps/testing/com.dw.otda),
  tap **Become a tester**, and install from the link shown. Use the same Google
  account for the group and Play.
- **Android — Obtainium:** add the [GitHub repo](https://github.com/driftywinds/odot)
  to [Obtainium](https://github.com/ImranR98/Obtainium) for direct APK updates.
- **iOS — experimental, unsupported:** sideload the `odot-<version>-ios.ipa` from
  the latest release with Sideloadly, AltStore or SideStore; Android is the
  production platform. No support is offered for Apple platforms — see
  [iOS (experimental)](docs/ios-experimental.md). The widget, quick-add popup and
  exact-alarm reminders are Android only.
- **Server (optional):** Odot targets OpenTodo **v1.25.1** and supports core
  task sync from **v1.5.0**. Use a session or a token that permits account
  sync. Workspace-only tokens cannot sync. See [compatibility notes](docs/IMPACT.md#current-status)
  for version requirements, saved filters and encryption on older builds.
  Without a server, the local replica is the whole app.

## Privacy

Odot collects nothing: no analytics, no ads, no crash reporting, and no server of
ours. Your tasks go only to the OpenTodo server you sign in to. The full policy
is [PRIVACY.md](PRIVACY.md).

## License

Odot is free software under the **GNU Affero General Public License, version 3 or
later** (`AGPL-3.0-or-later`). See [LICENSE](LICENSE) for the full text.

Because Odot is AGPL-licensed, if you modify it and let other people use that
modified version over a network, you must offer them the corresponding source
under the same license.

Odot builds on [OpenTodo](https://github.com/OpenTodoApp/OpenTodo)'s data model
and API. It bundles [Yjs](https://github.com/yjs/yjs) and
[lib0](https://github.com/dmonad/lib0) (MIT, see
[NOTICE](assets/yjs/NOTICE.md)) and the [Allo](https://github.com/joshpuckett/allo)
variable font (SIL OFL 1.1, see [OFL](assets/fonts/OFL.txt)).
