import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'assistant_chat.dart';
import 'assistant_pack.dart';
import 'assistant_tools.dart';

/// The AI tool layer (D25): the read-only tools an external AI service may
/// call, and running one of them.
const assistantCommandNames = [
  'assistant tools',
  'assistant call',
  'assistant pack',
  'assistant settings',
  'assistant configure',
  'assistant ask',
  'assistant conversations',
  'assistant show',
  'assistant delete',
  'assistant delete-all',
];

Future<Map<String, Object?>> executeAssistant(
  String command,
  Map<String, Object?> request,
) async {
  String now() {
    final value = requiredString(request, 'now');
    parseInstant(value, 'now');
    return value;
  }

  if (command == 'assistant tools') {
    checkKeys(request, {'schemaVersion', 'now'});
    return {
      'schemaVersion': 1,
      'data': {
        'policy': assistantToolsPolicy,
        'instructions': assistantInstructions(now()),
        'tools': assistantToolDefinitions(),
        'readCommands': assistantReadCommands.toList(),
        'defaultMaxCharacters': assistantDefaultCharacters,
      },
    };
  }
  if (command == 'assistant pack') {
    checkKeys(request, {
      'schemaVersion',
      'database',
      'topic',
      'from',
      'until',
      'now',
      'format',
      'maxCharacters',
      'exerciseDataset',
    });
    final max = request['maxCharacters'] ?? assistantPackDefaultCharacters;
    if (max is! int) invalid('maxCharacters is an integer.');
    final dataset = request['exerciseDataset'];
    if (dataset != null && dataset is! String)
      invalid('exerciseDataset is a file path when given.');
    final format = request['format'] ?? 'markdown';
    if (format is! String) invalid('format is markdown or json.');
    return {
      'schemaVersion': 1,
      'data': await assistantPack(
        database: requiredString(request, 'database'),
        topic: requiredString(request, 'topic'),
        from: requiredString(request, 'from'),
        until: requiredString(request, 'until'),
        now: now(),
        format: format,
        maxCharacters: max,
        exerciseDataset: dataset as String?,
      ),
    };
  }
  if (command != 'assistant call') return _conversations(command, request, now);
  checkKeys(request, {
    'schemaVersion',
    'database',
    'tool',
    'arguments',
    'now',
    'maxCharacters',
    'exerciseDataset',
  });
  final max = request['maxCharacters'] ?? assistantDefaultCharacters;
  if (max is! int ||
      max < assistantMinimumCharacters ||
      max > assistantMaximumCharacters)
    invalid(
      'maxCharacters is an integer '
      '$assistantMinimumCharacters–$assistantMaximumCharacters.',
    );
  final dataset = request['exerciseDataset'];
  if (dataset != null && dataset is! String)
    invalid('exerciseDataset is a file path when given.');
  return {
    'schemaVersion': 1,
    'data': await callAssistantTool(
      database: requiredString(request, 'database'),
      tool: requiredString(request, 'tool'),
      arguments: request['arguments'] ?? const <String, Object?>{},
      now: now(),
      maxCharacters: max,
      exerciseDataset: dataset as String?,
    ),
  };
}

Future<Map<String, Object?>> _conversations(
  String command,
  Map<String, Object?> request,
  String Function() now,
) async {
  final fields = switch (command) {
    'assistant settings' || 'assistant conversations' => <String>{},
    'assistant configure' => {'settings', 'expectedRevision'},
    'assistant ask' => {
      'conversationId',
      'expectedVersion',
      'message',
      'now',
      'confirmSend',
      'keyFile',
      'exerciseDataset',
      'context',
    },
    'assistant show' => {'conversationId'},
    'assistant delete' => {'conversationId', 'expectedVersion', 'confirm'},
    'assistant delete-all' => {'confirm'},
    _ => invalid('Unknown command.'),
  };
  checkKeys(request, {'schemaVersion', 'database', ...fields});
  int version(String key) {
    final v = request[key];
    if (v is! int || v < 0) invalid('$key is a whole number, 0 or more.');
    return v;
  }

  bool flag(String key) {
    final v = request[key] ?? false;
    if (v is! bool) invalid('$key is true or false.');
    return v;
  }

  String? path(String key) {
    final v = request[key];
    if (v != null && v is! String) invalid('$key is a file path when given.');
    return v as String?;
  }

  Map<String, Object?> ok(Object? data) => {'schemaVersion': 1, 'data': data};
  final database = requiredString(request, 'database');
  if (command == 'assistant ask')
    return ok(
      await askAssistant(
        database: database,
        conversationId: identifier(request, 'conversationId'),
        expectedVersion: version('expectedVersion'),
        message: requiredString(request, 'message'),
        now: now(),
        confirmSend: flag('confirmSend'),
        keyFile: path('keyFile'),
        exerciseDataset: path('exerciseDataset'),
        context: request['context'],
      ),
    );
  final store = await TrainingStore.open(database);
  try {
    final service = AssistantService(store);
    switch (command) {
      case 'assistant settings':
        final s = await service.settingsRevision();
        return ok({
          'configured': s != null,
          'revision': s?.number ?? 0,
          'settings': s?.toJson(),
          'notice': s == null
              ? null
              : assistantSendNotice(s.endpoint, mode: s.mode),
          'key':
              'The API key is not stored in the profile; assistant ask '
              'takes keyFile.',
        });
      case 'assistant configure':
        final s = await service.configure(
          request['settings'],
          version('expectedRevision'),
        );
        return ok({
          'settings': s.toJson(),
          'notice': assistantSendNotice(s.endpoint, mode: s.mode),
        });
      case 'assistant conversations':
        return ok({
          'conversations': [
            for (final c in await service.conversations()) c.summary(),
          ],
        });
      case 'assistant show':
        return ok(
          (await service.conversation(
            identifier(request, 'conversationId'),
          )).toJson(),
        );
      case 'assistant delete':
        if (!flag('confirm')) invalid('Deleting needs confirm:true.');
        final id = identifier(request, 'conversationId');
        await service.delete(id, version('expectedVersion'));
        return ok({'deleted': id});
      default:
        if (!flag('confirm')) invalid('Deleting needs confirm:true.');
        return ok({'deleted': await service.deleteAll()});
    }
  } finally {
    await store.close();
  }
}
