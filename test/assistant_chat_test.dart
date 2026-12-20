import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

/// A scripted OpenAI-compatible endpoint: each request takes the next
/// reply and is recorded.
final class _Service {
  _Service(this.server) {
    server.listen((request) async {
      final body = jsonDecode(await utf8.decodeStream(request)) as Map;
      requests.add((
        path: request.uri.path,
        authorization: request.headers.value('authorization'),
        body: body.cast<String, Object?>(),
      ));
      final (status, reply) = replies.isEmpty
          ? (500, 'no reply scripted')
          : replies.removeAt(0);
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(reply is String ? reply : jsonEncode(reply));
      await request.response.close();
    });
  }
  final HttpServer server;
  final requests =
      <({String path, String? authorization, Map<String, Object?> body})>[];
  final replies = <(int, Object)>[];
  String get endpoint => 'http://127.0.0.1:${server.port}/v1';

  void answer(String content) => replies.add((
    200,
    {
      'choices': [
        {
          'message': {'role': 'assistant', 'content': content},
        },
      ],
      'usage': {'prompt_tokens': 100, 'completion_tokens': 7},
    },
  ));
  void tools(List<(String, String)> calls, {bool ids = true}) => replies.add((
    200,
    {
      'choices': [
        {
          'message': {
            'role': 'assistant',
            'content': null,
            'tool_calls': [
              for (final (i, (name, arguments)) in calls.indexed)
                {
                  if (ids) 'id': 'call-${requests.length}-$i-$name',
                  'type': 'function',
                  'function': {'name': name, 'arguments': arguments},
                },
            ],
          },
        },
      ],
      'usage': {'prompt_tokens': 50, 'completion_tokens': 5},
    },
  ));
}

