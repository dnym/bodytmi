import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'fixtures.dart';
import 'support.dart';

void seriesRegistryTests() {
  test(
    'series list names every daily series and series get reads it',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-series-');
      final db = '${dir.path}/db.sqlite';
      try {
        final now = DateTime(2026, 12, 9, 12);
        await buildDemoProfile(db, now: now);
        Future<Object?> run(String command, Map<String, Object?> f) async =>
            (await executeCommand(command, {
              'schemaVersion': 1,
              'database': db,
              ...f,
            }))['data'];

        final catalog = await run('series list', {}) as Map<String, Object?>;
        equal(catalog['policy'], 'bodytmi-series-catalog/1');
        final series = [
          for (final s in catalog['series']! as List) s as Map<String, Object?>,
        ];
        equal(catalog['count'], series.length);
        final names = [for (final s in series) s['name'] as String];
        equal(names.toSet().length, names.length);
        for (final expected in [
          'measure:body-mass;context=health',
          'food:energy',
          'food:protein',
          'plan:energy',
          'sleep:asleepMinutes',
          'practice:minutes',
          'practice:box-breathing',
          'training:sessions',
        ]) {
          check(names.contains(expected), 'missing $expected in $names');
        }
        check(names.any((n) => n.startsWith('activity:kind:')), '$names');
        final mass = series.firstWhere(
          (s) => s['name'] == 'measure:body-mass;context=health',
        );
        equal(mass['unit'], 'kg');
        equal(mass['aggregation'], 'mean');
        final coverage = mass['coverage']! as Map;
        equal(coverage['basis'], 'records');
        check((coverage['days']! as int) > 7, '$coverage');
        equal(
          (series.firstWhere((s) => s['name'] == 'food:energy')['coverage']!
              as Map)['basis'],
          'completeDiaryDays',
        );

        // Filtering by source.
        final sleep = await run('series list', {'source': 'sleep'}) as Map;
        check(
          (sleep['series']! as List).every(
            (s) => (s as Map)['source'] == 'sleep',
          ),
          'sleep filter',
        );

        // Every listed name reads back, over the last four weeks.
        const from = '2026-11-11', until = '2026-12-10';
        for (final name in names) {
          final got =
              await run('series get', {
                    'name': name,
                    'from': from,
                    'until': until,
                  })
                  as Map<String, Object?>;
          equal(got['policy'], 'bodytmi-series-data/1');
          equal(got['days'], 29);
          equal((got['values']! as List).length, 29);
        }
        final weight =
            await run('series get', {
                  'name': 'measure:body-mass;context=health',
                  'from': from,
                  'until': until,
                })
                as Map<String, Object?>;
        check((weight['daysWithValue']! as int) > 7, '$weight');
        final summary = weight['summary']! as Map;
        check(summary['mean'] is num, '$summary');
        final days = [for (final v in weight['values']! as List) v as Map];
        // Days without data have no value and are never zero.
        for (final d in days) {
          if (d['status'] == 'unknown') check(!d.containsKey('value'), '$d');
        }
        final sessions =
            await run('series get', {
                  'name': 'training:sessions',
                  'from': from,
                  'until': until,
                })
                as Map<String, Object?>;
        check((sessions['daysWithValue']! as int) >= 1, '$sessions');

        // Malformed or unknown names.
        for (final bad in [
          'energy',
          'food:no-such-nutrient',
          'sleep:dreams',
          'nonsense:x',
          'activity:walk',
          'training:volume',
        ]) {
          try {
            await run('series get', {
              'name': bad,
              'from': from,
              'until': until,
            });
            throw StateError('Expected $bad to be refused.');
          } on BodyTmiException catch (e) {
            check(e.code == 'validation', '$bad: ${e.code}');
          }
        }
        try {
          await run('series get', {
            'name': 'measure:no-such',
            'from': from,
            'until': until,
          });
          throw StateError('Expected an unknown measure.');
        } on BodyTmiException catch (e) {
          equal(e.code, 'not_found');
        }
        try {
          await run('series list', {'source': 'weather'});
          throw StateError('Expected an unknown source.');
        } on BodyTmiException catch (e) {
          equal(e.code, 'validation');
        }
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('training volume series', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-volume-');
    final path = '${dir.path}/db.sqlite';
    final store = await TrainingStore.open(path);
    try {
      final training = StoredTrainingService(store);
      await training.publish(definition(), 0);
      final other = definition().toJson();
      other['id'] = 'mystery-day';
      for (final slot in other['slots']! as List) {
        (slot as Map)['exercise'] = 'mystery';
      }
      await training.publish(WorkoutDefinition.fromJson(other), 0);
      // Three heavy sets of 60 kg × 8, the rest skipped, one hour long.
      Future<void> done(String id, String template, int day) async {
        final s = await training.start(id, template, 1, instant(day));
        await training.edit(id, s.contentVersion, (x) {
          for (final set in x.sets.take(3))
            x = const TrainingService().complete(
              x,
              set.id,
              const {},
              acceptSuggested: true,
            );
          for (final set in x.sets.skip(3))
            x = const TrainingService().skip(x, set.id, confirm: true);
          return x.finish(instant(day).add(const Duration(hours: 1)));
        });
      }

      await done('a', 'upper-a', 5);
      await done('b', 'mystery-day', 5);
      await done('c', 'upper-a', 7);
      await training.start('active', 'upper-a', 1, instant(8));
      await store.close();
      Future<Map<String, Object?>> run(
        String command,
        Map<String, Object?> f,
      ) async =>
          (await executeCommand(command, {
                'schemaVersion': 1,
                'database': path,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      Future<String> values(String name) async {
        final got = await run('series get', {
          'name': name,
          'from': '2026-10-04',
          'until': '2026-10-09',
        });
        return [
          for (final v in got['values']! as List) (v as Map)['value'] ?? '-',
        ].join(',');
      }

      equal(await values('training:sessions'), '-,2.0,-,1.0,-');
      equal(await values('training:minutes'), '-,120.0,-,60.0,-');
      equal(await values('training:sets'), '-,6.0,-,3.0,-');
      equal(await values('training:reps'), '-,48.0,-,24.0,-');
      equal(await values('training:load'), '-,2880.0,-,1440.0,-');
      equal(
        await values('training:load;exercise=bench-press'),
        '-,1440.0,-,1440.0,-',
      );
      equal(await values('training:sets;exercise=mystery'), '-,3.0,-,-,-');

      final catalog = await run('series list', {'source': 'training'});
      final names = [
        for (final s in catalog['series']! as List) (s as Map)['name'],
      ];
      for (final n in [
        'training:minutes',
        'training:load',
        'training:reps;exercise=bench-press',
        'training:load;exercise=mystery',
      ]) {
        check(names.contains(n), '$n in $names');
      }
      final load =
          (catalog['series']! as List).firstWhere(
                (s) => (s as Map)['name'] == 'training:load',
              )
              as Map;
      equal(load['unit'], 'kg·rep');
      equal((load['coverage']! as Map)['days'], 2);

      final ratio = await run('series stats', {
        'name': 'training:sets',
        'from': '2026-10-05',
        'until': '2026-10-12',
        'op': 'loadRatio',
        'acuteDays': 3,
        'chronicDays': 14,
      });
      final ratioResult = ratio['result']! as Map;
      equal(ratioResult['acuteDays'], 3);
      equal((ratioResult['values']! as List).length, 7);
      check(((ratioResult['latest']! as Map)['chronic']! as double) > 0);
      try {
        await run('series stats', {
          'name': 'measure:steps',
          'from': '2026-10-05',
          'until': '2026-10-12',
          'op': 'loadRatio',
        });
        check(false, 'loadRatio accepted a measure series');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }

      final weekly = await run('series stats', {
        'name': 'training:sets',
        'from': '2026-10-05',
        'until': '2026-10-12',
        'op': 'resample',
        'period': 'week',
        'how': 'sum',
      });
      equal(
        (((weekly['result']! as Map)['buckets']! as List).first
            as Map)['value'],
        9.0,
      );
      for (final bad in [
        'training:sessions;exercise=bench-press',
        'training:volume',
        'training:sets;implementation=barbell',
      ]) {
        try {
          await run('series get', {
            'name': bad,
            'from': '2026-10-04',
            'until': '2026-10-09',
          });
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code}');
        }
      }
      try {
        await run('metric evaluate', {
          'metric': {
            'source': 'training',
            'field': 'minutes',
            'exerciseId': 'bench-press',
          },
          'from': '2026-10-04',
          'until': '2026-10-09',
        });
        throw StateError('Expected an exerciseId refusal.');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
