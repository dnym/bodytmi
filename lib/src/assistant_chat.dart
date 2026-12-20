import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'assistant_tools.dart';

const assistantAskPolicy = 'bodytmi-assistant-ask/1';

/// The most characters of earlier turns sent along with a new question.
const assistantMaxContextCharacters = 400000;

/// Sent in place of the tools once a question has used its rounds
/// (a turn then has `limitReached`).
const assistantLimitMessage =
    '(BodyTMI: the limit on tool calls for this question is reached and no '
    'more tools can be called. Answer now from the results above, and say '
    'what you could not check.)';

/// What the user is told before anything is sent.
String assistantSendNotice(String endpoint) =>
    'Your messages and the records the tools read to answer them are sent '
    'to $endpoint. BodyTMI cannot control what that service keeps. Every '
    'tool result that was sent is kept in the conversation log.';

/// The service could not be reached and nothing was sent.
final class _NotSent implements Exception {
  _NotSent(this.message);
  final String message;
}

/// The exchange failed after a request went out.
final class _Failed implements Exception {
  _Failed(this.code, this.message);
  final String code, message;
}

Future<String?> _readKey(String? path) async {
  if (path == null) return null;
  final file = File(path);
  if (!await file.exists())
    throw BodyTmiException('not_found', 'Key file not found: $path.');
  if (await file.length() > 8192) invalid('The key file is too large.');
  final key = (await file.readAsString()).trim();
  if (key.isEmpty || key.contains(RegExp(r'\s')))
    invalid('The key file holds one key and nothing else.');
  return key;
}

/// How a request reaches the service: returns the HTTP status and body.
typedef AssistantTransport =
    Future<(int, String)> Function(
      Uri uri,
      Map<String, String> headers,
      String body,
      Duration timeout,
    );

/// Replaces the HTTP exchange (tests). A [SocketException] from it means
/// the service was unreachable.
AssistantTransport? assistantTransport;

const _keyZone = #bodytmiAssistantKey;

/// Runs [body] with [key] as the API key of `assistant ask` requests that
/// name no keyFile, so an app can pass a key from its keystore without
/// writing it to a file or into a request.
Future<T> withAssistantKey<T>(String? key, Future<T> Function() body) =>
    runZoned(body, zoneValues: {_keyZone: key});

Future<(int, String)> _post(
  Uri uri,
  Map<String, String> headers,
  String body,
  Duration timeout,
) async {
  final client = HttpClient()
    ..userAgent = 'BodyTMI/$applicationVersion'
    ..connectionTimeout = const Duration(seconds: 20);
  try {
    final HttpClientRequest request;
    try {
      request = await client.postUrl(uri);
    } on SocketException catch (e) {
      throw _NotSent('The service is unreachable: ${e.message}');
    } on TimeoutException {
      throw _NotSent('The service is unreachable: no connection in 20 s.');
    }
    headers.forEach(request.headers.set);
    request.add(utf8.encode(body));
    final response = await request.close().timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      if (bytes.length + chunk.length > 8 * 1024 * 1024)
        throw _Failed('response', 'The answer exceeds 8 MiB.');
      bytes.add(chunk);
    }
    return (
      response.statusCode,
      utf8.decode(bytes.takeBytes(), allowMalformed: true),
    );
  } finally {
    client.close(force: true);
  }
}