void assistantChatTests() {
  test('stored conversations are checked', () {
    Map<String, Object?> conversation(List<Object?> messages, {int? version}) =>
        {
          'schemaVersion': 1,
          'id': 'c',
          'version': version ?? 1,
          'title': 'Hello',
          'startedAt': '2026-12-09T12:00:00+01:00',
          'updatedAt': '2026-12-09T12:00:00+01:00',
          'turns': [
            {
              'at': '2026-12-09T12:00:00+01:00',
              'endpoint': 'http://localhost:1/v1',
              'model': 'm',
              'instructions': 'i',
              'status': 'answered',
              'messages': messages,
            },
          ],
        };
    const user = {'role': 'user', 'content': 'Hello'};
    const call = {
      'role': 'assistant',
      'content': '',
      'toolCalls': [
        {'id': 'a', 'name': 'inventory', 'arguments': '{}'},
      ],
    };
    const result = {
      'role': 'tool',
      'toolCallId': 'a',
      'name': 'inventory',
      'status': 'ok',
      'characters': 2,
      'commands': <Object?>[],
      'content': '{}',
    };
    const answer = {'role': 'assistant', 'content': 'Hi'};
    final good = AssistantConversation.fromJson(
      conversation([user, call, result, answer]),
    );
    jsonEqual(good.chatMessages(), [
      user,
      {
        'role': 'assistant',
        'content': '',
        'tool_calls': [
          {
            'id': 'a',
            'type': 'function',
            'function': {'name': 'inventory', 'arguments': '{}'},
          },
        ],
      },
      {'role': 'tool', 'tool_call_id': 'a', 'content': '{}'},
      answer,
    ]);
    for (final bad in [
      conversation([answer]),
      conversation([user, call, answer]),
      conversation([user, result, answer]),
      conversation([user, call, result, result, answer]),
      conversation([user, call, result]),
      conversation([user, user, answer]),
      conversation([
        user,
        call,
        {...result, 'characters': 3},
        answer,
      ]),
      conversation([user, answer], version: 2),
    ])
      rejects(() => AssistantConversation.fromJson(bad));
    for (final endpoint in [
      'ftp://host/v1',
      'http://user:pw@host/v1',
      'http://host/v1?key=1',
      'host',
      '',
    ])
      rejects(() => assistantEndpoint(endpoint));
    equal(assistantEndpoint('https://host:1/v1//'), 'https://host:1/v1');
  });

  test('assistant conversations run tools and are stored', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-chat-');
    final service = _Service(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    try {
      final db = '${dir.path}/profile.sqlite';
      final keyFile = '${dir.path}/key.txt';
      await File(keyFile).writeAsString('sekret-key\n');
      const now = '2026-12-09T12:00:00+01:00';
      Future<Map<String, Object?>> run(
        String action, [
        Map<String, Object?> fields = const {},
      ]) async =>
          (await executeCommand('assistant $action', {
                'schemaVersion': 1,
                'database': db,
                ...fields,
              }))['data']!
              as Map<String, Object?>;
      Future<void> fails(
        String action,
        Map<String, Object?> fields,
        String code, [
        String part = '',
      ]) async {
        try {
          await run(action, fields);
        } on BodyTmiException catch (e) {
          check(e.code == code && e.message.contains(part), '$e');
          return;
        }
        throw StateError('$action $fields was accepted.');
      }

      Map<String, Object?> ask(
        String id,
        int version,
        String message, {
        bool confirm = false,
        String at = now,
      }) => {
        'conversationId': id,
        'expectedVersion': version,
        'message': message,
        'now': at,
        if (confirm) 'confirmSend': true,
        'keyFile': keyFile,
      };

      // Nothing configured yet.
      equal((await run('settings'))['configured'], false);
      await fails('ask', ask('c1', 0, 'Hi', confirm: true), 'conflict');
      for (final bad in <Map<String, Object?>>[
        {'endpoint': 'ftp://x/v1', 'model': 'm'},
        {'endpoint': service.endpoint},
        {'endpoint': service.endpoint, 'model': 'm', 'maxRounds': 0},
        {'endpoint': service.endpoint, 'model': 'm', 'apiKey': 'k'},
      ])
        await fails('configure', {
          'settings': bad,
          'expectedRevision': 0,
        }, 'validation');
      final configured = await run('configure', {
        'settings': {'endpoint': '${service.endpoint}/', 'model': 'test-model'},
        'expectedRevision': 0,
      });
      equal((configured['settings']! as Map)['endpoint'], service.endpoint);
      check('${configured['notice']}'.contains(service.endpoint));
      await fails('configure', {
        'settings': {'endpoint': service.endpoint, 'model': 'x'},
        'expectedRevision': 0,
      }, 'conflict');

      // Sending needs a yes first; nothing goes out without it.
      await fails('ask', ask('c1', 0, 'Hi'), 'validation', 'confirmSend:true');
      await fails('ask', {
        ...ask('c1', 0, 'Hi', confirm: true),
        'keyFile': '${dir.path}/none',
      }, 'not_found');
      equal(service.requests.length, 0);

      // A question answered through two tool calls, one of them wrong.
      service.tools([('inventory', '{}'), ('weather', '{"city":"x"}')]);
      service.answer('You have no records yet.');
      final first = await run(
        'ask',
        ask('c1', 0, '  What do I\nhave?  ', confirm: true),
      );
      equal(first['policy'], 'bodytmi-assistant-ask/1');
      equal(first['status'], 'answered');
      final answer = first['answer']! as Map;
      equal(answer['content'], 'You have no records yet.');
      jsonEqual(answer['from'], {
        'endpoint': service.endpoint,
        'model': 'test-model',
      });
      final summary = first['conversation']! as Map;
      equal(summary['version'], 1);
      equal(summary['title'], 'What do I have?');
      final turn = first['turn']! as Map;
      jsonEqual(turn['usage'], {'promptTokens': 150, 'completionTokens': 12});
      final log = [for (final m in turn['messages']! as List) m as Map];
      jsonEqual(
        [for (final m in log) m['role']],
        ['user', 'assistant', 'tool', 'tool', 'assistant'],
      );
      equal(log[2]['status'], 'ok');
      equal(
        ((log[2]['commands']! as List).single as Map)['command'],
        'inventory show',
      );
      equal(log[3]['status'], 'error');
      check('${log[3]['content']}'.contains('unknown-tool'));
      equal(log[3]['characters'], (log[3]['content']! as String).length);

      // What went out.
      equal(service.requests.length, 2);
      final sent = service.requests.first;
      equal(sent.path, '/v1/chat/completions');
      equal(sent.authorization, 'Bearer sekret-key');
      equal(sent.body['model'], 'test-model');
      equal((sent.body['tools']! as List).length, assistantToolNames.length);
      final sentMessages = sent.body['messages']! as List;
      equal(sentMessages.length, 2);
      check(
        '${(sentMessages.first as Map)['content']}'.contains(
          'Today is 2026-12-09',
        ),
      );
      final second = service.requests[1].body['messages']! as List;
      equal(second.length, 5);
      equal((second[3] as Map)['role'], 'tool');
      equal((second[3] as Map)['content'], log[2]['content']);
      check(((second[2] as Map)['tool_calls']! as List).length == 2);

      // Continuing sends the earlier turn along and needs no new yes.
      await fails('ask', ask('c1', 0, 'Again?'), 'conflict');
      await fails('ask', ask('c1', 2, 'Again?'), 'conflict');
      equal(service.requests.length, 2);
      service.answer('Still none.');
      final next = await run(
        'ask',
        ask('c1', 1, 'And now?', at: '2026-12-09T12:05:00+01:00'),
      );
      equal((next['conversation']! as Map)['version'], 2);
      equal((service.requests.last.body['messages']! as List).length, 7);

      // A failure after sending is kept as a failed turn...
      service.tools([('inventory', '{}')], ids: false);
      service.replies.add((500, 'model crashed'));
      final failed = await run('ask', ask('c1', 2, 'Third?'));
      equal(failed['status'], 'failed');
      equal(failed['answer'], null);
      equal((failed['error']! as Map)['code'], 'http-500');
      check(
        '${(failed['error']! as Map)['message']}'.contains('model crashed'),
      );
      equal((failed['conversation']! as Map)['version'], 3);
      equal(((failed['turn']! as Map)['messages']! as List).length, 3);
      // ...and is not sent again.
      service.replies.add((200, 'not json'));
      final garbled = await run('ask', ask('c1', 3, 'Fourth?'));
      equal((garbled['error']! as Map)['code'], 'response');
      equal((service.requests.last.body['messages']! as List).length, 9);

      // The tool-call limit: the last request has no tools and says so.
      await run('configure', {
        'settings': {
          'endpoint': service.endpoint,
          'model': 'test-model',
          'maxRounds': 1,
        },
        'expectedRevision': 1,
      });
      service.tools([('inventory', '{}')]);
      service.answer('From what I have: nothing.');
      final limited = await run('ask', ask('c2', 0, 'Dig deep', confirm: true));
      equal(limited['status'], 'answered');
      equal((limited['turn']! as Map)['limitReached'], true);
      final lastRequest = service.requests.last.body;
      check(!lastRequest.containsKey('tools'));
      equal(
        ((lastRequest['messages']! as List).last as Map)['content'],
        assistantLimitMessage,
      );
      service.tools([('inventory', '{}')]);
      service.tools([('inventory', '{}')]);
      final stuck = await run('ask', ask('c2', 1, 'Dig deeper'));
      equal((stuck['error']! as Map)['code'], 'rounds');

      // Another place needs a new yes, also in an existing conversation.
      final other = _Service(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      try {
        await run('configure', {
          'settings': {'endpoint': other.endpoint, 'model': 'other'},
          'expectedRevision': 2,
        });
        await fails('ask', ask('c1', 4, 'Hi'), 'validation', other.endpoint);
        other.answer('Hello from elsewhere.');
        final moved = await run('ask', ask('c1', 4, 'Hi', confirm: true));
        equal((moved['conversation']! as Map)['model'], 'other');
        equal(other.requests.length, 1);
      } finally {
        await other.server.close(force: true);
      }
      // An unreachable service on the first request: nothing is recorded.
      await fails('ask', ask('c1', 5, 'Anyone?'), 'io', 'unreachable');
      await fails('ask', ask('c9', 0, 'Anyone?', confirm: true), 'io');

      // Lists, the full log, backups and deleting.
      final list = [
        for (final c in (await run('conversations'))['conversations']! as List)
          c as Map,
      ];
      jsonEqual([for (final c in list) c['id']], ['c1', 'c2']);
      equal(list.first['turns'], 5);
      equal(list.first['lastStatus'], 'answered');
      final shown = await run('show', {'conversationId': 'c1'});
      equal((shown['turns']! as List).length, 5);
      check(!jsonEncode(shown).contains('sekret-key'));
      await fails('show', {'conversationId': 'nope'}, 'not_found');

      final export = '${dir.path}/export.json';
      await executeCommand('archive export', {
        'schemaVersion': 1,
        'database': db,
        'destination': export,
      });
      final exported = await File(export).readAsString();
      check(exported.contains('You have no records yet.'));
      check(exported.contains('assistant-settings'));
      check(!exported.contains('sekret-key'));
      await executeCommand('archive validate', {
        'schemaVersion': 1,
        'source': export,
      });
      final restored = '${dir.path}/restored.sqlite';
      await executeCommand('archive restore', {
        'schemaVersion': 1,
        'database': restored,
        'source': export,
        'recoveryDestination': '${dir.path}/recovery',
        'confirm': true,
      });
      jsonEqual(
        (await executeCommand('assistant show', {
          'schemaVersion': 1,
          'database': restored,
          'conversationId': 'c1',
        }))['data'],
        shown,
      );

      await fails('delete', {
        'conversationId': 'c2',
        'expectedVersion': 2,
      }, 'validation');
      await fails('delete', {
        'conversationId': 'c2',
        'expectedVersion': 1,
        'confirm': true,
      }, 'conflict');
      await run('delete', {
        'conversationId': 'c2',
        'expectedVersion': 2,
        'confirm': true,
      });
      await fails('delete-all', {}, 'validation');
      equal((await run('delete-all', {'confirm': true}))['deleted'], 1);
      jsonEqual((await run('conversations'))['conversations'], <Object?>[]);
      // Settings stay.
      equal((await run('settings'))['revision'], 3);
    } finally {
      await service.server.close(force: true);
      await dir.delete(recursive: true);
    }
  });
  test('assistant context mode sends summaries instead of tools', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-context-');
    final service = _Service(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    try {
      final db = '${dir.path}/profile.sqlite';
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      const now = '2026-12-09T12:00:00+01:00';
      Future<Map<String, Object?>> run(
        String action,
        Map<String, Object?> fields,
      ) async =>
          (await executeCommand('assistant $action', {
                'schemaVersion': 1,
                'database': db,
                ...fields,
              }))['data']!
              as Map<String, Object?>;
      Future<void> fails(
        Map<String, Object?> fields,
        String code, [
        String part = '',
      ]) async {
        try {
          await run('ask', fields);
        } on BodyTmiException catch (e) {
          check(e.code == code && e.message.contains(part), '$e');
          return;
        }
        throw StateError('$fields was accepted.');
      }

      Map<String, Object?> ask(
        String id,
        int version,
        String message, [
        Object? context,
      ]) => {
        'conversationId': id,
        'expectedVersion': version,
        'message': message,
        'now': now,
        'confirmSend': true,
        'context': ?context,
      };

      await fails({
        'conversationId': 'x',
        'expectedVersion': 0,
        'message': 'Hi',
        'now': now,
      }, 'conflict');
      // Tool mode takes no context.
      await run('configure', {
        'settings': {'endpoint': service.endpoint, 'model': 'm'},
        'expectedRevision': 0,
      });
      await fails(
        ask('c1', 0, 'Hi', {
          'topics': ['sleep'],
          'from': '2026-12-01',
          'until': '2026-12-10',
        }),
        'validation',
        'mode context',
      );
      await fails(
        {...ask('c1', 0, 'Hi'), 'confirmSend': false},
        'validation',
        'tools read',
      );
      final configured = await run('configure', {
        'settings': {
          'endpoint': service.endpoint,
          'model': 'm',
          'mode': 'context',
        },
        'expectedRevision': 1,
      });
      equal((configured['settings']! as Map)['mode'], 'context');
      check('${configured['notice']}'.contains('summaries'));
      for (final bad in <Object?>[
        {
          'topics': ['nope'],
          'from': '2026-12-01',
          'until': '2026-12-10',
        },
        {
          'topics': ['sleep', 'sleep'],
          'from': '2026-12-01',
          'until': '2026-12-10',
        },
        {
          'topics': ['sleep'],
          'from': '2026-12-10',
          'until': '2026-12-01',
        },
        {
          'topics': ['sleep'],
        },
        'sleep',
      ])
        await fails(ask('c1', 0, 'Hi', bad), 'validation');
      equal(service.requests.length, 0);

      // The first question carries the default summary and no tools.
      service.answer('You weigh less than a month ago.');
      final first = await run('ask', ask('c1', 0, 'How am I doing?'));
      equal(first['status'], 'answered');
      final body = service.requests.single.body;
      check(!body.containsKey('tools'), 'tools sent');
      final sent = [for (final m in body['messages']! as List) m as Map];
      jsonEqual([for (final m in sent) m['role']], ['system', 'user']);
      check('${sent[0]['content']}'.contains('cannot look anything else up'));
      check(!'${sent[0]['content']}'.contains('inventory'));
      final question = '${sent[1]['content']}';
      check(
        question.startsWith(
          '# BodyTMI records: Overview, 2026-11-10 to 2026-12-09',
        ),
        question.substring(0, 80),
      );
      check(question.endsWith('My question: How am I doing?'));
      final log = [
        for (final m in (first['turn']! as Map)['messages']! as List) m as Map,
      ];
      jsonEqual(
        [for (final m in log) m['role']],
        ['user', 'context', 'assistant'],
      );
      equal(log[0]['content'], 'How am I doing?');
      equal(log[1]['topic'], 'overview');
      equal(log[1]['characters'], '${log[1]['content']}'.length);
      check((log[1]['commands']! as List).isNotEmpty);
      for (final c in log[1]['commands']! as List)
        check(assistantReadCommands.contains((c as Map)['command']));
      equal((first['conversation']! as Map)['title'], 'How am I doing?');

      // A follow-up sends nothing new unless asked; chosen topics are added.
      service.answer('Sleep was steady.');
      await run('ask', ask('c1', 1, 'And sleep?'));
      final again = [
        for (final m in service.requests.last.body['messages']! as List)
          m as Map,
      ];
      jsonEqual(
        [for (final m in again) m['role']],
        ['system', 'user', 'assistant', 'user'],
      );
      equal(again[1]['content'], question);
      equal(again[3]['content'], 'And sleep?');
      service.answer('Both look fine.');
      final third = await run(
        'ask',
        ask('c1', 2, 'Food too?', {
          'topics': ['sleep', 'food'],
          'from': '2026-12-01',
          'until': '2026-12-10',
        }),
      );
      jsonEqual(
        [
          for (final m in (third['turn']! as Map)['messages']! as List)
            (m as Map)['topic'] ?? m['role'],
        ],
        ['user', 'sleep', 'food', 'assistant'],
      );
      final last =
          '${(service.requests.last.body['messages']! as List).last['content']}';
      check(last.contains('# BodyTMI records: Sleep, 2026-12-01 to'));
      check(last.contains('# BodyTMI records: Food and drink'));
      check(last.endsWith('My question: Food too?'));
      // An empty topic list sends the question alone.
      service.answer('Yes.');
      final bare = await run(
        'ask',
        ask('c2', 0, 'Just a question', {
          'topics': <String>[],
          'from': '2026-12-01',
          'until': '2026-12-10',
        }),
      );
      equal(((bare['turn']! as Map)['messages']! as List).length, 2);

      // A service that asks for tools anyway is a failed turn.
      service.tools([('inventory', '{}')]);
      final failed = await run('ask', ask('c1', 3, 'More?'));
      equal(failed['status'], 'failed');
      equal((failed['error']! as Map)['code'], 'response');

      // Stored and restorable like any conversation.
      final shown = await run('show', {'conversationId': 'c1'});
      equal((shown['turns']! as List).length, 4);
      final export = '${dir.path}/export.json';
      await executeCommand('archive export', {
        'schemaVersion': 1,
        'database': db,
        'destination': export,
      });
      await executeCommand('archive validate', {
        'schemaVersion': 1,
        'source': export,
      });
    } finally {
      await service.server.close(force: true);
      await dir.delete(recursive: true);
    }
  });
  test('assistant suggestions wait for an answer and change nothing', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-drafts-');
    final service = _Service(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    try {
      final db = '${dir.path}/profile.sqlite';
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      const now = '2026-12-09T12:00:00+01:00';
      Future<Object?> command(String name, Map<String, Object?> fields) async =>
          (await executeCommand(name, {
            'schemaVersion': 1,
            'database': db,
            ...fields,
          }))['data'];
      Future<Map<String, Object?>> run(
        String action, [
        Map<String, Object?> fields = const {},
      ]) async =>
          (await command('assistant $action', fields))! as Map<String, Object?>;
      Future<void> fails(
        String action,
        Map<String, Object?> fields,
        String code, [
        String part = '',
      ]) async {
        try {
          await run(action, fields);
        } on BodyTmiException catch (e) {
          check(e.code == code && e.message.contains(part), '$e');
          return;
        }
        throw StateError('$action $fields was accepted.');
      }

      Future<Map<String, Object?>> tool(
        Map<String, Object?> arguments, {
        bool drafts = true,
      }) => run('call', {
        'tool': 'suggest',
        'arguments': arguments,
        'now': now,
        if (drafts) 'drafts': true,
      });
      Future<int> goals() async =>
          (((await command('goal list', {}))! as Map)['goals']! as List).length;
      final goalsBefore = await goals();

      // Off by default: the tool does not exist and is not offered.
      final off = await tool({'op': 'goal'}, drafts: false);
      equal(((off['result']! as Map)['error']! as Map)['code'], 'unknown-tool');
      final plain =
          (await executeCommand('assistant tools', {
                'schemaVersion': 1,
                'now': now,
              }))['data']!
              as Map;
      check(!jsonEncode(plain['tools']).contains('"suggest"'));
      check(!'${plain['instructions']}'.contains('suggest'));
      final offered =
          (await executeCommand('assistant tools', {
                'schemaVersion': 1,
                'now': now,
                'drafts': true,
              }))['data']!
              as Map;
      check(jsonEncode(offered['tools']).contains('"suggest"'));
      check('${offered['instructions']}'.contains('accept or decline'));
      jsonEqual(offered['draftCommands'], ['assistant draft', 'plan review']);

      // A goal suggestion is stored, and no goal exists.
      final goal = await tool({
        'op': 'goal',
        'name': 'Walk more',
        'series': 'measure:steps',
        'relation': 'atLeast',
        'value': 8000,
        'reason': 'Your mean was 7200 steps.',
      });
      equal(goal['status'], 'ok');
      jsonEqual(
        [for (final c in goal['commands']! as List) (c as Map)['command']],
        ['assistant draft'],
      );
      final suggested = (goal['result']! as Map)['suggested']! as Map;
      equal(suggested['kind'], 'goal');
      equal(suggested['status'], 'pending');
      equal(await goals(), goalsBefore);
      var list = [
        for (final d in (await run('drafts'))['suggestions']! as List) d as Map,
      ];
      equal(list.length, 1);
      final record = list.single['record']! as Map;
      equal(record['id'], 'walk-more');
      equal(record['from'], '2026-12-09');
      jsonEqual(record['target'], {'relation': 'atLeast', 'value': '8000'});
      equal((record['metric']! as Map)['source'], 'observation');
      jsonEqual(list.single['series'], ['measure:steps']);
      equal(list.single['reason'], 'Your mean was 7200 steps.');

      // The model's mistakes come back as results it can correct.
      for (final bad in <Map<String, Object?>>[
        {
          'op': 'goal',
          'name': 'X',
          'series': 'nope:x',
          'relation': 'atLeast',
          'value': 1,
        },
        {
          'op': 'goal',
          'name': 'X',
          'series': 'measure:steps',
          'relation': 'about',
          'value': 1,
        },
        {
          'op': 'goal',
          'name': 'X',
          'series': 'measure:steps',
          'relation': 'within',
          'value': 1,
        },
        {
          'op': 'goal',
          'name': 'X',
          'series': 'ratio(measure:steps,measure:steps)',
          'relation': 'atLeast',
          'value': 1,
        },
        {
          'op': 'goal',
          'name': 'X',
          'series': 'measure:steps',
          'relation': 'atLeast',
          'value': 1,
          'plan_id': 'cut',
        },
        {
          'op': 'trial',
          'question': 'Q?',
          'action': 'A',
          'outcomes': ['measure:steps'],
          'baseline_from': '2026-12-01',
          'baseline_until': '2026-12-08',
          'trial_from': '2026-12-05',
          'trial_until': '2026-12-20',
        },
        {'op': 'plan_review', 'plan_id': 'no-such-plan'},
        {'op': 'delete'},
      ]) {
        final r = await tool(bad);
        check(r['status'] == 'error', '$bad gave ${r['result']}');
      }
      equal(((await run('drafts'))['suggestions']! as List).length, 1);

      // A second goal of the same name gets its own id; a trial too.
      final second = await tool({
        'op': 'goal',
        'name': 'Walk more',
        'series': 'measure:steps',
        'relation': 'within',
        'minimum': 8000,
        'maximum': 12000,
        'aggregate': 'daysMet',
        'from': '2026-12-10',
        'until': '2027-01-10',
      });
      equal(
        (((second['result']! as Map)['suggested']! as Map)['record']!
            as Map)['id'],
        'walk-more-2',
      );
      final trial = await tool({
        'op': 'trial',
        'question': 'Does an earlier bedtime help?',
        'action': 'In bed by 22:30',
        'outcomes': ['sleep:sleepPeriodMinutes', 'measure:steps'],
        'baseline_from': '2026-12-01',
        'baseline_until': '2026-12-10',
        'trial_from': '2026-12-10',
        'trial_until': '2026-12-24',
      });
      equal(trial['status'], 'ok');

      // The app's own diet-plan review may be asked for.
      final review = await tool({'op': 'plan_review', 'plan_id': 'cut'});
      equal(review['status'], 'ok');
      jsonEqual(
        [for (final c in review['commands']! as List) (c as Map)['command']],
        ['plan review'],
      );

      // Answers: accept creates the goal, decline does not, both once.
      list = [
        for (final d
            in (await run('drafts', {'status': 'pending'}))['suggestions']!
                as List)
          d as Map,
      ];
      equal(list.length, 3);
      final first = list.firstWhere(
        (d) => (d['record']! as Map)['id'] == 'walk-more',
      );
      final other = list.firstWhere(
        (d) => (d['record']! as Map)['id'] == 'walk-more-2',
      );
      final trialDraft = list.firstWhere((d) => d['kind'] == 'trial');
      await fails('draft-accept', {
        'draftId': first['id'],
        'expectedVersion': 2,
        'at': now,
      }, 'conflict');
      final accepted = await run('draft-accept', {
        'draftId': first['id'],
        'expectedVersion': 1,
        'at': now,
      });
      equal((accepted['suggestion']! as Map)['status'], 'accepted');
      equal((accepted['record']! as Map)['id'], 'walk-more');
      equal((accepted['record']! as Map)['status'], 'active');
      equal(await goals(), goalsBefore + 1);
      await fails(
        'draft-accept',
        {'draftId': first['id'], 'expectedVersion': 2, 'at': now},
        'conflict',
        'already accepted',
      );
      final declined = await run('draft-decline', {
        'draftId': other['id'],
        'expectedVersion': 1,
        'at': now,
      });
      equal((declined['suggestion']! as Map)['status'], 'declined');
      equal(await goals(), goalsBefore + 1);
      final trials = ((await command('trial list', {}))! as List).length;
      await run('draft-accept', {
        'draftId': trialDraft['id'],
        'expectedVersion': 1,
        'at': now,
      });
      equal(((await command('trial list', {}))! as List).length, trials + 1);
      await fails('draft-delete', {
        'draftId': other['id'],
        'expectedVersion': 2,
      }, 'validation');
      await run('draft-delete', {
        'draftId': other['id'],
        'expectedVersion': 2,
        'confirm': true,
      });
      equal(((await run('drafts'))['suggestions']! as List).length, 2);

      // In a conversation: offered only once the setting is on, with the
      // conversation recorded as the origin.
      await run('configure', {
        'settings': {'endpoint': service.endpoint, 'model': 'm'},
        'expectedRevision': 0,
      });
      Map<String, Object?> ask(String id, int version) => {
        'conversationId': id,
        'expectedVersion': version,
        'message': 'Suggest a step goal',
        'now': now,
        'confirmSend': true,
      };
      const call =
          '{"op":"goal","name":"Steps","series":"measure:steps",'
          '"relation":"atLeast","value":9000}';
      service.tools([('suggest', call)]);
      service.answer('I cannot do that.');
      final refused = await run('ask', ask('c1', 0));
      check(
        !jsonEncode(service.requests.first.body['tools']).contains('"suggest"'),
      );
      check(jsonEncode(refused['turn']).contains('unknown-tool'));
      equal(((await run('drafts'))['suggestions']! as List).length, 2);
      final on = await run('configure', {
        'settings': {
          'endpoint': service.endpoint,
          'model': 'm',
          'drafts': true,
        },
        'expectedRevision': 1,
      });
      equal((on['settings']! as Map)['drafts'], true);
      service.tools([('suggest', call)]);
      service.answer('I suggested a goal of 9000 steps for you to accept.');
      final asked = await run('ask', ask('c2', 0));
      equal(asked['status'], 'answered');
      check(
        jsonEncode(service.requests[2].body['tools']).contains('"suggest"'),
      );
      final pending = [
        for (final d
            in (await run('drafts', {'status': 'pending'}))['suggestions']!
                as List)
          d as Map,
      ];
      jsonEqual(pending.single['origin'], {
        'conversationId': 'c2',
        'endpoint': service.endpoint,
        'model': 'm',
      });
      equal(await goals(), goalsBefore + 1);

      // Suggestions travel with the profile.
      final export = '${dir.path}/export.json';
      await executeCommand('archive export', {
        'schemaVersion': 1,
        'database': db,
        'destination': export,
      });
      await executeCommand('archive validate', {
        'schemaVersion': 1,
        'source': export,
      });
      check((await File(export).readAsString()).contains('assistant-draft'));
    } finally {
      await service.server.close(force: true);
      await dir.delete(recursive: true);
    }
  });
}
