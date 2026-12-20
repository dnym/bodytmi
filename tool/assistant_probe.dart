// Development probe for the assistant tools: asks an OpenAI-compatible chat
// endpoint questions about a profile and prints every tool call, so tool
// names, descriptions and result sizes can be judged against a real model.
// It sends profile data to the endpoint you name: use a demo profile.
//
//   dart run tool/assistant_probe.dart --endpoint http://host:port/v1 \
//     --model NAME --database demo.sqlite --now 2026-12-20T12:00:00+01:00 \
//     [--dataset data/exercises/openexercisedb.json.gz] [--rounds 8] \
//     "question" ["question" ...]
//
// The API key is read from the environment variable BODYTMI_AI_KEY.
import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';

Future<void> main(List<String> arguments) async {
  final options = <String, String>{};
  final questions = <String>[];
  for (var i = 0; i < arguments.length; i++) {
    if (arguments[i].startsWith('--')) {
      options[arguments[i].substring(2)] = arguments[++i];
    } else {
      questions.add(arguments[i]);
    }
  }
  final endpoint = options['endpoint'], model = options['model'];
  final database = options['database'], now = options['now'];
  if (endpoint == null ||
      model == null ||
      database == null ||
      now == null ||
      questions.isEmpty) {
    stderr.writeln(
      'Usage: --endpoint URL --model NAME --database FILE --now INSTANT '
      '[--dataset FILE] [--rounds N] "question" ...',
    );
    exitCode = 64;
    return;
  }
  final rounds = int.parse(options['rounds'] ?? '8');
  final setup =
      (await executeCommand('assistant tools', {
            'schemaVersion': 1,
            'now': now,
          }))['data']
          as Map<String, Object?>;
  final definitions = jsonEncode(setup['tools']);
  stdout.writeln(
    'Tool definitions: ${definitions.length} characters, instructions: '
    '${(setup['instructions'] as String).length}.',
  );
  final client = HttpClient();
  try {
    for (final question in questions) {
      stdout.writeln('\n=== $question');
      final messages = <Map<String, Object?>>[
        {'role': 'system', 'content': setup['instructions']},
        {'role': 'user', 'content': question},
      ];
      var sent = 0;
      for (var round = 0; ; round++) {
        final request = await client.postUrl(
          Uri.parse('$endpoint/chat/completions'),
        );
        request.headers.contentType = ContentType.json;
        final key = Platform.environment['BODYTMI_AI_KEY'];
        if (key != null) request.headers.set('Authorization', 'Bearer $key');
        request.add(
          utf8.encode(
            jsonEncode({
              'model': model,
              'messages': messages,
              'tools': setup['tools'],
              if (round >= rounds) 'tool_choice': 'none',
            }),
          ),
        );
        final response = await request.close();
        final body = await utf8.decodeStream(response);
        if (response.statusCode != 200) {
          stdout.writeln('HTTP ${response.statusCode}: $body');
          break;
        }
        final message =
            ((jsonDecode(body) as Map)['choices'] as List).first['message']
                as Map;
        final calls = (message['tool_calls'] as List?) ?? const [];
        messages.add({
          'role': 'assistant',
          'content': message['content'] ?? '',
          if (calls.isNotEmpty) 'tool_calls': calls,
        });
        if (calls.isEmpty) {
          stdout.writeln(
            '--- answer after $round round(s), $sent result characters:\n'
            '${message['content']}',
          );
          break;
        }
        for (final call in calls) {
          final function = (call as Map)['function'] as Map;
          final data =
              (await executeCommand('assistant call', {
                    'schemaVersion': 1,
                    'database': database,
                    'tool': function['name'],
                    'arguments': function['arguments'],
                    'now': now,
                    'exerciseDataset': ?options['dataset'],
                  }))['data']
                  as Map<String, Object?>;
          final content = jsonEncode(data['result']);
          sent += content.length;
          stdout.writeln(
            '  ${function['name']} ${function['arguments']} -> '
            '${data['status']}, ${content.length} characters'
            '${data['status'] == 'error' ? ': $content' : ''}',
          );
          messages.add({
            'role': 'tool',
            'tool_call_id': call['id'],
            'content': content,
          });
        }
      }
    }
  } finally {
    client.close(force: true);
  }
}
