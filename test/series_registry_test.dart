import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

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
}
