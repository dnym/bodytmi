import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'package:test/test.dart' show Timeout;

import 'support.dart';

void assistantToolsTests() {
  test('assistant tool definitions are consistent and bounded', () async {
    final data =
        (await executeCommand('assistant tools', {
              'schemaVersion': 1,
              'now': '2026-12-09T12:00:00+01:00',
            }))['data']!
            as Map;
    equal(data['policy'], 'bodytmi-assistant-tools/1');
    final instructions = data['instructions']! as String;
    check(instructions.contains('Today is 2026-12-09'), instructions);
    check(instructions.contains('from 2026-12-03 until 2026-12-10'));
    final tools = [for (final t in data['tools']! as List) t as Map];
    // Few tools, small definitions: every one is sent with every request.
    check(tools.length <= 12, '${tools.length} tools');
    check(jsonEncode(tools).length < 14000, '${jsonEncode(tools).length}');
    final names = <String>{};
    for (final tool in tools) {
      equal(tool['type'], 'function');
      final f = tool['function']! as Map;
      final name = f['name']! as String;
      check(RegExp(r'^[a-z_]{1,40}$').hasMatch(name), name);
      check(names.add(name), 'duplicate $name');
      check((f['description']! as String).length <= 1200, name);
      final parameters = f['parameters']! as Map;
      final properties = parameters['properties']! as Map;
      for (final required in parameters['required']! as List)
        check(properties.containsKey(required), '$name requires $required');
      for (final p in properties.values)
        check((p as Map)['type'] is String, '$name: $p');
    }
    equal(names.length, assistantToolNames.length);
    // Every command a tool may run exists.
    for (final command in data['readCommands']! as List)
      check(isCommand(command as String), command);
    // `now` is required and is an instant with an offset.
    for (final bad in [null, '2026-12-09', '2026-12-09T12:00:00'])
      try {
        await executeCommand('assistant tools', {
          'schemaVersion': 1,
          'now': ?bad,
        });
        throw StateError('accepted now $bad');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
  });

  test('compact rendering for a model', () {
    jsonEqual(
      compactForModel({
        'schemaVersion': 1,
        'contentVersion': 4,
        'mass': {
          'value': '84.080796545',
          'unit': 'kg',
          'entered': {'value': '84.080796545', 'unit': 'kg'},
        },
        'reps': {'value': 5, 'unit': 'rep'},
        'missing': {'value': null, 'unit': 'g'},
        'other': {'value': '1.5', 'unit': 'kg', 'status': 'known'},
        'trendTo': '-0.49996',
        'short': '2.5',
        'id': 'session-1.23456',
        'list': [
          {'fingerprint': 'x', 'keep': true},
        ],
      }),
      {
        'mass': '84.081 kg',
        'reps': '5 rep',
        'missing': null,
        'other': {'value': '1.5', 'unit': 'kg', 'status': 'known'},
        'trendTo': '-0.5',
        'short': '2.5',
        'id': 'session-1.23456',
        'list': [
          {'keep': true},
        ],
      },
    );
  });

  test('assistant tools read a profile without changing it', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-assistant-');
    try {
      final db = '${dir.path}/profile.sqlite';
      final clock = DateTime(2026, 12, 9, 12);
      await buildDemoProfile(db, now: clock);
      final minutes = clock.timeZoneOffset.inMinutes;
      String two(int v) => v.abs().toString().padLeft(2, '0');
      final now =
          '2026-12-09T12:00:00${minutes < 0 ? '-' : '+'}'
          '${two(minutes ~/ 60)}:${two(minutes % 60)}';
      Future<Map<String, Object?>> call(
        String tool,
        Object? arguments, {
        int? max,
        bool dataset = true,
      }) async =>
          (await executeCommand('assistant call', {
                'schemaVersion': 1,
                'database': db,
                'tool': tool,
                'arguments': ?arguments,
                'now': now,
                'maxCharacters': ?max,
                if (dataset)
                  'exerciseDataset': 'data/exercises/openexercisedb.json.gz',
              }))['data']!
              as Map<String, Object?>;
      final before = await File(db).readAsBytes();

      const week = {'from': '2026-12-03', 'until': '2026-12-10'};
      const month = {'from': '2026-11-09', 'until': '2026-12-10'};
      const mass = 'measure:body-mass;context=health';
      final calls = <(String, Map<String, Object?>)>[
        ('inventory', {}),
        ('series_list', {}),
        ('series_list', {'source': 'training', 'contains': 'load'}),
        ('series_get', {'name': mass, ...month}),
        ('series_get', {'name': mass, 'by': 'week', ...month}),
        ('series_get', {'name': mass, 'by': 'month', 'how': 'min', ...month}),
        ('series_stats', {'op': 'summary', 'name': mass, ...month}),
        ('series_stats', {'op': 'trend', 'name': mass, 'per': 'day', ...month}),
        ('series_stats', {'op': 'compare', 'name': mass, ...week}),
        (
          'series_stats',
          {
            'op': 'compare',
            'name': mass,
            ...week,
            'baseline_from': '2026-11-12',
            'baseline_until': '2026-11-19',
          },
        ),
        ('series_stats', {'op': 'weekday', 'name': mass, ...month}),
        (
          'series_stats',
          {
            'op': 'threshold',
            'name': mass,
            'relation': 'within',
            'minimum': 80,
            'maximum': 85,
            ...month,
          },
        ),
        (
          'series_stats',
          {
            'op': 'correlate',
            'name': 'measure:steps',
            'other': 'sleep:sleepPeriodMinutes',
            'lag': -1,
            ...week,
          },
        ),
        (
          'series_stats',
          {
            'op': 'split',
            'name': 'measure:steps',
            'other': 'sleep:sleepPeriodMinutes',
            'relation': 'atLeast',
            'value': 425,
            ...week,
          },
        ),
        ('series_stats', {'op': 'rolling', 'name': mass, 'window': 7, ...week}),
        (
          'series_stats',
          {'op': 'distribution', 'name': mass, 'buckets': 5, ...month},
        ),
        ('series_stats', {'op': 'outliers', 'name': mass, ...month}),
        ('series_stats', {'op': 'changepoints', 'name': mass, ...month}),
        ('series_stats', {'op': 'loadRatio', 'name': 'training:sets', ...week}),
        ('digest', {'op': 'period', ...week}),
        ('digest', {'op': 'day'}),
        ('digest', {'op': 'changes', 'limit': 5, ...week}),
        ('food', {'op': 'day'}),
        ('food', {'op': 'reference', ...week}),
        (
          'food',
          {
            'op': 'contributors',
            'nutrient': 'protein',
            'only_complete_days': false,
            ...week,
          },
        ),
        ('food', {'op': 'timing', 'only_complete_days': false, ...week}),
        ('food', {'op': 'water'}),
        ('sleep', {'op': 'stats', ...week}),
        ('sleep', {'op': 'regularity', ...week}),
        ('sleep', {'op': 'nights', ...week}),
        ('training', {'op': 'programs'}),
        ('training', {'op': 'sessions', ...month}),
        ('training', {'op': 'progression', 'run_id': 'strength'}),
        ('training', {'op': 'records'}),
        ('training', {'op': 'muscle_sets', ...month}),
        ('body', {'op': 'report'}),
        ('body', {'op': 'composition', ...month}),
        ('body', {'op': 'energy'}),
        ('plans', {'op': 'today'}),
        ('plans', {'op': 'goals'}),
        ('plans', {'op': 'diet', 'days': 3}),
        ('plans', {'op': 'routines'}),
        ('plans', {'op': 'trials'}),
        ('observations', {'measure': 'body-mass', 'limit': 3}),
      ];
      final results = <String, Map<String, Object?>>{};
      final opsSeen = <String, Set<Object?>>{};
      for (final (tool, arguments) in calls) {
        final data = await call(tool, arguments);
        equal(data['policy'], 'bodytmi-assistant-tool/1');
        check(data['status'] == 'ok', '$tool $arguments: ${data['result']}');
        final size = data['characters']! as int;
        equal(size, jsonEncode(data['result']).length);
        check(size <= assistantDefaultCharacters, '$tool $arguments: $size');
        final commands = data['commands']! as List;
        check(commands.isNotEmpty, tool);
        for (final c in commands) {
          check(
            assistantReadCommands.contains((c as Map)['command']),
            '$tool ran ${c['command']}',
          );
          check(!(c['request']! as Map).containsKey('database'));
        }
        results.putIfAbsent(
          '$tool ${arguments['op'] ?? arguments['by'] ?? ''}'.trim(),
          () => data['result']! as Map<String, Object?>,
        );
        (opsSeen[tool] ??= {}).add(arguments['op']);
      }
      // Every tool and every op is exercised (session just below).
      opsSeen['training']!.add('session');
      final definitions = assistantToolDefinitions();
      for (final d in definitions) {
        final f = d['function']! as Map;
        final seen = opsSeen[f['name']];
        check(seen != null, 'untested tool ${f['name']}');
        final op = ((f['parameters']! as Map)['properties']! as Map)['op'];
        if (op != null)
          for (final o in (op as Map)['enum']! as List)
            check(seen!.contains(o), 'untested ${f['name']} op $o');
      }

      // Shapes a model depends on.
      final list = results['series_list']!;
      final rows = [for (final r in list['rows']! as List) r as List];
      check(rows.any((r) => r.first == mass), '$rows');
      check(rows.every((r) => (r.last as int) > 0), '$rows');
      final daily = results['series_get']!;
      final values = daily['values']! as Map;
      equal(values.length, daily['daysWithValue']);
      check(values.containsKey('2026-12-09'), '$values');
      final weekly = results['series_get week']!;
      equal((weekly['columns']! as List).length, 4);
      final session =
          ((results['training sessions']!['sessions']! as List).first
                  as Map)['sessionId']!
              as String;
      final detail = await call('training', {
        'op': 'session',
        'session_id': session,
      });
      equal(detail['status'], 'ok');
      final sets = (detail['result']! as Map)['sets']! as List;
      check(sets.isNotEmpty);
      final metrics = ((sets.first as Map)['metrics']! as Map).values.first;
      check(
        RegExp(r'^[\d.]+ \w+$').hasMatch('${(metrics as Map)['actual']}'),
        '$metrics',
      );
      final report = results['body report']!;
      equal(
        ((report['calculations']! as Map)['bmi']! as Map)['status'],
        'resolved',
      );
      check(!jsonEncode(report).contains('sha256'));
      final records = results['training records']!['records']! as List;
      check(records.isNotEmpty);
      final exercise = (records.first as Map)['exercise'];
      final one = await call('training', {
        'op': 'records',
        'exercise': exercise,
      });
      check(
        ((one['result']! as Map)['records']! as List).every(
          (r) => (r as Map)['exercise'] == exercise,
        ),
      );

      // Arguments as a JSON string, with unused ones sent empty.
      final text = await call(
        'sleep',
        '{"op":"stats","from":"2026-12-03","until":"2026-12-10"}',
      );
      equal(text['status'], 'ok');
      final padded = await call('digest', {
        'op': 'day',
        'date': '',
        'from': null,
        'limit': null,
      });
      equal(padded['status'], 'ok');
      equal((padded['result']! as Map)['date'], '2026-12-09');
      equal((await call('inventory', null))['status'], 'ok');

      // Mistakes a model can correct come back as error results.
      Future<void> fails(
        String tool,
        Object? arguments,
        String code,
        String part, {
        int? max,
        bool dataset = true,
      }) async {
        final data = await call(tool, arguments, max: max, dataset: dataset);
        equal(data['status'], 'error');
        final error = (data['result']! as Map)['error']! as Map;
        check(
          error['code'] == code && '${error['message']}'.contains(part),
          '$tool $arguments: $error',
        );
      }

      await fails('weather', {}, 'unknown-tool', 'series_list');
      await fails('sleep', '{"op":', 'arguments', 'valid JSON');
      await fails('sleep', [1], 'arguments', 'one JSON object');
      await fails('inventory', {'verbose': true}, 'arguments', 'verbose');
      await fails('sleep', {'op': 'dreams', ...week}, 'arguments', 'stats');
      await fails('digest', {'op': 'weekly'}, 'arguments', 'period, day');
      await fails(
        'body',
        {'op': 'report', 'from': '2026-01-01'},
        'arguments',
        'no other arguments',
      );
      await fails('sleep', {'op': 'stats'}, 'validation', 'from is required');
      await fails(
        'sleep',
        {'op': 'stats', 'from': '2026-12-10', 'until': '2026-12-10'},
        'validation',
        'exclusive',
      );
      await fails(
        'series_get',
        {'name': mass, 'from': '2026-01-01', 'until': '2026-12-10'},
        'validation',
        'at most 124',
      );
      await fails(
        'series_get',
        {'name': 'measure:nothing', ...week},
        'not_found',
        'series_list',
      );
      await fails(
        'series_stats',
        {'op': 'threshold', 'name': mass, ...week},
        'validation',
        'relation',
      );
      await fails(
        'series_stats',
        {'op': 'trend', 'name': mass, 'window': 7, ...week},
        'arguments',
        'window',
      );
      await fails(
        'training',
        {'op': 'session', 'session_id': 'none'},
        'not_found',
        '',
      );
      await fails(
        'training',
        {'op': 'muscle_sets', ...week},
        'unavailable',
        'exercise library',
        dataset: false,
      );
      await fails(
        'series_list',
        {},
        'too-large',
        'Nothing was returned',
        max: 2000,
      );

      // Problems of the caller, not the model, are command errors.
      for (final request in <Map<String, Object?>>[
        {'tool': 'inventory'},
        {'tool': 'inventory', 'now': now, 'maxCharacters': 10},
        {'now': now},
        {'tool': 'inventory', 'now': now, 'write': true},
      ])
        try {
          await executeCommand('assistant call', {
            'schemaVersion': 1,
            'database': db,
            ...request,
          });
          throw StateError('accepted $request');
        } on BodyTmiException catch (e) {
          equal(e.code, 'validation');
        }

      // Nothing was written.
      final after = await File(db).readAsBytes();
      check(
        before.length == after.length &&
            Iterable<int>.generate(
              before.length,
            ).every((i) => before[i] == after[i]),
        'The profile changed.',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
