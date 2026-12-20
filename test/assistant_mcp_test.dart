import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'package:test/test.dart' show Timeout;

import 'cli_test.dart' show invoke;
import 'support.dart';

void assistantMcpTests() {
  test('the MCP server offers the read-only tools', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-mcp-');
    try {
      final db = '${dir.path}/p.sqlite';
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      final before = await File(db).readAsBytes();
      final calls = <Map<String, Object?>>[];
      final server = McpServer(
        database: db,
        now: () => '2026-12-09T12:00:00+01:00',
        onCall: calls.add,
      );
      Future<Map<String, Object?>?> send(
        String method, [
        Map<String, Object?>? params,
        Object? id = 1,
      ]) => server.handle({
        'jsonrpc': '2.0',
        'id': ?id,
        'method': method,
        'params': ?params,
      });

      // Version negotiation: a known version is echoed, another gets the
      // latest this server speaks.
      for (final (asked, given) in [
        ('2024-11-05', '2024-11-05'),
        ('2025-06-18', '2025-06-18'),
        ('2099-01-01', mcpProtocolVersions.last),
      ]) {
        final init =
            (await send('initialize', {
                  'protocolVersion': asked,
                  'capabilities': <String, Object?>{},
                  'clientInfo': {'name': 'test', 'version': '1'},
                }))!['result']!
                as Map;
        equal(init['protocolVersion'], given);
        jsonEqual(init['capabilities'], {'tools': <String, Object?>{}});
        equal((init['serverInfo']! as Map)['name'], 'bodytmi');
        equal((init['serverInfo']! as Map)['version'], applicationVersion);
        check('${init['instructions']}'.contains('only read'));
      }
      // Notifications and stray responses get no answer.
      equal(await send('notifications/initialized', null, null), null);
      equal(
        await server.handle({'jsonrpc': '2.0', 'id': 9, 'result': 1}),
        null,
      );
      jsonEqual((await send('ping'))!['result'], <String, Object?>{});

      final tools = [
        for (final t
            in ((await send('tools/list'))!['result']! as Map)['tools']!
                as List)
          t as Map,
      ];
      jsonEqual([for (final t in tools) t['name']], assistantToolNames);
      for (final t in tools) {
        equal((t['inputSchema']! as Map)['type'], 'object');
        equal((t['annotations']! as Map)['readOnlyHint'], true);
        check('${t['description']}'.isNotEmpty);
      }

      final called = (await send('tools/call', {
        'name': 'inventory',
        'arguments': <String, Object?>{},
      }, 'a'))!;
      equal(called['id'], 'a');
      final result = called['result']! as Map;
      equal(result['isError'], false);
      final text =
          ((result['content']! as List).single as Map)['text']! as String;
      equal((jsonDecode(text) as Map)['date'], '2026-12-09');
      equal(calls.single['tool'], 'inventory');
      equal(calls.single['content'], text);
      equal(calls.single['characters'], text.length);
      for (final c in calls.single['commands']! as List)
        check(assistantReadCommands.contains((c as Map)['command']));

      // A mistake by the model is a result it can correct, not a failure.
      final wrong =
          (await send('tools/call', {
                'name': 'sleep',
                'arguments': {'op': 'dreams'},
              }))!['result']!
              as Map;
      equal(wrong['isError'], true);
      check('${wrong['content']}'.contains('op is one of'));
      equal(calls.length, 2);
      equal(calls.last['status'], 'error');

      // Protocol errors.
      for (final (message, code) in <(Object?, int)>[
        ({'jsonrpc': '2.0', 'id': 1, 'method': 'resources/list'}, -32601),
        ({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call'}, -32602),
        (
          {
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'tools/call',
            'params': {'name': 'store finish'},
          },
          -32602,
        ),
        ({'jsonrpc': '2.0', 'id': 1, 'method': 'ping', 'params': 3}, -32602),
        ({'jsonrpc': '1.0', 'id': 1, 'method': 'ping'}, -32600),
        ({'jsonrpc': '2.0', 'id': 1}, -32600),
        ('ping', -32600),
      ])
        equal(((await server.handle(message))!['error']! as Map)['code'], code);
      // A profile that cannot be read is a server error.
      final missing = McpServer(database: '${dir.path}/none.sqlite');
      final failed = await missing.handle({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {'name': 'inventory'},
      });
      equal((failed!['error']! as Map)['code'], -32603);
      try {
        McpServer(database: db, maxCharacters: 10);
        throw StateError('accepted');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
      jsonEqual(await File(db).readAsBytes(), before);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('CLI assistant mcp serves lines and logs what it returned', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-mcp-cli-');
    try {
      final db = '${dir.path}/p.sqlite';
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      final settings = '${dir.path}/mcp.json', log = '${dir.path}/log.ndjson';
      await File(settings).writeAsString(
        jsonEncode({'schemaVersion': 1, 'database': db, 'log': log}),
      );
      final lines = [
        {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': '2025-06-18',
            'capabilities': <String, Object?>{},
            'clientInfo': {'name': 't', 'version': '1'},
          },
        },
        {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
        {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
        'not json',
        [
          {'jsonrpc': '2.0', 'id': 3, 'method': 'ping'},
        ],
        {
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'body',
            'arguments': {'op': 'report'},
          },
        },
      ];
      final r = await invoke([
        'assistant',
        'mcp',
        '--input',
        settings,
      ], lines.map((l) => l is String ? '$l\n' : '${jsonEncode(l)}\n').join());
      equal(r.code, 0);
      check(r.error.contains('read-only'), r.error);
      final answers = [
        for (final l in const LineSplitter().convert(r.output))
          jsonDecode(l) as Map,
      ];
      jsonEqual([for (final a in answers) a['id']], [1, 2, null, null, 4]);
      equal(((answers[0]['result']! as Map)['protocolVersion']), '2025-06-18');
      equal(
        ((answers[1]['result']! as Map)['tools']! as List).length,
        assistantToolNames.length,
      );
      equal((answers[2]['error']! as Map)['code'], -32700);
      equal((answers[3]['error']! as Map)['code'], -32600);
      final body = answers[4]['result']! as Map;
      equal(body['isError'], false);
      final text = ((body['content']! as List).single as Map)['text'];
      final logged = [
        for (final l in await File(log).readAsLines()) jsonDecode(l) as Map,
      ];
      equal(logged.single['tool'], 'body');
      equal(logged.single['content'], text);

      // Settings must come from a file; a missing profile is refused.
      equal((await invoke(['assistant', 'mcp'], '')).code, 2);
      await File(settings).writeAsString(
        jsonEncode({'schemaVersion': 1, 'database': '${dir.path}/no.sqlite'}),
      );
      equal(
        (await invoke(['assistant', 'mcp', '--input', settings], '')).code,
        3,
      );
      await File(settings).writeAsString(
        jsonEncode({'schemaVersion': 1, 'database': db, 'write': true}),
      );
      equal(
        (await invoke(['assistant', 'mcp', '--input', settings], '')).code,
        2,
      );
    } finally {
      await dir.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
