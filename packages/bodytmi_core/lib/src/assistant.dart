import 'errors.dart';
import 'instant.dart';

/// Bounds of the assistant settings (D25).
const assistantRounds = (min: 1, max: 20, fallback: 8);
const assistantResultCharacters = (min: 2000, max: 200000, fallback: 12000);
const assistantTimeoutSeconds = (min: 5, max: 1800, fallback: 300);

/// Bounds of one stored conversation.
const assistantMaxTurns = 200;
const assistantMaxTurnMessages = 400;
const assistantMaxMessageCharacters = 20000;
const assistantMaxContentCharacters = 200000;

/// The base URL of an OpenAI-compatible service, e.g.
/// `http://localhost:8080/v1`: http or https, no credentials, query or
/// fragment. Returned without a trailing slash.
String assistantEndpoint(Object? value) {
  if (value is! String || value.trim().isEmpty || value.length > 500)
    invalid('endpoint is a URL of at most 500 characters.');
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty)
    invalid('endpoint is an http or https URL, such as http://host:8080/v1.');
  if (uri.userInfo.isNotEmpty)
    invalid('endpoint carries no user name or password; the key is separate.');
  if (uri.hasQuery || uri.hasFragment)
    invalid('endpoint has no query or fragment.');
  var text = uri.toString();
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

/// Where the assistant sends conversations and how far one question may
/// go. The API key is never part of the profile.
final class AssistantSettingsRevision {
  AssistantSettingsRevision._(
    this.number,
    this.endpoint,
    this.model,
    this.maxRounds,
    this.maxCharacters,
    this.timeoutSeconds,
    this.mode,
    this.drafts,
  );

  factory AssistantSettingsRevision.publish(
    Object? input, {
    AssistantSettingsRevision? previous,
  }) => AssistantSettingsRevision._parse(
    jsonObject(input, 'settings'),
    (previous?.number ?? 0) + 1,
  );

  factory AssistantSettingsRevision.fromJson(Object? input) {
    final j = jsonObject(input, 'assistant settings');
    final n = j['revision'];
    if (j['schemaVersion'] != 1 || n is! int || n < 1)
      invalid('Invalid assistant settings revision.');
    return AssistantSettingsRevision._parse({
      for (final e in j.entries)
        if (e.key != 'schemaVersion' && e.key != 'revision') e.key: e.value,
    }, n);
  }

  static AssistantSettingsRevision _parse(Map<String, Object?> j, int number) {
    checkKeys(j, {
      'endpoint',
      'model',
      'maxRounds',
      'maxCharacters',
      'timeoutSeconds',
      'mode',
      'drafts',
    });
    final drafts = j['drafts'] ?? false;
    if (drafts is! bool) invalid('drafts is true or false.');
    final mode = j['mode'] ?? 'tools';
    if (mode != 'tools' && mode != 'context')
      invalid('mode is tools or context.');
    int bounded(String key, ({int min, int max, int fallback}) b) {
      final v = j[key] ?? b.fallback;
      if (v is! int || v < b.min || v > b.max)
        invalid('$key is an integer ${b.min}–${b.max}.');
      return v;
    }

    final model = j['model'];
    if (model is! String || model.trim().isEmpty || model.length > 200)
      invalid('model is a name of at most 200 characters.');
    return AssistantSettingsRevision._(
      number,
      assistantEndpoint(j['endpoint']),
      model.trim(),
      bounded('maxRounds', assistantRounds),
      bounded('maxCharacters', assistantResultCharacters),
      bounded('timeoutSeconds', assistantTimeoutSeconds),
      mode as String,
      drafts,
    );
  }

  final int number;
  final String endpoint, model;

  /// Requests that may carry tool calls for one question; one more request
  /// then asks for the answer without tools.
  final int maxRounds;

  /// The size limit of one tool result.
  final int maxCharacters;
  final int timeoutSeconds;

  /// `tools`: the service looks records up through tool calls. `context`:
  /// for a model that cannot call tools, a summary is sent with the
  /// question instead and nothing more can be looked up.
  final String mode;

  /// Off unless the person turns it on: the service may suggest goals and
  /// trials (and ask for a diet-plan review), each waiting for the person
  /// to accept or decline. Only with mode `tools`.
  final bool drafts;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'endpoint': endpoint,
    'model': model,
    'maxRounds': maxRounds,
    'maxCharacters': maxCharacters,
    'timeoutSeconds': timeoutSeconds,
    if (mode != 'tools') 'mode': mode,
    if (drafts) 'drafts': true,
  };
}

String _content(Object? v, String label, {bool allowEmpty = true}) {
  if (v is! String || v.length > assistantMaxContentCharacters)
    invalid(
      '$label is text of at most $assistantMaxContentCharacters characters.',
    );
  if (!allowEmpty && v.trim().isEmpty) invalid('$label is not empty.');
  return v;
}

