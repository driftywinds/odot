// The content-field table must match the server's generated one
// (internal/e2ee/contentfields.go, OpenTodo v1.31.0): a field missing here
// travels in plaintext. Pinned as a test so a future upstream field cannot be
// forgotten silently.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:odot/src/e2ee/fields.dart';
import 'package:odot/src/e2ee/keys.dart';
import 'package:odot/src/e2ee/session.dart';

/// Entity -> content fields, copied from OpenTodo v1.31.0
/// `internal/e2ee/contentfields.go` (what `docs/sync.md` marks Content).
const _server = <String, Set<String>>{
  'project': {'name', 'description', 'notes_doc'},
  'task': {
    'title',
    'description',
    'ical_extra',
    'notes_doc',
    'habit_tiny',
    'habit_anchor',
    'habit_unit',
    'origin',
    'location',
    'billing_text',
    'requester',
  },
  'section': {'name'},
  'field': {'name', 'options', 'default_value'},
  'form': {'name', 'fields', 'confirmation', 'brand', 'intro'},
  'note': {'title', 'notes_doc', 'description'},
  'label': {'name'},
  'view': {'name', 'query'},
  'comment': {'body', 'guest_name', 'anchor'},
  'attachment': {'name', 'mime', 'url'},
  'time_entry': {'note'},
  'rule': {'name'},
  'frame': {'title'},
  'slot': {'title'},
  'place': {'name', 'address', 'geo'},
  'user_prefs': {
    'priority_name_1',
    'priority_name_2',
    'priority_name_3',
    'priority_name_4',
    'app_link_schemes',
    'workspace_priority_names',
    'quick_queries',
    'billing_snippets',
  },
  'objective': {'title'},
  'goal': {'title', 'metric_unit'},
  'goal_metric_entry': {'note'},
  'memory': {'text'},
  'review': {'tomorrow_note'},
};

void main() {
  test('every content field the v1.31.0 server marks is content here', () {
    for (final entity in _server.keys) {
      for (final field in _server[entity]!) {
        expect(
          isContentField(entity, field),
          isTrue,
          reason: '$entity.$field is content upstream',
        );
      }
    }
  });

  test('plaintext fields stay plaintext, including the old wrong names', () {
    const plain = <String, List<String>>{
      'task': [
        'id',
        'project_id',
        'due',
        'start',
        'start_time',
        'reopen_subtasks',
        'habit_ask',
        'recurrence',
        'completed_at',
      ],
      'field': ['project_id', 'workspace_id', 'type', 'position'],
      'form': ['project_id', 'accent', 'logo'],
      'user_prefs': [
        'language',
        'time_format',
        'quick_filters',
        'workspace_themes',
        'workspace_titles',
        'reminder_sound',
      ],
      'note': ['project_id', 'shelved_at'],
      'comment': ['task_id', 'note_id', 'resolved_at'],
      'attachment': ['size', 'sha256', 'task_id'],
      'reminder': ['fire_at', 'repeat_minutes', 'task_id'],
    };
    plain.forEach((entity, fields) {
      for (final field in fields) {
        expect(
          isContentField(entity, field),
          isFalse,
          reason: '$entity.$field is not content',
        );
      }
    });
    // The table used to spell these entity names differently; they must not
    // be relied on any more.
    expect(isContentField('custom_field', 'name'), isFalse);
    expect(isContentField('preferences', 'priority_name_1'), isFalse);
    expect(isContentField('saved_location', 'name'), isFalse);
    expect(isContentField('calendar_frame', 'title'), isFalse);
  });

  test('prefix families cover task custom values and appends', () {
    expect(isContentField('task', 'fields.abc'), isTrue);
    expect(isContentField('task', 'fields.'), isFalse);
    expect(isContentField('task', 'appends.abc'), isTrue);
    expect(isContentField('note', 'appends.abc'), isTrue);
    expect(isContentField('project', 'appends.abc'), isFalse);
    expect(isContentField('note', 'fields.abc'), isFalse);
  });

  test('object content converts to and from its JSON wire form', () {
    const origin = {'kind': 'import', 'url': 'https://example.test'};
    final text = contentToString('task', 'origin', origin);
    expect(text, jsonEncode(origin));
    expect(contentFromString('task', 'origin', text!), origin);

    expect(contentToString('place', 'geo', {'lat': 1, 'lng': 2}), isNotNull);
    expect(contentToString('form', 'fields', ['a', 'b']), '["a","b"]');
    // A non-object value or an object in a text field has nothing to encrypt.
    expect(contentToString('task', 'origin', 'plain'), isNull);
    expect(contentToString('task', 'title', {'x': 1}), isNull);
    expect(contentToString('task', 'title', 42), isNull);
    expect(contentToString('task', 'title', null), isNull);

    expect(contentFromString('task', 'origin', 'not json'), 'not json');
    expect(contentFromString('task', 'origin', '42'), '42');
    expect(contentFromString('task', 'title', 'hello'), 'hello');
  });

  test(
    'sealing an object content field encrypts its JSON and opens as a map',
    () async {
      E2eeSession.persistToKeystore = false;
      E2eeSession.instance.resetForTest();
      addTearDown(E2eeSession.instance.resetForTest);
      final prepared = createKeyRecord('a long passphrase');
      await E2eeSession.instance.adoptRecord(
        prepared.record,
        prepared.accountKey,
      );

      const origin = {'kind': 'import', 'url': 'https://example.test'};
      final sealed = E2eeSession.instance.seal('task', 't1', 'origin', origin);
      expect(sealed, isA<String>());
      expect(sealed as String, startsWith('enc:v1:'));
      expect(E2eeSession.instance.open('task', 't1', 'origin', sealed), origin);

      // Shared scope, a non-content field and a non-object value stay as they are.
      expect(
        E2eeSession.instance.seal(
          'task',
          't1',
          'origin',
          origin,
          personal: false,
        ),
        origin,
      );
      expect(E2eeSession.instance.seal('task', 't1', 'title', origin), origin);
      expect(E2eeSession.instance.seal('task', 't1', 'start', origin), origin);
    },
  );
}