/// One chat-completions request; returns the first choice's message and
/// the usage block.
Future<(Map<String, Object?>, Map<String, Object?>?)> _complete(
  AssistantSettingsRevision settings,
  String? key,
  Map<String, Object?> body,
) async {
  final timeout = Duration(seconds: settings.timeoutSeconds);
  try {
    final int status;
    final String text;
    try {
      (status, text) = await (assistantTransport ?? _post)(
        Uri.parse('${settings.endpoint}/chat/completions'),
        {
          'content-type': 'application/json; charset=utf-8',
          'accept': 'application/json',
          if (key != null) 'authorization': 'Bearer $key',
        },
        jsonEncode(body),
        timeout,
      );
    } on SocketException catch (e) {
      if (assistantTransport == null) rethrow;
      throw _NotSent('The service is unreachable: ${e.message}');
    }
    if (status != 200) {
      final detail = text.trim().replaceAll(RegExp(r'\s+'), ' ');
      throw _Failed(
        'http-$status',
        'The service answered HTTP $status'
            '${detail.isEmpty ? '' : ': ${detail.length > 300 ? '${detail.substring(0, 300)}…' : detail}'}',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw _Failed('response', 'The service did not answer with JSON.');
    }
    final choices = decoded is Map ? decoded['choices'] : null;
    final message =
        choices is List && choices.isNotEmpty && choices.first is Map
        ? (choices.first as Map)['message']
        : null;
    if (message is! Map)
      throw _Failed('response', 'The answer holds no message.');
    final usage = decoded is Map ? decoded['usage'] : null;
    return (
      message.cast<String, Object?>(),
      usage is Map ? usage.cast<String, Object?>() : null,
    );
  } on SocketException catch (e) {
    throw _Failed('connection', 'The connection broke: ${e.message}');
  } on HttpException catch (e) {
    throw _Failed('connection', 'The connection broke: ${e.message}');
  } on TimeoutException {
    throw _Failed(
      'timeout',
      'The service did not answer within ${settings.timeoutSeconds} s.',
    );
  }
}

/// The tool calls of a service message, as stored: id, name and the
/// arguments as text.
List<Map<String, Object?>> _toolCalls(Map<String, Object?> message, int round) {
  final raw = message['tool_calls'];
  if (raw == null) return const [];
  if (raw is! List) throw _Failed('response', 'tool_calls is not a list.');
  if (raw.length > 16)
    throw _Failed('response', 'The service asked for over 16 tools at once.');
  final calls = <Map<String, Object?>>[];
  for (var i = 0; i < raw.length; i++) {
    final call = raw[i];
    final function = call is Map ? call['function'] : null;
    if (function is! Map || function['name'] is! String)
      throw _Failed('response', 'A tool call names no function.');
    final arguments = function['arguments'];
    final id = call is Map && call['id'] is String && call['id'] != ''
        ? call['id'] as String
        : 'call-$round-$i';
    final name = function['name'] as String;
    final text = arguments is String ? arguments : jsonEncode(arguments ?? {});
    if (name.isEmpty ||
        name.length > 200 ||
        id.length > 200 ||
        text.length > assistantMaxContentCharacters)
      throw _Failed('response', 'A tool call is malformed.');
    calls.add({'id': id, 'name': name, 'arguments': text});
  }
  return calls;
}

String _text(Object? content) {
  final text = content is String ? content : '';
  if (text.length > assistantMaxContentCharacters)
    throw _Failed('response', 'The answer is too long.');
  return text;
}

/// Asks one question in a new or existing conversation: sends it with the
/// tool definitions, runs the tools the service asks for, and stores the
/// whole exchange as one turn.
Future<Map<String, Object?>> askAssistant({
  required String database,
  required String conversationId,
  required int expectedVersion,
  required String message,
  required String now,
  required bool confirmSend,
  String? keyFile,
  String? exerciseDataset,
}) async {
  if (message.trim().isEmpty || message.length > assistantMaxMessageCharacters)
    invalid('message is text of 1–$assistantMaxMessageCharacters characters.');
  Future<T> stored<T>(Future<T> Function(AssistantService) body) async {
    final store = await TrainingStore.open(database);
    try {
      return await body(AssistantService(store));
    } finally {
      await store.close();
    }
  }

  final (settings, before) = await stored(
    (s) async => (await s.settingsRevision(), await s.find(conversationId)),
  );
  if (settings == null)
    throw const BodyTmiException(
      'conflict',
      'The assistant is not configured; use assistant configure first.',
    );
  if ((before?.version ?? 0) != expectedVersion)
    throw BodyTmiException(
      'conflict',
      'Conversation $conversationId changed or exists.',
    );
  if (before != null && before.turns.length >= assistantMaxTurns)
    throw const BodyTmiException(
      'conflict',
      'The conversation is full; start a new one.',
    );
  // Sending to a place this conversation has not been sent to needs a yes.
  final knownPlace = before?.turns.last['endpoint'] == settings.endpoint;
  if (!knownPlace && !confirmSend)
    invalid(
      '${assistantSendNotice(settings.endpoint)} Repeat with '
      'confirmSend:true to send.',
    );
  final key = await _readKey(keyFile) ?? Zone.current[_keyZone] as String?;
  final instructions = assistantInstructions(now);
  final history = before?.chatMessages() ?? const [];
  final context = history.fold<int>(0, (n, m) => n + jsonEncode(m).length);
  if (context > assistantMaxContextCharacters)
    throw const BodyTmiException(
      'conflict',
      'The conversation is too long to send again; start a new one.',
    );

  final log = <Map<String, Object?>>[
    {'role': 'user', 'content': message},
  ];
  int? promptTokens, completionTokens;
  var limitReached = false;
  Map<String, Object?>? error;
  final tools = assistantToolDefinitions();
  try {
    for (var round = 0; ; round++) {
      final last = round >= settings.maxRounds;
      if (last) limitReached = true;
      final Map<String, Object?> reply;
      final Map<String, Object?>? usage;
      try {
        (reply, usage) = await _complete(settings, key, {
          'model': settings.model,
          'messages': [
            {'role': 'system', 'content': instructions},
            ...history,
            for (final m in log) assistantChatMessage(m),
            // Not every service honours tool_choice, so the last request
            // carries no tools and says so.
            if (last) {'role': 'user', 'content': assistantLimitMessage},
          ],
          if (!last) 'tools': tools,
        });
      } on _NotSent catch (e) {
        // Nothing left the app on the first request: nothing to record.
        if (round == 0) throw BodyTmiException('io', e.message);
        throw _Failed('connection', e.message);
      }
      if (usage?['prompt_tokens'] case final int n when n >= 0)
        promptTokens = (promptTokens ?? 0) + n;
      if (usage?['completion_tokens'] case final int n when n >= 0)
        completionTokens = (completionTokens ?? 0) + n;
      final calls = _toolCalls(reply, round);
      final content = _text(reply['content']);
      if (calls.isEmpty) {
        if (content.trim().isEmpty)
          throw _Failed('response', 'The service gave an empty answer.');
        log.add({'role': 'assistant', 'content': content});
        break;
      }
      if (last)
        throw _Failed(
          'rounds',
          'The service kept asking for tools after ${settings.maxRounds} '
              'rounds and gave no answer.',
        );
      log.add({'role': 'assistant', 'content': content, 'toolCalls': calls});
      for (final call in calls) {
        final result = await callAssistantTool(
          database: database,
          tool: call['name']! as String,
          arguments: call['arguments'],
          now: now,
          maxCharacters: settings.maxCharacters,
          exerciseDataset: exerciseDataset,
        );
        final text = jsonEncode(result['result']);
        log.add({
          'role': 'tool',
          'toolCallId': call['id'],
          'name': call['name'],
          'status': result['status'],
          'characters': text.length,
          'commands': result['commands'],
          'content': text,
        });
        if (log.length > assistantMaxTurnMessages - 2)
          throw _Failed('rounds', 'The exchange grew too long.');
      }
    }
  } on _Failed catch (e) {
    error = {'code': e.code, 'message': e.message};
  }

  final turn = <String, Object?>{
    'at': now,
    'endpoint': settings.endpoint,
    'model': settings.model,
    'instructions': instructions,
    'status': error == null ? 'answered' : 'failed',
    'error': ?error,
    if (limitReached) 'limitReached': true,
    'messages': log,
    if (promptTokens != null || completionTokens != null)
      'usage': {
        'promptTokens': ?promptTokens,
        'completionTokens': ?completionTokens,
      },
  };
  final next = AssistantConversation.of(
    id: conversationId,
    startedAt: before?.startedAt ?? now,
    updatedAt:
        before != null &&
            parseInstant(
              now,
              'now',
            ).isBefore(parseInstant(before.updatedAt, 'updatedAt'))
        ? before.updatedAt
        : now,
    turns: [...?before?.turns, turn],
  );
  await stored((s) => s.save(next, expectedVersion));
  return {
    'policy': assistantAskPolicy,
    'conversation': next.summary(),
    'status': turn['status'],
    'error': ?error,
    'answer': error != null
        ? null
        : {
            'from': {'endpoint': settings.endpoint, 'model': settings.model},
            'content': log.last['content'],
            'note':
                'Written by the service above, not by BodyTMI. Check it '
                'against the tool results in the turn.',
          },
    'turn': turn,
  };
}
