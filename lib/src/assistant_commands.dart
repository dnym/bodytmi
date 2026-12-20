import 'package:bodytmi_core/bodytmi_core.dart';

import 'assistant_tools.dart';

/// The AI tool layer (D25): the read-only tools an external AI service may
/// call, and running one of them.
const assistantCommandNames = ['assistant tools', 'assistant call'];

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
