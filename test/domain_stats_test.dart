import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

Map<String, Object?> _q(String value, String unit) => {
  'value': value,
  'unit': unit,
};

void domainStatsTests() {
  test('food contributors, meal timing and sleep regularity', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-domain-');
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
      var n = 0;
      Future<void> eat(
        String at,
        String meal,
        String name,
        String kcal, [
        String? protein,
      ]) => run('diary add', {
        'entry': {
          'id': 'e${n++}',
          'at': at,
          'meal': meal,
          'name': name,
          'quick': {
            'energy': _q(kcal, 'kcal'),
            if (protein != null) 'protein': _q(protein, 'g'),
          },
        },
      });
      await eat('2026-12-07T07:00:00+01:00', 'breakfast', 'Oats', '400', '15');
      await eat('2026-12-07T12:30:00+01:00', 'lunch', 'Chicken', '600', '50');
      await eat('2026-12-07T19:00:00+01:00', 'dinner', 'Chicken', '700', '50');
      await eat('2026-12-08T08:00:00+01:00', 'breakfast', 'Oats', '400', '15');
      await eat('2026-12-08T15:00:00+01:00', 'snack', 'Apple', '80');
      await eat('2026-12-09T09:00:00+01:00', 'snack', 'Cake', '500', '5');
      for (final d in ['2026-12-07', '2026-12-08']) {
        await run('diary mark', {'date': d, 'status': 'complete'});
      }

      const range = {'from': '2026-12-01', 'until': '2026-12-15'};
      final protein = await run('food contributors', {
        ...range,
        'nutrient': 'protein',
      });
      equal(protein['policy'], 'bodytmi-food-contributors/1');
      equal(protein['unit'], 'g');
      equal(protein['days'], 2);
      equal(protein['entriesWithoutValue'], 1);
      equal(protein['total'], '130');
      final top = [for (final c in protein['contributors']! as List) c as Map];
      equal(top.first['name'], 'Chicken');
      equal(top.first['entries'], 2);
      equal(top.first['amount'], '100');
      equal(top.first['share'], 0.769);
      equal(top[1]['name'], 'Oats');
      final all = await run('food contributors', {
        ...range,
        'nutrient': 'protein',
        'onlyComplete': false,
        'limit': 1,
      });
      equal(all['total'], '135');
      equal(all['foods'], 3);
      equal((all['contributors']! as List).length, 1);

      final timing = await run('food timing', range);
      equal(timing['days'], 2);
      equal((timing['first']! as Map)['mean'], 450.0);
      equal((timing['last']! as Map)['mean'], 1020.0);
      equal((timing['windowMinutes']! as Map)['mean'], 570.0);
      final meals = [for (final m in timing['meals']! as List) m as Map];
      equal(meals.first['meal'], 'breakfast');
      equal(meals.first['energy'], 800.0);
      equal(meals.first['days'], 2);
      final day = (timing['byDay']! as List).first as Map;
      equal(day['date'], '2026-12-07');
      equal(day['windowMinutes'], 720);

      Future<void> sleep(String id, String bed, String wake) =>
          run('sleep record', {
            'sleep': {
              'id': id,
              'kind': 'main',
              'bedAt': bed,
              'latencyMinutes': 0,
              'wakeAt': wake,
              'outOfBedAt': wake,
            },
          });
      await sleep(
        'a',
        '2026-12-06T23:00:00+01:00',
        '2026-12-07T07:00:00+01:00',
      );
      await sleep(
        'b',
        '2026-12-07T23:30:00+01:00',
        '2026-12-08T07:30:00+01:00',
      );
      await sleep(
        'c',
        '2026-12-13T01:00:00+01:00',
        '2026-12-13T09:00:00+01:00',
      );
      final regularity = await run('sleep regularity', range);
      equal(regularity['nights'], 3);
      equal((regularity['durationMinutes']! as Map)['mean'], 480.0);
      equal((regularity['onset']! as Map)['mean'], -10.0);
      equal((regularity['midpoint']! as Map)['mean'], 230.0);
      final pairs = regularity['midpointNightToNight']! as Map;
      equal(pairs['pairs'], 1);
      equal(pairs['meanAbsoluteChange'], 30.0);
      equal((regularity['midpointMondayToFriday']! as Map)['mean'], 195.0);
      equal(regularity['weekendMidpointLater'], 105.0);

      for (final (command, bad) in [
        ('food contributors', {...range, 'nutrient': 'unobtainium'}),
        ('food contributors', {...range, 'nutrient': 'protein', 'limit': 0}),
        ('food timing', {...range, 'onlyComplete': 'yes'}),
        ('sleep regularity', {'from': '2026-12-15', 'until': '2026-12-01'}),
      ]) {
        try {
          await run(command, bad);
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('progression states per track', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-states-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> states(Map<String, Object?> f) async =>
          (await executeCommand('progression states', {
                'schemaVersion': 1,
                'database': db,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      final s = await states({});
      equal(s['policy'], 'bodytmi-progression-states/1');
      final tracks = [for (final t in s['tracks']! as List) t as Map];
      check(tracks.isNotEmpty, '$s');
      final keys = {
        for (final t in tracks)
          '${t['runId']}|${t['templateId']}|${t['slotId']}|${t['role']}',
      };
      equal(keys.length, tracks.length);
      for (final t in tracks) {
        equal(t['runId'], 'strength');
        final latest = t['latest']! as Map;
        check(
          const {'accepted', 'declined', 'pending'}.contains(latest['status']),
          '$latest',
        );
        check((latest['nextTargets']! as List).isNotEmpty, '$latest');
        check(latest['failedSessions'] is int, '$latest');
        check((t['decisions']! as int) >= 1, '$t');
      }
      equal(
        (await states({'runId': 'strength'}))['tracks'].toString(),
        s['tracks'].toString(),
      );
      equal(((await states({'runId': 'other'}))['tracks']! as List).length, 0);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
