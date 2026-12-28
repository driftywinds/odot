/// Which fields carry content and are therefore encrypted. Everything else stays
/// plaintext because the server merges, authorises, sorts or schedules by it: ids,
/// dates, priority, recurrence, positions, relations, timestamps.
///
/// Mirrors OpenTodo's generated table (`internal/e2ee/contentfields.go` of the
/// v1.31.0 server, the web client's `CONTENT_FIELDS`): the entity and field
/// names are exactly the sync op schema's. A field missing here travels in
/// plaintext and a field wrongly listed breaks a server feature; keep it
/// aligned when upstream adds content fields.
library;

import 'dart:convert';

const _task = {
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
};

const _byEntity = <String, Set<String>>{
  'project': {'name', 'description', 'notes_doc'},
  'task': _task,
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

/// Families of content fields named by a prefix (the web client's
/// `CONTENT_PREFIXES`): a task's custom field values `fields.<id>` — only string
/// values are encrypted (text, link, date, choice); numbers and checkboxes stay
/// plaintext because they are sorted and filtered on the server — and pending
/// appends `appends.<id>`, which are note text.
const _contentPrefixes = <String, List<String>>{
  'task': ['fields.', 'appends.'],
  'note': ['appends.'],
};

bool isContentField(String entity, String field) {
  if (_byEntity[entity]?.contains(field) ?? false) return true;
  final prefixes = _contentPrefixes[entity];
  if (prefixes == null) return false;
  for (final prefix in prefixes) {
    if (field.startsWith(prefix) && field.length > prefix.length) return true;
  }
  return false;
}

/// Content values that are objects on the device and one encrypted JSON string
/// on the wire (the web client's `OBJECT_CONTENT`).
const _objectContent = <String, Set<String>>{
  'task': {'origin', 'location', 'requester'},
  'place': {'geo'},
  'form': {'fields'},
};

bool _isObjectContent(String entity, String field) =>
    _objectContent[entity]?.contains(field) ?? false;

/// The plaintext a content value encrypts as: a string as it is, an
/// object-valued field as its JSON; null, numbers, booleans, an empty value and
/// an envelope give null (nothing to encrypt).
String? contentToString(String entity, String field, Object? value) {
  if (_isObjectContent(entity, field)) {
    return value is Map || value is List ? jsonEncode(value) : null;
  }
  return value is String ? value : null;
}

/// The device value of decrypted plaintext: the parsed JSON for an
/// object-valued field when it is an object, else the string.
Object? contentFromString(String entity, String field, String plaintext) {
  if (!_isObjectContent(entity, field)) return plaintext;
  try {
    final value = jsonDecode(plaintext);
    if (value is Map || value is List) return value;
  } on FormatException {
    // Not JSON: keep the plain text, as the web client does.
  }
  return plaintext;
}
