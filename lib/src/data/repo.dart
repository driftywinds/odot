import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../api/api_exception.dart';
import '../quickadd/rule.dart' as rules;
import '../util/log.dart';
import 'clock.dart';
import 'db.dart';
import 'kept.dart';
import 'models.dart';
import 'note_appends.dart';
import 'rich_notes.dart';
import 'series.dart';
import 'server_version.dart';
import 'sync_engine.dart';

/// Reads the replica and writes through it: every change is a field write plus
/// a queued op, so it works offline and syncs later.
class Repo {
  Repo({required this.db, required this.clock, required this.engine});

  final OdotDb db;
  final HybridClock clock;
  final SyncEngine engine;

  Future<List<Task>> tasks() async {
    final rows = await db.entities('task');
    // A project in the Trash hides its tasks: they keep their project_id, and
    // restoring the project (one field) brings them back. Filtering here keeps
    // Today, reminders and the widget honest without touching the rows.
    final projects = await db.entities('project', includeDeleted: true);
    final trashed = {
      for (final project in projects)
        if (project['deleted_at'] != null) project['id'] as String,
    };
    return withoutKept([
      for (final row in rows)
        if (row['project_id'] == null || !trashed.contains(row['project_id']))
          Task(row['id'] as String, row),
    ]);
  }

  Future<List<Project>> projects() async => onePerName(
    (await db.entities('project')).map((e) => Project(e['id'] as String, e)),
  );

  /// Every project, tombstones included, for the Trash view.
  Future<List<Project>> allProjects() async => onePerName(
    (await db.entities(
      'project',
      includeDeleted: true,
    )).map((e) => Project(e['id'] as String, e)),
  );

  /// One project per workspace and name.
  ///
  /// A project that came back under a second id would otherwise appear twice in
  /// the picker, the sidebar and the workspaces list. The surviving row is the
  /// live one if any copy is live, else the oldest, so the id the rest of the app
  /// already points at stays the visible one.
  static List<Project> onePerName(Iterable<Project> projects) {
    final byKey = <String, Project>{};
    for (final project in projects) {
      final key = _nameKey(project.workspaceId, project.name);
      final seen = byKey[key];
      byKey[key] = seen == null ? project : _preferred(seen, project);
    }
    return byKey.values.toList();
  }

  static String _nameKey(String? workspaceId, String name) =>
      '${workspaceId ?? ''}\u0000${name.trim().toLowerCase()}';

  static Project _preferred(Project a, Project b) {
    if (a.isDeleted != b.isDeleted) return a.isDeleted ? b : a;
    return a.createdAt <= b.createdAt ? a : b;
  }

  /// Every stored project row, as text for the diagnostics copy.
  ///
  /// Deliberately raw: the point is to tell "one row rendered twice" from "two
  /// rows with two ids", so this reads the field rows directly and counts the
  /// distinct names beside them.
  Future<String> debugProjectRows() async {
    final rows = await db.entities('project', includeDeleted: true);
    final projects = [
      for (final row in rows) Project(row['id'] as String, row),
    ];
    final out = StringBuffer('--- project rows ---\n')
      ..writeln('rows: ${projects.length}')
      ..writeln('distinct names: ${onePerName(projects).length}')
      ..writeln('pending ops: ${await db.outboxCount()}');
    for (final project in projects) {
      out.writeln(
        '  id=${project.id} name="${project.name}" '
        'workspace=${project.workspaceId ?? '-'} '
        'created=${project.createdAt} deleted=${project.isDeleted}',
      );
    }
    return out.toString();
  }

  /// Deleted tasks, newest deletion first.
  Future<List<Task>> trashedTasks() async {
    final rows = await db.entities('task', includeDeleted: true);
    final tasks = [
      for (final row in rows)
        if (row['deleted_at'] != null) Task(row['id'] as String, row),
    ];
    tasks.sort((a, b) => _deletedAt(b.raw).compareTo(_deletedAt(a.raw)));
    return tasks;
  }

  /// Deleted projects, newest deletion first.
  Future<List<Project>> trashedProjects() async {
    final projects = [
      for (final project in await allProjects())
        if (project.isDeleted) project,
    ];
    projects.sort((a, b) => _deletedAt(b.raw).compareTo(_deletedAt(a.raw)));
    return projects;
  }

  static int _deletedAt(Map<String, Object?> raw) {
    final value = raw['deleted_at'];
    return value is num ? value.toInt() : 0;
  }

  Future<List<Label>> labels() async =>
      (await db.entities('label'))
          .map((e) => Label(e['id'] as String, e))
          .toList();

  /// The live sections of a project, in board order.
  Future<List<Section>> sections(String projectId) async {
    final rows = await db.entities('section');
    return [
      for (final row in rows)
        if (row['project_id']?.toString() == projectId)
          Section(row['id'] as String, row),
    ]..sort((a, b) => a.position.compareTo(b.position));
  }

  /// The live attachments of a task, oldest first.
  Future<List<Attachment>> attachments(String taskId) async {
    final rows = await db.entities('attachment');
    final out = [
      for (final row in rows)
        if (row['task_id']?.toString() == taskId && row['deleted_at'] == null)
          Attachment(row),
    ];
    out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return out;
  }

  /// Every live attachment, for the lifecycle's file guard.
  Future<List<Attachment>> allAttachments() async {
    final rows = await db.entities('attachment');
    return [
      for (final row in rows)
        if (row['deleted_at'] == null) Attachment(row),
    ];
  }

  /// Creates an entity from a field map, one op per field. Used for an
  /// attachment row, whose fields are all known at creation.
  Future<void> createEntity(
    String entity,
    String id,
    Map<String, Object?> fields,
  ) async {
    await db.putFields(entity, id, fields, await clock.next(), engine.device);
  }

