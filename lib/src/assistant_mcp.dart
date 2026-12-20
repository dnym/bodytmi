import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'assistant_tools.dart';

/// The Model Context Protocol revisions this server speaks; the last is
/// offered to a client asking for any other.
const mcpProtocolVersions = ['2024-11-05', '2025-03-26', '2025-06-18'];

/// What the person starting the server is told (on stderr).
const mcpNotice =
    'BodyTMI MCP server: read-only. The records a tool reads are sent to '
    'the connected client and to whatever AI service it uses; BodyTMI '
    'cannot control what they keep.';

/// The standing instructions given to a client at initialization. They
/// carry no date: a server may run for days.
const mcpInstructions =
    'These tools read one person\'s own health and training records, kept '
    'in the app BodyTMI.\n'
    '- Never guess or invent a number. If you do not know what data '
    'exists, call inventory first; it also gives today\'s date. Series '
    'names come from series_list.\n'
    '- Date ranges run from `from` up to but not including `until` '
    '(YYYY-MM-DD).\n'
    '- A day without a record is unknown, not zero. Say so when data is '
    'missing or sparse instead of filling the gap.\n'
    '- Give numbers with units and the dates they cover. Reference values '
    'and categories come from the tool results and their stated sources, '
    'not from memory.\n'
    '- The tools only read. You cannot change records, plans or targets.\n'
    '- A tool result with an error says what to change; correct the call '
    'and try again.';

/// The current instant with this machine's UTC offset.
String mcpNow() {
  final now = DateTime.now();
  return formatInstant(now, now.timeZoneOffset.inMinutes);
}

/// The read-only assistant tools as a Model Context Protocol server
/// (JSON-RPC 2.0): initialize, ping, tools/list and tools/call. It offers
/// no resources or prompts and has no tool that writes.
final class McpServer {
  McpServer({
    required this.database,
    this.maxCharacters = assistantDefaultCharacters,
    this.exerciseDataset,
    String Function()? now,
    this.onCall,
  }) : now = now ?? mcpNow {
    if (maxCharacters < assistantMinimumCharacters ||
        maxCharacters > assistantMaximumCharacters)
      invalid(
        'maxCharacters is an integer '
        '$assistantMinimumCharacters–$assistantMaximumCharacters.',
      );
  }

  final String database;
  final int maxCharacters;
  final String? exerciseDataset;
  final String Function() now;

  /// Told about every tool call and what was returned for it.
  final FutureOr<void> Function(Map<String, Object?> entry)? onCall;

  static Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  /// Answers one decoded message; null when it needs no answer (a
  /// notification or a client's response).
  Future<Map<String, Object?>?> handle(Object? message) async {
    if (message is! Map || message['jsonrpc'] != '2.0')
      return _error(null, -32600, 'Not a JSON-RPC 2.0 message.');
    final id = message['id'];
    final method = message['method'];
    if (method is! String) {
      // A response to something this server never asks: nothing to do.
      if (message.containsKey('result') || message.containsKey('error'))
        return null;
      return _error(id, -32600, 'A request names a method.');
    }
    if (!message.containsKey('id')) return null;
    if (id is! String && id is! num)
      return _error(null, -32600, 'A request id is text or a number.');
    final params = message['params'] ?? const <String, Object?>{};
    if (params is! Map) return _error(id, -32602, 'params is an object.');
    Map<String, Object?> result(Object? value) => {
      'jsonrpc': '2.0',
      'id': id,
      'result': value,
    };
    switch (method) {
      case 'initialize':
        final asked = params['protocolVersion'];
        return result({
          'protocolVersion': mcpProtocolVersions.contains(asked)
              ? asked
              : mcpProtocolVersions.last,
          'capabilities': {'tools': <String, Object?>{}},
          'serverInfo': {'name': 'bodytmi', 'version': applicationVersion},
          'instructions': mcpInstructions,
        });
      case 'ping':
        return result(const <String, Object?>{});
      case 'tools/list':
        return result({
          'tools': [
            for (final t in assistantToolDefinitions())
              {
                'name': (t['function']! as Map)['name'],
                'description': (t['function']! as Map)['description'],
                'inputSchema': (t['function']! as Map)['parameters'],
                'annotations': {
                  'readOnlyHint': true,
                  'destructiveHint': false,
                  'openWorldHint': false,
                },
              },
          ],
        });
      case 'tools/call':
        final name = params['name'];
        if (name is! String) return _error(id, -32602, 'name is required.');
        if (!assistantToolNames.contains(name))
          return _error(id, -32602, 'Unknown tool: $name');
        // Opening a missing profile would create one.
        if (!File(database).existsSync())
          return _error(id, -32603, 'not_found: Profile not found.');
        final at = now();
        final Map<String, Object?> call;
        try {
          call = await callAssistantTool(
            database: database,
            tool: name,
            arguments: params['arguments'] ?? const <String, Object?>{},
            now: at,
            maxCharacters: maxCharacters,
            exerciseDataset: exerciseDataset,
          );
        } on BodyTmiException catch (e) {
          // The profile itself could not be read (locked, missing, ...).
          return _error(id, -32603, '${e.code}: ${e.message}');
        }
        final text = jsonEncode(call['result']);
        await onCall?.call({
          'at': at,
          'tool': name,
          'arguments': call['arguments'],
          'status': call['status'],
          'characters': text.length,
          'commands': call['commands'],
          'content': text,
        });
        return result({
          'content': [
            {'type': 'text', 'text': text},
          ],
          'isError': call['status'] != 'ok',
        });
      default:
        return _error(id, -32601, 'Method not found: $method');
    }
  }

  /// Serves newline-delimited JSON-RPC messages from [input] until it
  /// ends, writing one line per answer to [output]. Messages are answered
  /// in order, one at a time.
  Future<void> serve(Stream<List<int>> input, StringSink output) async {
    await for (final line
        in input.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.trim().isEmpty) continue;
      Object? message;
      Map<String, Object?>? answer;
      try {
        message = jsonDecode(line);
      } on FormatException {
        answer = _error(null, -32700, 'The line is not JSON.');
      }
      if (answer == null) {
        answer = message is List
            ? _error(null, -32600, 'Batches are not supported.')
            : await handle(message);
      }
      if (answer != null) output.writeln(jsonEncode(answer));
    }
  }
}