String _short(Map<String, Object?> j, String key, [int max = 200]) {
  final v = j[key];
  if (v is! String || v.isEmpty || v.length > max)
    invalid('$key is text of 1–$max characters.');
  return v;
}

/// One question and everything exchanged to answer it. `messages` is the
/// exact log: the question, each tool call the service asked for, each
/// tool result sent back, and the answer.
Map<String, Object?> _turn(Object? input) {
  final j = jsonObject(input, 'turn');
  checkKeys(j, {
    'at',
    'endpoint',
    'model',
    'instructions',
    'status',
    'error',
    'limitReached',
    'messages',
    'usage',
  });
  if (j.containsKey('limitReached') && j['limitReached'] != true)
    invalid('limitReached is true when present.');
  parseInstant(j['at'], 'at');
  assistantEndpoint(j['endpoint']);
  _short(j, 'model');
  _content(j['instructions'], 'instructions');
  final status = j['status'];
  if (status != 'answered' && status != 'failed')
    invalid('A turn is answered or failed.');
  if (status == 'failed') {
    final e = jsonObject(j['error'], 'error');
    checkKeys(e, {'code', 'message'});
    _short(e, 'code', 64);
    _short(e, 'message', 2000);
  } else if (j['error'] != null) {
    invalid('Only a failed turn has an error.');
  }
  if (j['usage'] != null) {
    final u = jsonObject(j['usage'], 'usage');
    checkKeys(u, {'promptTokens', 'completionTokens'});
    for (final v in u.values) {
      if (v is! int || v < 0) invalid('usage counts are whole numbers.');
    }
  }
  final messages = j['messages'];
  if (messages is! List ||
      messages.isEmpty ||
      messages.length > assistantMaxTurnMessages)
    invalid('A turn has 1–$assistantMaxTurnMessages messages.');
  final asked = <String>{}, answered = <String>{};
  for (var i = 0; i < messages.length; i++) {
    final m = jsonObject(messages[i], 'message');
    final role = m['role'];
    if ((i == 0) != (role == 'user'))
      invalid('A turn starts with its one user message.');
    if (role == 'context' &&
        jsonObject(messages[i - 1], 'message')['role'] == 'assistant')
      invalid('Context summaries come directly after the question.');
    switch (role) {
      case 'context':
        checkKeys(m, {
          'role',
          'topic',
          'from',
          'until',
          'characters',
          'commands',
          'content',
        });
        _short(m, 'topic', 64);
        _short(m, 'from', 10);
        _short(m, 'until', 10);
        final content = _content(m['content'], 'content', allowEmpty: false);
        if (m['characters'] != content.length)
          invalid('characters is the length of the content.');
        final commands = m['commands'];
        if (commands is! List) invalid('commands is a list.');
        for (final raw in commands) {
          final c = jsonObject(raw, 'command');
          checkKeys(c, {'command', 'request'});
          _short(c, 'command');
          jsonObject(c['request'], 'request');
        }
      case 'user':
        checkKeys(m, {'role', 'content'});
        _content(m['content'], 'content', allowEmpty: false);
      case 'assistant':
        checkKeys(m, {'role', 'content', 'toolCalls'});
        _content(m['content'], 'content');
        final calls = m['toolCalls'];
        if (calls != null) {
          if (calls is! List || calls.isEmpty || calls.length > 64)
            invalid('toolCalls lists 1–64 calls.');
          for (final raw in calls) {
            final c = jsonObject(raw, 'tool call');
            checkKeys(c, {'id', 'name', 'arguments'});
            if (!asked.add(_short(c, 'id')))
              invalid('A tool call id is used once in a turn.');
            _short(c, 'name');
            _content(c['arguments'], 'arguments');
          }
        }
      case 'tool':
        checkKeys(m, {
          'role',
          'toolCallId',
          'name',
          'status',
          'characters',
          'commands',
          'content',
        });
        final id = _short(m, 'toolCallId');
        if (!asked.contains(id) || !answered.add(id))
          invalid('A tool result answers one earlier call of its turn.');
        _short(m, 'name');
        if (m['status'] != 'ok' && m['status'] != 'error')
          invalid('A tool result is ok or error.');
        final content = _content(m['content'], 'content');
        if (m['characters'] != content.length)
          invalid('characters is the length of the content.');
        final commands = m['commands'];
        if (commands is! List) invalid('commands is a list.');
        for (final raw in commands) {
          final c = jsonObject(raw, 'command');
          checkKeys(c, {'command', 'request'});
          _short(c, 'command');
          jsonObject(c['request'], 'request');
        }
      default:
        invalid('A message is from user, context, assistant or tool.');
    }
  }
  if (status == 'answered') {
    final last = jsonObject(messages.last, 'message');
    if (last['role'] != 'assistant' || last['toolCalls'] != null)
      invalid('An answered turn ends with the answer.');
    if (asked.length != answered.length)
      invalid('An answered turn has a result for every tool call.');
  }
  return j;
}

