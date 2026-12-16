# Reminders

```mermaid
flowchart LR
  Tasks[replica tasks + snoozes] --> P[planReminders<br/>pure]
  P -->|"≤ 48, next 3 days"| D[diff against OS]
  D --> OS[Android alarms<br/>via flutter_local_notifications]
  OS -->|Complete / Snooze buttons| BG[background isolate → Repo]
```

- `planner.dart` is pure: every open occurrence in a 3-day window that is still
  ahead becomes a `PlannedReminder`. A task with a date but no time uses a
  default (09:00, configurable). Wall-clock times are built in the device's time
  zone, so 9:00 stays 9:00 across a daylight-saving change. The id is a stable
  31-bit hash of `taskId|day`, so the same occurrence replaces the same alarm.
- A relative reminder with `repeat_minutes` (15..1440) fires again every that
  many minutes after its current occurrence's reminder while the task is open
  (OpenTodo's repeating-reminders). The reminder editor's "Remind again" row
  offers Off, every 15/30 minutes and every hour/2 hours/4 hours; any other
  stored interval is kept as its own choice. Odot has no server push, so the
  chain is armed ahead within the planning window and the same notification
  budget as every other reminder, occurrence reminders first; completing,
  deleting or snoozing the task re-plans from the new state. Each repeat fire
  has its own alarm id but keeps the occurrence's `taskId|day` payload, so
  Complete and Snooze act on that occurrence.
- `ReminderService.rearmFrom(repo)` is the **only** thing that schedules
  anything; calls queue up so a re-arm requested during another is not lost.
- Snoozes are a per-device decision and are **never synced**.
- Settings → Notifications shows permission, exact-alarm and battery state, and
  has test buttons and a copyable debug log.
