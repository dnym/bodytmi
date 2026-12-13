import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

void clearTests() {
  test('clear deletes whole areas and reports what is blocked', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-clear-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<Map<String, Object?>> run(
        String command,
        Map<String, Object?> f,
      ) async =>
          (await executeCommand(command, {
                'schemaVersion': 1,
                'database': db,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      Future<List<Object?>> list(String command) async =>
          (await executeCommand(command, {
                'schemaVersion': 1,
                'database': db,
                if (command == 'mass list') 'context': 'health',
              }))['data']!
              as List<Object?>;
      Future<String> fails(String command, Map<String, Object?> f) async {
        try {
          await run(command, f);
        } on BodyTmiException catch (e) {
          return '${e.code}: ${e.message}';
        }
        return 'no error';
      }

      Map<String, Map<Object?, Object?>> byArea(Map<String, Object?> data) => {
        for (final a in data['areas']! as List)
          (a as Map)['area']! as String: a,
      };
      Future<String> bytes() async =>
          base64Encode(await File(db).readAsBytes());

      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      final start = await bytes();

      // Counting lists every area and writes nothing.
      final counted = await run('clear areas', {});
      equal(counted['policy'], 'bodytmi-clear/1');
      final counts = byArea(counted);
      jsonEqual(counts.keys.toList(), [
        ...clearRecordAreas,
        ...clearSetupAreas,
      ]);
      jsonEqual(counts['workouts']!['deleted'], {'sessions': 6, 'runs': 1});
      equal(counts['body']!['kind'], 'records');
      equal(counts['foods']!['kind'], 'setup');
      check((counts['body']!['total']! as int) > 20, '$counts');
      final dated = byArea(await run('clear areas', {'before': '2026-12-01'}));
      check(
        (dated['body']!['total']! as int) < (counts['body']!['total']! as int),
        '$dated',
      );
      equal(await bytes(), start);

      // Setup whose records remain is blocked; the rest could go. A run
      // that spans the date is kept whole.
      final preview = byArea(
        await run('clear preview', {
          'areas': ['foods', 'training-setup', 'practices', 'workouts', 'body'],
          'before': '2026-12-01',
        }),
      );
      jsonEqual(preview.keys.toList(), [
        'body',
        'workouts',
        'foods',
        'training-setup',
        'practices',
      ]);
      check('${preview['foods']!['blocked']}'.contains('keepEaten'), '');
      check(
        '${preview['training-setup']!['blocked']}'.contains('Logged workouts'),
        '$preview',
      );
      check('${preview['practices']!['blocked']}'.contains('routine'), '');
      equal(preview['workouts']!['total'], 0);
      equal(
        ((preview['workouts']!['kept']! as List).single as Map)['runId'],
        'strength',
      );
      equal(preview['body']!['total'], dated['body']!['total']);
      equal(await bytes(), start);

      // Applying with a blocked area deletes nothing.
      check(
        (await fails('clear apply', {
          'areas': ['body', 'foods'],
          'confirm': true,
        })).startsWith('conflict: Nothing was deleted. foods:'),
        'blocked apply',
      );
      equal(await bytes(), start);
      check(
        (await fails('clear apply', {
          'areas': ['body'],
        })).startsWith('validation'),
        'confirm',
      );
      check(
        (await fails('clear preview', {
          'areas': ['everything'],
        })).contains('Unknown area'),
        'unknown',
      );
      check(
        (await fails('clear preview', {
          'areas': <String>[],
        })).startsWith('validation'),
        'empty',
      );
      check(
        (await fails('clear preview', {
          'areas': ['body'],
          'before': 'today',
        })).startsWith('validation'),
        'date',
      );
      equal(await bytes(), start);

      // Before a date: later records stay.
      final massBefore = (await list('mass list')).length;
      final applied = await run('clear apply', {
        'areas': ['body'],
        'before': '2026-12-01',
        'confirm': true,
      });
      equal(applied['applied'], true);
      equal(applied['total'], dated['body']!['total']);
      final left = await list('mass list');
      check(left.isNotEmpty && left.length < massBefore, '$left');
      for (final r in left) {
        check(
          '${(((r as Map)['measurement'] ?? r) as Map)['observedAt']}'
                  .compareTo('2026-12-01') >=
              0,
          '$r',
        );
      }

      // Foods go while the diary stays when what was eaten is kept.
      final kept = byArea(
        await run('clear apply', {
          'areas': ['foods'],
          'keepEaten': true,
          'confirm': true,
        }),
      );
      jsonEqual(kept['foods']!['deleted'], {'foods': 3});
      jsonEqual(kept['foods']!['kept'], [
        {'keptAsQuickEntries': 2},
      ]);
      final inventory = await run('inventory show', {});
      final domains = inventory['domains']! as Map;
      equal((domains['foods']! as Map)['own'], 0);
      equal((domains['diary']! as Map)['records'], 2);

      // Logged workouts, then everything: the profile stays valid and the
      // profile facts and height remain.
      final workouts = await run('clear apply', {
        'areas': ['workouts'],
        'confirm': true,
      });
      equal(workouts['total'], 7);
      equal((await list('run list')).length, 0);
      check((await list('store list')).isNotEmpty, 'workouts stay');
      final all = await run('clear apply', {
        'areas': [...clearSetupAreas.reversed, ...clearRecordAreas],
        'confirm': true,
      });
      check(
        (all['areas']! as List).every(
          (a) => !(a as Map).containsKey('blocked'),
        ),
        '$all',
      );
      final export = await run('archive export', {
        'destination': '${dir.path}/export.json',
      });
      final records = export['records']! as Map;
      for (final section in const [
        'sessions',
        'revisions',
        'programRevisions',
        'programRuns',
        'progressions',
        'foods',
        'diaryEntries',
        'sleep',
        'activities',
        'gyms',
        'instances',
        'equipment',
        'exercises',
        'presets',
      ]) {
        equal(records[section], 0);
      }
      equal(records['observations'], 1);
      equal(records['profile'], 1);
      final again = await run('clear preview', {
        'areas': [...clearRecordAreas, ...clearSetupAreas],
      });
      equal(again['total'], 0);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
