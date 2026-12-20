import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

Map<String, Object?> _q(String value, String unit) => {
  'value': value,
  'unit': unit,
};

void statsMoreTests() {
  test('acute against chronic load counts empty days as zero', () {
    // 27 rest-free days of 10, then one of 38: acute (10·6+38)/7 = 14,
    // chronic (10·27+38)/28 = 11.
    final days = [
      for (var i = 0; i < 28; i++)
        (
          date: addDays('2026-11-01', i),
          status: 'value',
          value: i == 27 ? 38.0 : 10.0,
        ),
      (date: '2026-11-29', status: 'unknown', value: null),
    ];
    final r = statsLoadRatio(days, lead: 27);
    final values = [for (final v in r['values']! as List) v as Map];
    equal(values.length, 2);
    equal(values.first['date'], '2026-11-28');
    equal(values.first['acute'], 14.0);
    equal(values.first['chronic'], 11.0);
    equal(values.first['ratio'], 1.273);
    // The empty day is zero load: (10·5+38)/7 and (10·26+38)/28.
    equal(values.last['acute'], 12.571);
    equal(values.last['chronic'], 10.643);
    equal(r['missingDays'], 'zero');
    equal((r['latest']! as Map)['date'], '2026-11-29');
    equal(r['maximum'], 1.273);
    // No load at all leaves the ratio unknown rather than infinite.
    final idle = statsLoadRatio([
      for (var i = 0; i < 28; i++)
        (date: addDays('2026-11-01', i), status: 'unknown', value: null),
    ], lead: 27);
    equal(((idle['values']! as List).single as Map)['ratio'], null);
    equal(idle['known'], 0);
    rejects(() => statsLoadRatio(days, lead: 27, acute: 28, chronic: 28));
  });

  test('reference values per week and body composition over time', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-stats-more-');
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
      await run('profile set', {
        'profile': {'sex': 'male', 'birthDate': '1990-01-01'},
        'expectedRevision': 0,
      });
      var n = 0;
      Future<void> weigh(String date, String kg) => run('mass record', {
        'measurement': {
          'id': 'm${n++}',
          'context': 'health',
          'observedAt': '${date}T07:00:00+01:00',
          'mass': _q(kg, 'kg'),
        },
      });
      Future<void> fat(String date, String percent, String method) =>
          run('observation record', {
            'observation': {
              'id': 'f${n++}',
              'measure': 'body-fat',
              'attributes': {'method': method},
              'value': _q(percent, 'percent'),
              'date': date,
            },
          });
      Future<void> eat(String date, String protein) async {
        await run('diary add', {
          'entry': {
            'id': 'e${n++}',
            'at': '${date}T12:00:00+01:00',
            'name': 'Food',
            'quick': {
              'energy': _q('2000', 'kcal'),
              'protein': _q(protein, 'g'),
            },
          },
        });
        await run('diary mark', {'date': date, 'status': 'complete'});
      }

      await weigh('2026-11-30', '80');
      // Week of 30 Nov: 100 g protein a day; week of 7 Dec: 40 g.
      for (final d in ['2026-11-30', '2026-12-01', '2026-12-02']) {
        await eat(d, '100');
      }
      for (final d in ['2026-12-07', '2026-12-08']) {
        await eat(d, '40');
      }
      final nordic = await run('diary reference', {
        'from': '2026-11-30',
        'until': '2026-12-16',
        'by': 'week',
      });
      equal(nordic['completeDays'], 5);
      final periods = [for (final p in nordic['periods']! as List) p as Map];
      equal(periods.length, 3);
      equal(periods[0]['from'], '2026-11-30');
      equal(periods[0]['until'], '2026-12-07');
      equal(periods[2]['until'], '2026-12-16');
      equal(periods[2]['completeDays'], 0);
      // 0.83 g/kg of 80 kg is 66.4 g.
      const key = 'protein:riPerKg';
      check(
        ((periods[0]['relations']! as Map)['meets']! as List).contains(key),
      );
      check(
        ((periods[1]['relations']! as Map)['below']! as List).contains(key),
      );
      check(
        ((periods[2]['relations']! as Map)['unknown']! as List).contains(key),
      );
      final row = (nordic['references']! as List)
          .cast<Map<String, Object?>>()
          .singleWhere(
            (r) => r['nutrient'] == 'protein' && r['kind'] == 'riPerKg',
          );
      // (3·100 + 2·40) / 5 = 76 g over the whole range.
      equal((row['intake']! as Map)['value'], '76');
      equal(row['relation'], 'meets');
      jsonEqual(row['byPeriod'], {'meets': 1, 'below': 1, 'unknown': 1});
      check(((nordic['summary']! as Map)['meets']! as List).contains(key));
      // Without `by` the output has no periods.
      final plain = await run('diary reference', {
        'from': '2026-11-30',
        'until': '2026-12-16',
      });
      check(!plain.containsKey('periods'));
      try {
        await run('diary reference', {
          'from': '2026-11-30',
          'until': '2026-12-16',
          'by': 'day',
        });
        check(false, 'by day was accepted');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }

      // Body composition: 80 kg at 25 % → 20 kg fat; 76 kg at 20 % → 15.2.
      await run('body source', {
        'from': '2026-01-01',
        'source': {'kind': 'series', 'method': 'bio-impedance'},
        'expectedRevision': 0,
      });
      await fat('2026-11-30', '25', 'bio-impedance');
      final c = await run('body composition', {
        'from': '2026-11-01',
        'until': '2026-12-20',
      });
      equal(c['policy'], 'bodytmi-body-composition/1');
      equal(c['measurementDates'], 1);
      equal(c['change'], null);
      await run('observation record', {
        'observation': {
          'id': 'mass-late',
          'measure': 'body-mass',
          'attributes': {'context': 'health'},
          'value': _q('76', 'kg'),
          'observedAt': '2026-12-14T07:00:00+01:00',
        },
      });
      await fat('2026-12-14', '20', 'bio-impedance');
      final two = await run('body composition', {
        'from': '2026-11-01',
        'until': '2026-12-20',
      });
      final points = [for (final p in two['points']! as List) p as Map];
      equal(points.length, 2);
      equal(points.last['date'], '2026-12-14');
      final change = two['change']! as Map;
      equal(change['days'], 14);
      equal(change['sameSource'], true);
      jsonEqual(change['mass'], _q('-4', 'kg'));
      jsonEqual(change['fatMass'], _q('-4.8', 'kg'));
      jsonEqual(change['fatFreeMass'], _q('0.8', 'kg'));
      jsonEqual(change['bodyFat'], _q('-0.05', 'ratio'));
      jsonEqual(points.first['fatMass'], _q('20', 'kg'));
      // Another method on the last date changes nothing while bio-impedance
      // is the selected source; selecting it from that date flags the change.
      await fat('2026-12-14', '18', 'dexa');
      await run('body source', {
        'from': '2026-12-10',
        'source': {'kind': 'series', 'method': 'dexa'},
        'expectedRevision': 1,
      });
      final mixed = await run('body composition', {
        'from': '2026-11-01',
        'until': '2026-12-20',
      });
      final mixedChange = mixed['change']! as Map;
      equal(mixedChange['sameSource'], false);
      check(mixedChange.containsKey('warning'));
      jsonEqual(mixedChange['bodyFat'], _q('-0.07', 'ratio'));
      // A date whose source has no value is listed, not guessed.
      await fat('2026-12-17', '21', 'bio-impedance');
      await run('body source', {
        'from': '2026-12-16',
        'source': {'kind': 'series', 'method': 'caliper'},
        'expectedRevision': 2,
      });
      final gap = await run('body composition', {
        'from': '2026-12-15',
        'until': '2026-12-20',
      });
      equal((gap['points']! as List).length, 0);
      equal(((gap['unresolved']! as List).single as Map)['date'], '2026-12-17');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