/// A stored conversation with an external AI service.
final class AssistantConversation {
  AssistantConversation._(this.json);

  factory AssistantConversation.fromJson(Object? input) {
    final j = jsonObject(input, 'conversation');
    checkKeys(j, {
      'schemaVersion',
      'id',
      'version',
      'title',
      'startedAt',
      'updatedAt',
      'turns',
    });
    if (j['schemaVersion'] != 1) invalid('Unsupported conversation version.');
    identifier(j, 'id');
    final version = j['version'];
    if (version is! int || version < 1) invalid('version is positive.');
    _short(j, 'title');
    final started = parseInstant(j['startedAt'], 'startedAt');
    if (parseInstant(j['updatedAt'], 'updatedAt').isBefore(started))
      invalid('updatedAt is not before startedAt.');
    final turns = j['turns'];
    if (turns is! List || turns.isEmpty || turns.length > assistantMaxTurns)
      invalid('A conversation has 1–$assistantMaxTurns turns.');
    for (final t in turns) {
      _turn(t);
    }
    if (version != turns.length)
      invalid('A conversation version counts its turns.');
    return AssistantConversation._(Map.unmodifiable(j));
  }

  /// A conversation of [turns] (the previous ones plus one new).
  factory AssistantConversation.of({
    required String id,
    required String startedAt,
    required String updatedAt,
    required List<Object?> turns,
  }) {
    final first = ((turns.first! as Map)['messages']! as List).first! as Map;
    final words = '${first['content']}'.trim().replaceAll(RegExp(r'\s+'), ' ');
    return AssistantConversation.fromJson({
      'schemaVersion': 1,
      'id': id,
      'version': turns.length,
      'title': words.length > 80 ? '${words.substring(0, 79)}…' : words,
      'startedAt': startedAt,
      'updatedAt': updatedAt,
      'turns': turns,
    });
  }

  final Map<String, Object?> json;
  String get id => json['id']! as String;
  int get version => json['version']! as int;
  String get title => json['title']! as String;
  String get startedAt => json['startedAt']! as String;
  String get updatedAt => json['updatedAt']! as String;
  List<Map<String, Object?>> get turns => [
    for (final t in json['turns']! as List) (t as Map).cast<String, Object?>(),
  ];
  Map<String, Object?> toJson() => json;

  /// Without the log: for lists.
  Map<String, Object?> summary() {
    final last = turns.last;
    return {
      'id': id,
      'version': version,
      'title': title,
      'startedAt': startedAt,
      'updatedAt': updatedAt,
      'turns': turns.length,
      'endpoint': last['endpoint'],
      'model': last['model'],
      'lastStatus': last['status'],
    };
  }

  /// The earlier answered turns as OpenAI-compatible chat messages. Failed
  /// turns stay in the log but are not sent again.
  List<Map<String, Object?>> chatMessages() => [
    for (final t in turns)
      if (t['status'] == 'answered')
        ...assistantTurnMessages(t['messages']! as List),
  ];
}

/// What separates the summaries sent with a question from the question.
const assistantQuestionMarker = 'My question:';

/// One turn's stored messages in the OpenAI-compatible chat format. Context
/// summaries go inside the question's message, before the question, so the
/// roles still alternate as chat templates expect.
List<Map<String, Object?>> assistantTurnMessages(List<Object?> messages) {
  final all = [for (final m in messages) m! as Map<Object?, Object?>];
  final context = [
    for (final m in all)
      if (m['role'] == 'context') '${m['content']}',
  ];
  return [
    for (final m in all)
      if (m['role'] == 'user' && context.isNotEmpty)
        {
          'role': 'user',
          'content':
              '${context.join('\n\n')}\n\n'
              '$assistantQuestionMarker ${m['content']}',
        }
      else if (m['role'] != 'context')
        assistantChatMessage(m),
  ];
}

/// One stored message in the OpenAI-compatible chat format.
Map<String, Object?> assistantChatMessage(Map<Object?, Object?> m) =>
    switch (m['role']) {
      'tool' => {
        'role': 'tool',
        'tool_call_id': m['toolCallId'],
        'content': m['content'],
      },
      'assistant' => {
        'role': 'assistant',
        'content': m['content'],
        if (m['toolCalls'] != null)
          'tool_calls': [
            for (final c in m['toolCalls']! as List)
              {
                'id': (c as Map)['id'],
                'type': 'function',
                'function': {'name': c['name'], 'arguments': c['arguments']},
              },
          ],
      },
      _ => {'role': 'user', 'content': m['content']},
    };