  /// The workspaces the sync exchange last reported, in the server's order.
  Future<List<Workspace>> workspaces() async {
    final raw = await db.meta('sync.workspaces');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry is Map) Workspace(entry.cast<String, dynamic>()),
      ];
    } on FormatException {
      return const [];
    }
  }

  /// The shared projects the sync exchange last reported, with roles and
  /// members. A personal project has no entry.
  Future<List<ProjectMembership>> memberships() async {
    final raw = await db.meta('sync.memberships');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry is Map) ProjectMembership(entry.cast<String, dynamic>()),
      ];
    } on FormatException {
      return const [];
    }
  }

  Future<ProjectMembership?> membershipFor(String projectId) async {
    for (final membership in await memberships()) {
      if (membership.projectId == projectId) return membership;
    }
    return null;
  }

  /// The account's own preferences: one synced row per account under `me`
  /// (`date_format`, `week_start`, `language`, `row_layout`, …). Absent fields
  /// mean "follow the device", as the server's defaults do.
  Future<Map<String, Object?>> userPrefs() async =>
      await db.entity('user_prefs', 'me') ?? <String, Object?>{'id': 'me'};

  Future<void> setUserPref(String field, Object? value) =>
      setField('user_prefs', 'me', field, value);

  /// Pinned task ids are device-local: a meta row, not a synced task field. They
  /// survive sync and restart, and never touch another device.
  static const _pinnedKey = 'ui.pinned_tasks';

  Future<Set<String>> pinnedTaskIds() async {
    final raw = await db.meta(_pinnedKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List)
        return {
          for (final id in decoded)
            if (id is String) id,
        };
    } on Object {
      // A damaged local preference means "nothing pinned", never a failed list.
    }
    return <String>{};
  }

  Future<void> setPinned(String taskId, bool pinned) async {
    final ids = await pinnedTaskIds();
    final changed = pinned ? ids.add(taskId) : ids.remove(taskId);
    if (!changed) return;
    await db.setMeta(_pinnedKey, jsonEncode(ids.toList()));
  }

  /// Drops pins whose task is no longer open/live (for example completed on
  /// another device). The app calls this when it reloads its task list.
  Future<void> replacePinned(Set<String> ids) async {
    await db.setMeta(_pinnedKey, jsonEncode(ids.toList()));
  }

  /// The id of the label with this name (case-insensitive), creating it when it
  /// does not exist yet — what the web app does when a quick-add line names a
  /// label that is not there.
  Future<String> ensureLabel(String name) async {
    final wanted = name.trim();
    final existing = await labels();
    for (final label in existing) {
      if (label.name.toLowerCase() == wanted.toLowerCase()) return label.id;
    }
    final id = newId();
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.putFields(
      'label',
      id,
      {'name': wanted, 'created_at': now, 'position': now.toDouble()},
      ts,
      engine.device,
    );
    return id;
  }

  /// Turns the names a quick-add line produced into label ids.
  Future<List<String>> resolveLabelNames(Iterable<Object?> names) async {
    final ids = <String>[];
    for (final raw in names) {
      final name = raw is Map
          ? (raw['name']?.toString() ?? '')
          : (raw?.toString() ?? '');
      if (name.trim().isEmpty) continue;
      ids.add(await ensureLabel(name));
    }
    return ids;
  }

  Future<Task?> task(String id) async {
    final row = await db.entity('task', id);
    return row == null ? null : Task(id, row);
  }

  /// New task with the same defaults the server applies, so it looks right
  /// before the first exchange.
  Future<Task> createTask(
    String title, {
    String? projectId,
    Map<String, Object?> extra = const {},
  }) async {
    final id = newId();
    final creator = engine.localOnly ? null : await taskCreator(db);
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    final fields = <String, Object?>{
      'title': title.trim(),
      'created_by': ?creator,
      'created_at': now,
      'position': now.toDouble(),
      'priority': 4,
      'labels': const <String>[],
      'blocked_by': const <String>[],
      'project_id': projectId,
      for (final entry in extra.entries)
        if (entry.key != 'created_by') entry.key: entry.value,
    };
    await db.putFields('task', id, fields, ts, engine.device);
    return Task(id, {'id': id, ...fields});
  }

  Future<void> setField(
    String entity,
    String entityId,
    String field,
    Object? value,
  ) async {
    final ts = await clock.next();
    await db.putField(entity, entityId, field, value, ts, engine.device);
  }

  /// Sets a task's start date and keeps `start_time` honest (start-time D1): a
  /// date change keeps the time, while clearing the date or parking the task in
  /// Someday clears it in the same action.
  Future<void> setStart(Task task, String? start) async {
    final row = await db.entity('task', task.id);
    final hadTime =
        (row?['start_time']?.toString() ?? '').isNotEmpty ||
        (task.raw['start_time']?.toString() ?? '').isNotEmpty;
    final drop = (start == null || start == 'someday') && hadTime;
    await setField('task', task.id, 'start', start);
    if (drop) await setField('task', task.id, 'start_time', null);
  }

  /// Saves a task note through the real Yjs document. The Markdown text is
  /// folded into `notes_doc` under this write's clock and the server-facing
  /// `description` is its projection, so a rich-note client and Odot agree on
  /// the same document instead of racing two representations.
  /// Public entry for a screen that wants pending appends merged before it
  /// reads a note.
  Future<void> foldAppends(String entity, String entityId) =>
      foldPendingAppends(
        db: db,
        clock: clock,
        device: engine.device,
        entity: entity,
        entityId: entityId,
      );

  Future<void> _foldPendingAppends(String entity, String entityId) =>
      foldAppends(entity, entityId);

  /// Saves a note body through the real Yjs document. The Markdown text is
  /// folded into `notes_doc` under this write's clock and the server-facing
  /// `description` is its projection, so every OpenTodo client agrees on the
  /// same document instead of racing two representations.
  Future<void> setNotes(
    String entity,
    String entityId,
    String text, {
    String? existingDoc,
  }) async {
    await _foldPendingAppends(entity, entityId);
    existingDoc ??= (await db.entity(
      entity,
      entityId,
    ))?['notes_doc']?.toString();
    final existing = existingDoc ?? '';
    final ts = await clock.next();
    if (existing.startsWith('enc:')) {
      // The document belongs to a locked/encrypted replica. Do not replace it
      // with a plaintext body; description remains the compatible projection.
      await db.putField(
        entity,
        entityId,
        'description',
        text,
        ts,
        engine.device,
      );
      return;
    }
    String? folded;
    String? projected;
    try {
      folded = await RichNotes.fold(existing, text, ts, engine.device);
      projected = await RichNotes.project(folded);
    } on Object {
      // A platform without the JS bridge keeps the plain-text compatibility path.
      folded = null;
      projected = null;
    }
    await db.putFields(
      entity,
      entityId,
      {'description': projected ?? text, 'notes_doc': ?folded},
      ts,
      engine.device,
    );
  }

  Future<void> setTaskNotes(Task task, String text) =>
      setNotes('task', task.id, text);

  Future<void> setProjectNotes(Project project, String text) =>
      setNotes('project', project.id, text);

  Future<void> setNoteBody(Note note, String text) =>
      setNotes('note', note.id, text);

  Future<List<Note>> notes() async => (await db.entities('note'))
      .where((row) => row['deleted_at'] == null && row['shelved_at'] == null)
      .map((row) => Note(row['id'] as String, row))
      .toList();

  Future<Note?> note(String id) async {
    final row = await db.entity('note', id);
    return row == null || row['deleted_at'] != null ? null : Note(id, row);
  }

  Future<Note> createNote({
    String title = '',
    String text = '',
    String? projectId,
    String? day,
    List<String> labels = const [],
  }) async {
    final id = newId();
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    final fields = <String, Object?>{
      'title': title.trim(),
      'description': text,
      'project_id': projectId,
      'labels': labels,
      'position': now.toDouble(),
      'created_at': now,
      'deleted_at': null,
      'workspace_id': null,
      'template': false,
      'day': day ?? '',
    };
    await db.putFields('note', id, fields, ts, engine.device);
    final note = Note(id, fields);
    if (text.isNotEmpty) await setNoteBody(note, text);
    return note;
  }

  Future<void> setNoteTitle(Note note, String title) =>
      setField('note', note.id, 'title', title.trim());

  /// Moves a standalone note into a project (or out of one with null).
  Future<void> setNoteProject(String noteId, String? projectId) =>
      setField('note', noteId, 'project_id', projectId);

  /// Soft-deletes a standalone note; `notes()` stops listing it.
  Future<void> deleteNote(String noteId) => setField(
    'note',
    noteId,
    'deleted_at',
    DateTime.now().millisecondsSinceEpoch,
  );

  /// The daily note for [day] (`YYYY-MM-DD`), made on first use.
  Future<Note> dailyNote(String day) async {
    final existing = (await notes()).where((n) => n.day == day).firstOrNull;
    return existing ?? await createNote(title: 'Daily note · $day', day: day);
  }

  /// The daily note for [day] if one exists; never creates one.
  Future<Note?> findDailyNote(String day) async =>
      (await notes()).where((n) => n.day == day).firstOrNull;

  /// Queues a wire value while the replica shows [localValue]. The encryption
  /// migration uses it so lists keep plaintext even though the server receives
  /// ciphertext.
  Future<void> queueField(
    String entity,
    String entityId,
    String field,
    Object? wireValue, {
    Object? localValue,
    bool updateLocal = false,
  }) async {
    final ts = await clock.next();
    await db.enqueueField(
      entity,
      entityId,
      field,
      wireValue,
      ts,
      engine.device,
    );
    if (updateLocal)
      await db.setLocalValue(entity, entityId, field, localValue);
  }

  /// The live direct children of a task, in manual order.
  Future<List<Task>> childrenOf(String parentId) async {
    final rows = await db.entities('task');
    final children = [
      for (final row in rows)
        if (row['parent_id']?.toString() == parentId)
          Task(row['id'] as String, row),
    ];
    children.sort((a, b) {
      final byPosition = _position(a).compareTo(_position(b));
      if (byPosition != 0) return byPosition;
      return (a.createdAt ?? 0).compareTo(b.createdAt ?? 0);
    });
    return children;
  }

  static double _position(Task task) => task.position;

  /// A new subtask: the parent's project, priority 4 and no due date, placed
  /// after its last sibling. It exists locally at once, like any other write.
  Future<Task> createSubtask(Task parent, String title) async {
    final siblings = await childrenOf(parent.id);
    final position = siblings.isEmpty ? 0.0 : _position(siblings.last) + 1;
    return createTask(
      title,
      projectId: parent.projectId,
      extra: {'parent_id': parent.id, 'priority': 4, 'position': position},
    );
  }

  /// Direct children progress: completed / total, deleted children count
  /// nowhere. Derived, never stored.
  Future<({int done, int total})> subtaskProgress(String taskId) async {
    final children = await childrenOf(taskId);
    return (
      done: children.where((c) => c.isCompleted).length,
      total: children.length,
    );
  }

  /// The position a new child of [parentId] takes: after the last sibling.
  Future<double> nextChildPosition(String parentId) async {
    final siblings = await childrenOf(parentId);
    return siblings.isEmpty ? 0 : _position(siblings.last) + 1;
  }

  /// Moves a task under another parent, or to the top level. The server's rule
  /// is the same as the web client's: same project, no cycle, no self.
  Future<void> setParent(Task task, String? parentId) async {
    final rows = await db.entities('task');
    final byId = {
      for (final row in rows)
        row['id'] as String: Task(row['id'] as String, row),
    };
    if (parentId != null) {
      if (parentId == task.id)
        throw const ApiException(
          400,
          'invalid_parent',
          'a task cannot be its own parent',
        );
      final parent = byId[parentId];
      if (parent == null || parent.isDeleted) {
        throw const ApiException(
          404,
          'parent_not_found',
          'that parent no longer exists',
        );
      }
      if (parent.projectId != task.projectId) {
        throw const ApiException(
          400,
          'parent_other_project',
          'a subtask must stay in its parent\'s project',
        );
      }
      // A task may not move under its own descendant.
      var cursor = parent.parentId;
      for (var depth = 0; cursor != null && depth < 64; depth++) {
        if (cursor == task.id) {
          throw const ApiException(
            400,
            'parent_cycle',
            'that would put the task under itself',
          );
        }
        cursor = byId[cursor]?.parentId;
      }
    }
    final siblings = parentId == null
        ? [
            for (final candidate in byId.values)
              if (candidate.parentId == null && candidate.id != task.id)
                candidate,
          ]
        : [
            for (final candidate in byId.values)
              if (candidate.parentId == parentId && candidate.id != task.id)
                candidate,
          ];
    siblings.sort((a, b) => _position(a).compareTo(_position(b)));
    final position = siblings.isEmpty ? 0.0 : _position(siblings.last) + 1;
    final ts = await clock.next();
    await db.putFields(
      'task',
      task.id,
      {'parent_id': parentId, 'position': position},
      ts,
      engine.device,
    );
  }

  /// Moves a task and every live descendant to another project, one op per
  /// task. A section belongs to its project, so it is cleared with the move.
  Future<void> moveToProject(Task task, String? projectId) async {
    final rows = await db.entities('task');
    final ids = _descendantsOf(task.id, rows);
    final ts = await clock.next();
    for (final id in ids) {
      final row = await db.entity('task', id);
      await db.putFields(
        'task',
        id,
        {
          'project_id': projectId,
          if (row?['section_id'] != null) 'section_id': null,
        },
        ts,
        engine.device,
      );
    }
    // A parent stays in its own project; a task moved elsewhere leaves it.
    final parentId = task.parentId;
    if (parentId != null) {
      final parent = await db.entity('task', parentId);
      if (parent?['project_id']?.toString() != projectId?.toString()) {
        await db.putField(
          'task',
          task.id,
          'parent_id',
          null,
          ts,
          engine.device,
        );
      }
    }
  }

  /// Marks one occurrence done.
  ///
  /// A plain task gets `completed_at` and is finished. A repeating one is a
  /// series: the occurrence in front of you becomes its own record (what the web
  /// client writes) and the series moves to its next date, so a daily task comes
  /// back tomorrow instead of disappearing. Only when the series has run out does
  /// the series itself complete, which is what the web does too.
  Future<void> setCompleted(
    Task task,
    bool completed, {
    bool skipped = false,
  }) async {
    final raw = task.recurrence;
    final recurring = raw.isNotEmpty && rules.parseRule(raw).ok;
    final now = DateTime.now().millisecondsSinceEpoch;

    // An occurrence record is not a task of its own: un-ticking it has to put the
    // series back on that day, or the record becomes an open one-off and Upcoming
    // shows both it and the series' next occurrence.
    final seriesId = task.seriesId;
    if (seriesId != null && seriesId.isNotEmpty) {
      final ts = await clock.next();
      if (completed) {
        // A re-tick after an undo must clear the tombstone: the record id is
        // derived from series and date, so the row is the same one that was undone,
        // and leaving deleted_at set made the task invisible for ever while the
        // series rolled on without it.
        await db.putField(
          'task',
          task.id,
          'completed_at',
          now,
          ts,
          engine.device,
        );
        await db.putField(
          'task',
          task.id,
          'deleted_at',
          null,
          ts,
          engine.device,
        );
        await db.putField(
          'task',
          task.id,
          'skipped',
          skipped,
          ts,
          engine.device,
        );
        return;
      }
      // An occurrence moved to its own day stays there: the series moved on when
      // it was moved, not when it was ticked.
      final stored = await this.task(task.id);
      if ((stored ?? task).isMovedOccurrence) {
        await db.putFields(
          'task',
          task.id,
          {'completed_at': null, 'skipped': false},
          ts,
          engine.device,
        );
        return;
      }
      final recordDate =
          task.occurrenceDate ?? occurrenceDateOf(task, _todayString());
      final rows = await db.entities('task');
      final seriesRow = rows
          .where((row) => row['id']?.toString() == seriesId)
          .firstOrNull;
      await db.putField('task', task.id, 'deleted_at', now, ts, engine.device);
      if (seriesRow != null) {
        final series = Task(seriesId, seriesRow);
        await db.putField(
          'task',
          seriesId,
          'completed_at',
          null,
          ts,
          engine.device,
        );
        await db.putFields(
          'task',
          seriesId,
          movedDates(series, recordDate, _todayString()),
          ts,
          engine.device,
        );
      }
      return;
    }

    if (!recurring) {
      final ts = await clock.next();
      if (!completed) {
        // Reopening a parent reopens only the parent; never its subtasks.
        await db.putField(
          'task',
          task.id,
          'completed_at',
          null,
          ts,
          engine.device,
        );
        return;
      }
      final own = await db.entity('task', task.id);
      final blocks = blocksLeftAtCompletion(own?['time_blocks'], now);
      if (blocks != null) {
        await db.putField(
          'task',
          task.id,
          'time_blocks',
          blocks,
          ts,
          engine.device,
        );
      }
      final prefs = await userPrefs();
      if (prefs['complete_subtasks']?.toString() == 'keep') {
        // The account chose to keep open subtasks. They stay open and become
        // "kept": hidden from lists by withoutKept(), still visible in this
        // task's Subtasks section.
        await db.putField(
          'task',
          task.id,
          'completed_at',
          now,
          ts,
          engine.device,
        );
        await setPinned(task.id, false);
        return;
      }
      // Completing a plain task completes its open descendants too: one
      // completion op per task, so the result converges on every device.
      final rows = await db.entities('task');
      final ids = _descendantsOf(task.id, rows);
      for (final id in ids) {
        final row = await db.entity('task', id);
        if (row == null || row['completed_at'] != null) continue;
        await db.putField('task', id, 'completed_at', now, ts, engine.device);
      }
      for (final id in ids) {
        await setPinned(id, false);
      }
      return;
    }

    final today = _todayString();
    final all = await db.entities('task');
    final tasks = [for (final row in all) Task(row['id'] as String, row)];
    final date =
        currentOccurrence(task, tasks, today) ?? occurrenceDateOf(task, today);

    if (!completed) {
      final stored = tasks.where((row) => row.id == task.id).firstOrNull;
      // The final tick completed the series itself. Its most recent record
      // belongs to a previous day, even if the caller still holds an open row.
      if (stored != null && stored.isCompleted) {
        await db.putField(
          'task',
          task.id,
          'completed_at',
          null,
          await clock.next(),
          engine.device,
        );
        return;
      }

      // Undoing the last tick: the series has already moved on, so the occurrence
      // to go back to is the one its newest live record stands for.
      Map<String, Object?>? record;
      for (final row in all) {
        if (row['series_id']?.toString() == task.id &&
            row['deleted_at'] == null &&
            row['completed_at'] != null &&
            !Task(row['id'] as String, row).isMovedOccurrence &&
            (record == null ||
                (row['occurrence_date']?.toString() ?? '').compareTo(
                      record['occurrence_date']?.toString() ?? '',
                    ) >
                    0)) {
          record = row;
        }
      }
      final back = record?['occurrence_date']?.toString() ?? date;
      final ts = await clock.next();
      if (record != null) {
        await db.putField(
          'task',
          record['id'] as String,
          'deleted_at',
          now,
          ts,
          engine.device,
        );
      }
      await db.putField(
        'task',
        task.id,
        'completed_at',
        null,
        ts,
        engine.device,
      );
      await db.putFields(
        'task',
        task.id,
        movedDates(stored ?? task, back, today),
        ts,
        engine.device,
      );
      return;
    }

    // A row that the series has already moved past: the list still held it when the
    // tap happened (a second tap, a widget tap racing the refresh). Completing it
    // would write the *next* occurrence and skip a day, which is exactly how a daily
    // task lost today and tomorrow.
    final tapped = task.dueDate;
    if (tapped != null && tapped != date) {
      odotLog(
        'complete: ${task.id} row=$tapped but the series is on $date, ignoring the stale tap',
      );
      return;
    }

    // Already done for this occurrence: nothing to roll. A completion-relative
    // series can still stand on a recorded date, and has to roll from there; the
    // stored row says so, as the tapped one may be older.
    final alreadyDone = tasks.any(
      (t) =>
          t.seriesId == task.id &&
          t.occurrenceDate == date &&
          !t.isDeleted &&
          t.isCompleted,
    );
    final standsHere =
        repeatsAfterCompletion(task) &&
        tasks.any((t) => t.id == task.id && t.dueDate == date);
    if (alreadyDone && !standsHere) {
      odotLog('complete: ${task.id} $date already done, not rolling again');
      return;
    }

    final budget = seriesBudget(task, tasks, exceptDate: date);
    final next = nextFree(
      raw,
      task.dueDate,
      today,
      today,
      budget.taken,
      budget.except,
    );
    if (next == null) {
      // The end condition is reached: the series completes like a plain task.
      final ts = await clock.next();
      await db.putField(
        'task',
        task.id,
        'completed_at',
        now,
        ts,
        engine.device,
      );
      return;
    }

    final ts = await clock.next();
    final recordId = occurrenceIdOf(task.id, date);
    final fields = occurrenceFields(
      task,
      date,
      now,
      today,
      includeCreator: !engine.localOnly && await taskCreator(db) != null,
    );
    odotLog(
      'complete: series ${task.id} date=$date record=$recordId next=$next '
      'due=${fields['due']} completed_at=${fields['completed_at']}',
    );
    if (skipped) fields['skipped'] = true;
    // The record id is derived from series and date, so an earlier undo left this
    // same row tombstoned; ticking again must clear that, not write around it.
    fields['deleted_at'] = null;
    // Skipping a date that is already done moves on without undoing the record.
    if (!skipped || !alreadyDone) {
      await db.putFields('task', recordId, fields, ts, engine.device);
    }
    await db.putFields(
      'task',
      task.id,
      movedDates(task, next, today),
      ts,
      engine.device,
    );
    // A recurring checklist starts again (recurring-checklists D1): the
    // completed subtasks reopen as the series moves on, except a deleted one or
    // one with a rule of its own.
    if (!skipped && task.raw['reopen_subtasks'] == true) {
      for (final id in _reopenedSubtasks(task.id, all)) {
        await db.putField('task', id, 'completed_at', null, ts, engine.device);
      }
    }
  }

  /// Completes one named occurrence of a repeating series, for a reminder that was for [date].
  ///
  /// The series only ever stands on one occurrence (its `due`). When [date] is that one this is an
  /// ordinary completion and the series rolls on. For any other date, older or newer, only that
  /// occurrence's own record is written and the series stays where it is, so an old notification never
  /// completes today's occurrence and a new one never completes yesterday's. A date that already has a
  /// finished record changes nothing. True when something changed.
  Future<bool> completeOccurrence(Task series, String date) async {
    if (series.isDeleted || series.isCompleted) return false;
    final raw = series.recurrence;
    final parsed = rules.parseRule(raw);
    if (!parsed.ok) return false;
    final today = _todayString();
    final all = await db.entities('task');
    final tasks = [for (final row in all) Task(row['id'] as String, row)];
    final current =
        currentOccurrence(series, tasks, today) ??
        occurrenceDateOf(series, today);
    if (date == current) {
      await setCompleted(series, true);
      return true;
    }
    final until = parsed.rule?.until;
    if (until != null && date.compareTo(until) > 0) return false;
    final recordId = occurrenceIdOf(series.id, date);
    final existing = await db.entity('task', recordId);
    if (existing != null && existing['deleted_at'] == null) {
      if (existing['completed_at'] != null) return false;
      // It was moved to a day of its own: finish it there.
      await setCompleted(Task(recordId, existing), true);
      return true;
    }
    final ts = await clock.next();
    final fields = occurrenceFields(
      series,
      date,
      DateTime.now().millisecondsSinceEpoch,
      today,
      includeCreator: !engine.localOnly && await taskCreator(db) != null,
    );
    // The id is derived from series and date, so an earlier undo may have tombstoned this very row.
    fields['deleted_at'] = null;
    await db.putFields('task', recordId, fields, ts, engine.device);
    return true;
  }

  /// Gives [task] another due date.
  ///
  /// A late occurrence of a series that repeats on calendar dates moves alone, as
  /// in OpenTodo's Schedule sheet (#3650): it becomes an open record due on [due],
  /// and the series goes on to its next date. Any other series moves as a whole,
  /// its start and deadline with it, and refuses a date it already used.
  Future<Reschedule> reschedule(Task task, Map<String, Object?> due) async {
    final today = _todayString();
    final date = due['date'].toString();
    final tasks = [
      for (final row in await db.entities('task'))
        Task(row['id'] as String, row),
    ];
    final stored = tasks.where((row) => row.id == task.id).firstOrNull ?? task;
    final late = date == stored.dueDate
        ? null
        : lateOccurrence(stored, tasks, today);

    final Map<String, Object?> fields;
    if (late != null) {
      fields = movedDates(stored, late.next, today);
    } else if (stored.recurrence.isEmpty || stored.dueDate == null) {
      fields = {'due': due};
    } else {
      if (!repeatsAfterCompletion(stored) &&
          exceptionDatesOf(stored.id, tasks).contains(date))
        return const Reschedule.refused();
      fields = {...movedDates(stored, date, today), 'due': due};
    }

    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    final created = <(String, String)>[];
    if (late != null) {
      final recordId = occurrenceIdOf(stored.id, late.date);
      final record = {
        ...occurrenceFields(
          stored,
          late.date,
          now,
          today,
          includeCreator: !engine.localOnly && await taskCreator(db) != null,
        ),
        'due': due,
        'completed_at': null,
        // The id is derived, so an undone move left this same row deleted.
        'deleted_at': null,
      };
      await db.putFields('task', recordId, record, ts, engine.device);
      created.add(('task', recordId));
      for (final row in await db.entities('reminder')) {
        if (row['deleted_at'] != null ||
            row['task_id'] != stored.id ||
            row['kind'] != 'relative')
          continue;
        final id = occurrenceReminderIdOf(recordId, row['id'] as String);
        final offset = row['offset_minutes'];
        await db.putFields(
          'reminder',
          id,
          {
            'task_id': recordId,
            'kind': 'relative',
            'offset_minutes': offset,
            'fire_at': _fireAt(due, offset),
            'repeat_minutes': ?row['repeat_minutes'],
            'created_at': now,
            'deleted_at': null,
          },
          ts,
          engine.device,
        );
        created.add(('reminder', id));
      }
    }
    final before = {for (final key in fields.keys) key: stored.raw[key]};
    await db.putFields('task', stored.id, fields, ts, engine.device);

    return Reschedule._(
      fields: fields,
      before: before,
      movedAlone: late != null,
      undo: () async {
        final ts = await clock.next();
        for (final (entity, id) in created) {
          await db.putField(
            entity,
            id,
            'deleted_at',
            DateTime.now().millisecondsSinceEpoch,
            ts,
            engine.device,
          );
        }
        await db.putFields('task', stored.id, before, ts, engine.device);
      },
    );
  }

  /// When a relative reminder of a task due on [due] fires, or null for a due in
  /// a named time zone, which other clients work out.
  static int? _fireAt(Map<String, Object?> due, Object? offset) {
    if (due['tz'] != null) return null;
    final at = DateTime.tryParse('${due['date']} ${due['time'] ?? '09:00'}');
    if (at == null) return null;
    final minutes = offset is num ? offset.round() : 0;
    return at.add(Duration(minutes: minutes)).millisecondsSinceEpoch;
  }

  /// Deletes a series in one of the three scopes the model supports.
  ///
  /// One occurrence is a skip: the record says so and the series moves on, exactly
  /// as the web client's delete does for an open occurrence of a live series.
  /// Everything from here on is a truncation: the rule ends the day before, and
  /// the series itself completes because nothing of it remains. Deleting every
  /// occurrence tombstones the series and the records it wrote.
  ///
  /// [task] may be one of the records. One occurrence is then that record; the
  /// wider scopes act on its series, and skip the record if it is still open.
  Future<void> deleteSeries(Task task, SeriesScope scope) async {
    final seriesId = task.seriesId ?? '';
    if (seriesId.isNotEmpty && scope != SeriesScope.occurrence) {
      final series = await this.task(seriesId);
      if (series == null || series.isDeleted) return trash(task);
      if (scope == SeriesScope.future && !task.isCompleted)
        await setCompleted(task, true, skipped: true);
      return deleteSeries(series, scope);
    }
    switch (scope) {
      case SeriesScope.occurrence:
        await setCompleted(task, true, skipped: true);
      case SeriesScope.future:
        final ts = await clock.next();
        final today = _todayString();
        final all = await db.entities('task');
        final tasks = [for (final row in all) Task(row['id'] as String, row)];
        final date =
            currentOccurrence(task, tasks, today) ??
            occurrenceDateOf(task, today);
        final raw = task.recurrence;
        await db.putField(
          'task',
          task.id,
          'recurrence',
          rules.ruleWithUntil(raw, addDays(date, -1)),
          ts,
          engine.device,
        );
        if (task.isCompleted == false) {
          await db.putField(
            'task',
            task.id,
            'completed_at',
            DateTime.now().millisecondsSinceEpoch,
            ts,
            engine.device,
          );
        }
      case SeriesScope.all:
        final ts = await clock.next();
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.putField(
          'task',
          task.id,
          'deleted_at',
          now,
          ts,
          engine.device,
        );
        for (final row in await db.entities('task')) {
          if (row['series_id']?.toString() == task.id &&
              row['deleted_at'] == null) {
            await db.putField(
              'task',
              row['id'] as String,
              'deleted_at',
              now,
              ts,
              engine.device,
            );
          }
        }
    }
  }

  /// The task id plus every descendant, used by move, complete, trash, restore
  /// and purge. One implementation keeps those five paths consistent.
  Set<String> _descendantsOf(
    String taskId,
    List<Map<String, Object?>> rows, {
    String? deletedAt,
    bool requireDeleted = false,
  }) {
    final byId = {for (final row in rows) row['id'] as String: row};
    final children = <String, List<String>>{};
    for (final row in rows) {
      final parent = row['parent_id']?.toString();
      if (parent != null && parent.isNotEmpty) {
        children.putIfAbsent(parent, () => []).add(row['id'] as String);
      }
    }
    final ids = <String>{taskId};
    final queue = [taskId];
    while (queue.isNotEmpty) {
      for (final child in children[queue.removeLast()] ?? const <String>[]) {
        if (deletedAt != null &&
            byId[child]?['deleted_at']?.toString() != deletedAt)
          continue;
        if (requireDeleted && byId[child]?['deleted_at'] == null) continue;
        if (ids.add(child)) queue.add(child);
      }
    }
    return ids;
  }

  /// The subtasks a recurring checklist reopens as its series moves on: every
  /// completed live descendant that has no rule of its own. Mirrors the web
  /// client's `planReopenSubtasks`.
  List<String> _reopenedSubtasks(
    String seriesId,
    List<Map<String, Object?>> rows,
  ) {
    final byId = {for (final row in rows) row['id']: row};
    final out = <String>[];
    for (final id in _descendantsOf(seriesId, rows)) {
      if (id == seriesId) continue;
      final row = byId[id];
      if (row == null || row['deleted_at'] != null) continue;
      if (row['completed_at'] == null) continue;
      final rule = row['recurrence']?.toString() ?? '';
      if (rule.isNotEmpty) continue;
      out.add(id);
    }
    return out;
  }

  String _todayString() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> trash(Task task) async {
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    // Deleting a task tombstones its whole subtree, one op per task, with the
    // same clock. That is what lets a restore bring back exactly what was
    // deleted together (the web client's deleteTask does the same).
    final rows = await db.entities('task', includeDeleted: true);
    final ids = _descendantsOf(task.id, rows);
    for (final id in ids) {
      await db.putField('task', id, 'deleted_at', now, ts, engine.device);
    }
  }

  /// Puts a trashed task back, with the descendants that were deleted with it
  /// (same `deleted_at`), in one batch. A task whose project is still in the
  /// Trash goes to the Inbox, because a live task must not point at a dead
  /// project; a task whose parent is still deleted comes back at the top level.
  Future<void> restoreTask(Task task) async {
    // Read the row again: the Task the caller holds may predate the delete.
    final row = await db.entity('task', task.id);
    final deletedAt = row?['deleted_at'];
    if (deletedAt == null) return;
    final stamp = deletedAt.toString();
    final rows = await db.entities('task', includeDeleted: true);
    final byId = {for (final row in rows) row['id'] as String: row};
    final self = byId[task.id] ?? row!;
    final subtree = _descendantsOf(task.id, rows, deletedAt: stamp);

    final projectId = self['project_id']?.toString();
    final project = projectId == null
        ? null
        : await db.entity('project', projectId);
    final projectGone = project != null && project['deleted_at'] != null;
    final parentId = self['parent_id']?.toString();
    final parent = parentId == null ? null : byId[parentId];
    final parentGone =
        parentId != null &&
        !subtree.contains(parentId) &&
        (parent == null || parent['deleted_at'] != null);

    final ts = await clock.next();
    for (final id in subtree) {
      await db.putField('task', id, 'deleted_at', null, ts, engine.device);
      if (projectGone) {
        await db.putField('task', id, 'project_id', null, ts, engine.device);
        // A section belongs to the project that is still in the Trash.
        if (byId[id]?['section_id'] != null) {
          await db.putField('task', id, 'section_id', null, ts, engine.device);
        }
      }
    }
    if (parentGone) {
      await db.putField('task', task.id, 'parent_id', null, ts, engine.device);
    }
  }

  /// Clearing a project's tombstone is the whole restore: its tasks kept their
  /// `project_id`, so they reappear on their own.
  Future<void> restoreProject(Project project) async {
    if (!project.isDeleted) return;
    await setField('project', project.id, 'deleted_at', null);
  }

  /// Permanently deletes one trashed task and the deleted descendants the
  /// server removes with it. The server is the one that can purge; offline this
  /// throws and the row stays in the Trash.
  Future<void> purgeTask(Task task) async {
    await engine.client.delete(
      '/api/v1/tasks/${Uri.encodeComponent(task.id)}/purge',
      timeout: const Duration(seconds: 90),
    );
    final rows = await db.entities('task', includeDeleted: true);
    final ids = _descendantsOf(task.id, rows, requireDeleted: true);
    for (final id in ids) {
      await db.purgeEntity('task', id);
    }
  }

  /// Purging a project removes the project and every task referencing it, as
  /// the server does.
  Future<void> purgeProject(Project project) async {
    await engine.client.delete(
      '/api/v1/projects/${Uri.encodeComponent(project.id)}/purge',
      timeout: const Duration(seconds: 90),
    );
    await _purgeProjectLocally(project.id);
  }

  /// Empties the whole Trash on the server, then removes the same rows here so
  /// the view does not wait for the next exchange.
  Future<void> emptyTrash() async {
    await engine.client.post(
      '/api/v1/trash/purge',
      timeout: const Duration(minutes: 2),
    );
    for (final project in await trashedProjects()) {
      await _purgeProjectLocally(project.id);
    }
    const entities = {
      'task',
      'project',
      'section',
      'field',
      'note',
      'comment',
      'attachment',
      'time_entry',
      'view',
      'label',
      'reminder',
      'rule',
    };
    for (final entity in entities) {
      for (final row in await db.entities(entity, includeDeleted: true)) {
        if (row['deleted_at'] != null)
          await db.purgeEntity(entity, row['id'] as String);
      }
    }
  }

  Future<void> _purgeProjectLocally(String id) async {
    await db.purgeEntity('project', id);
    for (final entity in const ['task', 'section', 'field', 'note']) {
      for (final row in await db.entities(entity, includeDeleted: true)) {
        if (row['project_id']?.toString() == id) {
          await db.purgeEntity(entity, row['id'] as String);
        }
      }
    }
  }

  /// How many items wait in the Trash, for the Settings row.
  Future<int> trashCount() async =>
      (await trashedTasks()).length + (await trashedProjects()).length;

  /// Snoozes one occurrence on this device. Never synced: a snooze is a local
  /// decision, and the plan reads it back through [snoozes]. The keys live in one
  /// index row so they can be listed without scanning every task.
  Future<void> setSnooze(String taskId, String day, DateTime? until) async {
    final key = '$taskId|$day';
    await db.setMeta(
      'snooze:$key',
      until == null ? '' : '${until.millisecondsSinceEpoch}',
    );
    final index = await _snoozeIndex();
    if (until == null) {
      index.remove(key);
    } else {
      index.add(key);
    }
    await db.setMeta('snooze_index', index.join('\n'));
  }

  Future<Set<String>> _snoozeIndex() async =>
      ((await db.meta('snooze_index')) ?? '')
          .split('\n')
          .where((k) => k.isNotEmpty)
          .toSet();

  /// The snoozes still in the future, keyed `taskId|day`.
  Future<Map<String, DateTime>> snoozes() async {
    final out = <String, DateTime>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    final index = await _snoozeIndex();
    for (final key in index) {
      final at = int.tryParse(await db.meta('snooze:$key') ?? '');
      if (at != null && at > now)
        out[key] = DateTime.fromMillisecondsSinceEpoch(at);
    }
    // Forget the ones that have passed so the index does not grow for ever.
    if (out.length != index.length)
      await db.setMeta('snooze_index', out.keys.join('\n'));
    return out;
  }

  /// Relative reminders in minutes before the due time, keyed by task. OpenTodo
  /// stores these as separate `reminder` entities; the repeat sheet manages one
  /// per task, so the first live relative reminder wins.
  Future<Map<String, int>> reminderOffsets() async {
    final out = <String, int>{};
    for (final row in await db.entities('reminder')) {
      if (row['deleted_at'] != null || row['kind'] != 'relative') continue;
      final taskId = row['task_id']?.toString();
      final offset = row['offset_minutes'];
      if (taskId == null || taskId.isEmpty || offset is! num) continue;
      out.putIfAbsent(taskId, () => (-offset).round());
    }
    return out;
  }

  /// Repeating-reminder intervals in minutes after the due time, keyed by task:
  /// the `repeat_minutes` of the first live relative reminder that has one
  /// (repeating-reminders D2). The planner ignores values outside 15..1440.
  Future<Map<String, int>> reminderRepeats() async {
    final out = <String, int>{};
    for (final row in await db.entities('reminder')) {
      if (row['deleted_at'] != null || row['kind'] != 'relative') continue;
      final taskId = row['task_id']?.toString();
      final repeat = row['repeat_minutes'];
      if (taskId == null || taskId.isEmpty || repeat is! num) continue;
      out.putIfAbsent(taskId, () => repeat.round());
    }
    return out;
  }

  Future<int?> taskReminderOffset(String taskId) async =>
      (await reminderOffsets())[taskId];

  Future<int?> taskReminderRepeat(String taskId) async =>
      (await reminderRepeats())[taskId];

  /// Creates, updates or clears the reminder the repeat sheet owns for [task].
  /// [minutes] is minutes before the due time; the wire value is negative.
  Future<void> setTaskReminderOffset(Task task, int? minutes) async {
    final rows = (await db.entities('reminder'))
        .where(
          (row) =>
              row['deleted_at'] == null &&
              row['task_id'] == task.id &&
              row['kind'] == 'relative',
        )
        .toList();
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (minutes == null) {
      if (rows.isEmpty) return;
      await db.putField(
        'reminder',
        rows.first['id'] as String,
        'deleted_at',
        now,
        ts,
        engine.device,
      );
      return;
    }
    if (rows.isNotEmpty) {
      await db.putField(
        'reminder',
        rows.first['id'] as String,
        'offset_minutes',
        -minutes,
        ts,
        engine.device,
      );
      return;
    }
    await createEntity('reminder', newId(), {
      'task_id': task.id,
      'kind': 'relative',
      'offset_minutes': -minutes,
      'created_at': now,
    });
  }

  /// The repeat sheet's one write for a task's reminder: [minutes] before the
  /// due time (null removes the reminder, and with it any repeat interval) and
  /// [repeatMinutes] between later firings (null stops repeating). Only an
  /// interval the server accepts (15..1440 minutes) is stored.
  Future<void> setTaskReminder(
    Task task, {
    required int? minutes,
    int? repeatMinutes,
  }) async {
    if (minutes == null) {
      await setTaskReminderOffset(task, null);
      return;
    }
    await setTaskReminderOffset(task, minutes);
    final rows = (await db.entities('reminder'))
        .where(
          (row) =>
              row['deleted_at'] == null &&
              row['task_id'] == task.id &&
              row['kind'] == 'relative',
        )
        .toList();
    if (rows.isEmpty) return;
    final row = rows.first;
    final current = row['repeat_minutes'];
    final wanted =
        repeatMinutes != null && repeatMinutes >= 15 && repeatMinutes <= 1440
        ? repeatMinutes
        : null;
    if (wanted == null) {
      if (current != null) {
        await setField('reminder', row['id'] as String, 'repeat_minutes', null);
      }
    } else if (current != wanted) {
      await setField('reminder', row['id'] as String, 'repeat_minutes', wanted);
    }
  }

  /// Renames a project or changes its colour or icon, one field at a time.
  Future<void> updateProject(
    String projectId,
    Map<String, Object?> fields,
  ) async {
    final ts = await clock.next();
    await db.putFields('project', projectId, fields, ts, engine.device);
  }

  /// A project delete is a tombstone, like a task's: the row stays so every
  /// other device learns it is gone.
  Future<void> trashProject(String projectId) async {
    final ts = await clock.next();
    await db.putField(
      'project',
      projectId,
      'deleted_at',
      DateTime.now().millisecondsSinceEpoch,
      ts,
      engine.device,
    );
  }

  Future<Project> createProject(
    String name, {
    String? color,
    String? icon,
    String? workspaceId,
  }) async {
    final trimmed = name.trim();
    final workspace = (workspaceId ?? '').isEmpty ? null : workspaceId;
    // A project is unique by name within its workspace. A second create for the
    // same name returns the row that already exists rather than leaving two
    // copies — the duplicate the picker and the workspaces list used to show.
    for (final existing in await projects()) {
      if ((existing.workspaceId ?? '') == (workspace ?? '') &&
          existing.name.trim().toLowerCase() == trimmed.toLowerCase())
        return existing;
    }
    final id = newId();
    final ts = await clock.next();
    final now = DateTime.now().millisecondsSinceEpoch;
    final fields = <String, Object?>{
      'name': trimmed,
      'created_at': now,
      'position': now.toDouble(),
      if (color != null && color.isNotEmpty) 'color': color,
      if (icon != null && icon.isNotEmpty) 'icon': icon,
      'workspace_id': ?workspace,
    };
    await db.putFields('project', id, fields, ts, engine.device);
    return Project(id, {'id': id, ...fields});
  }

  /// A fresh entity id: a v4 UUID, the same shape the server makes.
  static String newId() => const Uuid().v4();
}

/// How much of a repeating task a delete covers.
enum SeriesScope { occurrence, future, all }

/// What [Repo.reschedule] did.
class Reschedule {
  const Reschedule._({
    required this.fields,
    required this.before,
    required this.movedAlone,
    required this._undo,
  });

  /// The series already used that date (done, skipped or moved); nothing changed.
  const Reschedule.refused()
    : fields = const {},
      before = const {},
      movedAlone = false,
      _undo = null;

  /// The new values on the task itself.
  final Map<String, Object?> fields;

  /// What [undo] puts back.
  final Map<String, Object?> before;

  /// Only the late occurrence moved; [fields] is where its series went.
  final bool movedAlone;

  final Future<void> Function()? _undo;

  bool get isRefused => _undo == null;

  Future<void> undo() async => _undo?.call();
}

/// The time blocks a finished task keeps: those that had started by [now]. Null
/// when nothing changes.
List<Object?>? blocksLeftAtCompletion(Object? blocks, int now) {
  if (blocks is! List || blocks.isEmpty) return null;
  final kept = [
    for (final block in blocks)
      if (block is Map)
        if (DateTime.tryParse('${block['date']} ${block['time']}')
            case final start? when start.millisecondsSinceEpoch <= now)
          block,
  ];
  return kept.length == blocks.length ? null : kept;
}
