import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

List<DayValue> _days(String from, List<double?> values) => [
  for (var i = 0; i < values.length; i++)
    (
      date: addDays(from, i),
      status: values[i] == null ? 'unknown' : 'value',
      value: values[i],
    ),
];

void seriesStatsTests() {
  test('series statistics on known values', () {
    // 2026-12-07 is a Monday.
    final summary = statsSummary(_days('2026-12-07', [1, 2, 3, 4, null]));
    equal(summary['days'], 5);
    equal(summary['known'], 4);
    equal(summary['mean'], 2.5);
    equal(summary['median'], 2.5);
    equal(summary['p25'], 1.75);
    equal(summary['sum'], 10.0);
    equal(statsSummary(_days('2026-12-07', [null]))['known'], 0);

    final two = _days('2026-12-07', [for (var i = 1; i <= 14; i++) i * 1.0]);
    final weeks = statsResample(two, period: 'week', how: 'mean');
    equal(weeks.length, 2);
    equal(weeks[0]['period'], '2026-12-07');
    equal(weeks[0]['value'], 4.0);
    equal(weeks[1]['value'], 11.0);
    final wed = statsResample(two, period: 'week', how: 'sum', weekStart: 3);
    equal(wed.first['period'], '2026-12-02');
    equal(wed.first['days'], 2);
    equal(wed.first['value'], 3.0);
    final months = statsResample(
      _days('2026-11-29', [1, 2, null, 4]),
      period: 'month',
      how: 'count',
    );
    equal(months.length, 2);
    equal(months[0]['value'], 2.0);
    equal(months[1]['value'], 1.0);

    final rolling = statsRolling(
      _days('2026-12-05', [1, 2, 3, null, 5]),
      window: 3,
      how: 'mean',
      lead: 2,
    );
    equal(rolling.length, 3);
    equal(rolling[0]['value'], 2.0);
    equal(rolling[1]['value'], 2.5);
    equal(rolling[2]['known'], 2);
    final strict = statsRolling(
      _days('2026-12-05', [1, 2, 3, null, null]),
      window: 3,
      how: 'sum',
      lead: 2,
      minKnown: 2,
    );
    equal(strict[2]['value'], null);

    final line = statsTrend(
      _days('2026-12-07', [1, 3, null, 7, 9, 11]),
      per: 'week',
    );
    equal(line['status'], 'fitted');
    equal(line['slope'], 14.0);
    equal(line['low'], 14.0);
    equal(line['r2'], 1.0);
    equal(line['fittedLast'], 11.0);
    equal(
      statsTrend(_days('2026-12-07', [1, null, 2]))['status'],
      'too-few-values',
    );
    final noisy = statsTrend(_days('2026-12-07', [1, 3, 2, 4, 3, 5]));
    check(
      (noisy['low']! as double) < (noisy['slope']! as double) &&
          (noisy['slope']! as double) < (noisy['high']! as double),
      '$noisy',
    );

    final compare = statsCompare(
      _days('2026-12-07', [12, 14]),
      _days('2026-11-30', [10, 10, null]),
    );
    equal(compare['meanDifference'], 3.0);
    equal(compare['meanPercentChange'], 30.0);

    final weekday = statsWeekday(two);
    final days = weekday['weekdays']! as List;
    equal((days[0] as Map)['mean'], 4.5);
    equal((weekday['saturdayAndSunday']! as Map)['known'], 4);

    final runs = statsThreshold(
      _days('2026-12-07', [5, 6, null, 7, 8, 9]),
      ValueCondition('atLeast', value: 6),
    );
    equal(runs['known'], 5);
    equal(runs['met'], 4);
    equal(runs['share'], 0.8);
    equal(runs['longestRun'], 3);
    equal(runs['longestRunUntil'], '2026-12-13');
    equal(runs['currentRun'], 3);
    equal(
      statsThreshold(
        _days('2026-12-07', [1, 5, 9]),
        ValueCondition('within', minimum: 2, maximum: 9),
      )['met'],
      2,
    );

    final x = _days('2026-12-07', [1, 2, 3, 4, 5, null]);
    final square = _days('2026-12-07', [1, 4, 9, 16, 25, 36]);
    final c = statsCorrelate(x, square);
    equal(c['pairs'], 5);
    equal(c['spearman'], 1.0);
    check((c['pearson']! as double) < 1, '$c');
    check(c.containsKey('pearsonLow'), '$c');
    equal(
      statsCorrelate(x, _days('2026-12-07', [2, 2, 2, 2, 2, 2]))['status'],
      'no-variation',
    );
    equal(
      statsCorrelate(
        x,
        _days('2026-12-07', [1, null, null, null, 2, 3]),
      )['status'],
      'too-few-pairs',
    );

    final split = statsSplit(
      _days('2026-12-07', [10, 20, 30, 40]),
      _days('2026-12-07', [1, 0, 1, null]),
      ValueCondition('atLeast', value: 1),
    );
    equal((split['met']! as Map)['mean'], 20.0);
    equal((split['notMet']! as Map)['mean'], 20.0);
    equal(split['groupUnknown'], 1);
    equal(split['meanDifference'], 0.0);

    final histogram = statsDistribution(
      _days('2026-12-07', [1, 2, 3, 4]),
      buckets: 2,
    );
    equal(
      [
        for (final b in histogram['bins']! as List) (b as Map)['count'],
      ].join(','),
      '2,2',
    );
    final widths = statsDistribution(
      _days('2026-12-07', [12, 18, 25]),
      width: 10,
    );
    equal((widths['bins']! as List).length, 2);
    equal(((widths['bins']! as List).first as Map)['low'], 10.0);

    for (final bad in [
      () => ValueCondition('atLeast'),
      () => ValueCondition('within', minimum: 3, maximum: 1),
      () => ValueCondition('between', value: 1),
      () => statsResample(two, period: 'year', how: 'mean'),
      () => statsDistribution(two),
    ]) {
      rejects(bad, 'validation');
    }
  });

  test('series stats over a profile through the CLI', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-stats-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> stats(Map<String, Object?> f) async =>
          (await executeCommand('series stats', {
                'schemaVersion': 1,
                'database': db,
                'name': 'measure:body-mass;context=health',
                'from': '2026-11-11',
                'until': '2026-12-10',
                ...f,
              }))['data']!
              as Map<String, Object?>;
      final summary = await stats({'op': 'summary'});
      equal(summary['policy'], 'bodytmi-series-stats/1');
      equal((summary['series']! as Map)['unit'], 'kg');
      check(((summary['result']! as Map)['known']! as int) > 7, '$summary');

      final weekly = await stats({'op': 'resample', 'period': 'week'});
      check(
        (((weekly['result']! as Map)['buckets']! as List).length) >= 4,
        '$weekly',
      );
      final rolling = await stats({'op': 'rolling', 'window': 7});
      equal((((rolling['result']! as Map)['values']! as List).length), 29);
      final trend = await stats({'op': 'trend'});
      equal((trend['result']! as Map)['status'], 'fitted');
      final compare = await stats({'op': 'compare'});
      equal((compare['baseline']! as Map)['from'], '2026-10-13');
      equal((compare['baseline']! as Map)['until'], '2026-11-11');
      final threshold = await stats({
        'op': 'threshold',
        'condition': {'relation': 'below', 'value': '200'},
      });
      equal(
        (threshold['result']! as Map)['met'],
        (threshold['result']! as Map)['known'],
      );
      final correlate = await stats({
        'op': 'correlate',
        'other': 'measure:steps',
        'lag': 1,
      });
      equal((correlate['other']! as Map)['from'], '2026-11-12');
      final split = await stats({
        'op': 'split',
        'other': 'training:sessions',
        'condition': {'relation': 'atLeast', 'value': 1},
      });
      equal((split['result']! as Map)['lag'], 0);
      final histogram = await stats({'op': 'distribution', 'buckets': 4});
      equal((((histogram['result']! as Map)['bins']! as List).length), 4);
      await stats({'op': 'weekday'});

      for (final bad in [
        {'op': 'median'},
        {'op': 'summary', 'window': 3},
        {'op': 'resample'},
        {'op': 'rolling', 'window': 1},
        {'op': 'correlate'},
        {'op': 'split', 'other': 'training:sessions'},
        {
          'op': 'threshold',
          'condition': {'relation': 'atLeast'},
        },
        {'op': 'distribution', 'buckets': 0},
      ]) {
        try {
          await stats(bad);
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('derived series', () async {
    equal(
      splitSeriesArguments('a:b,latest(c:d;e=f,7)').join('|'),
      'a:b|latest(c:d;e=f,7)',
    );
    rejects(() => splitSeriesArguments('a,(b'));
    rejects(() => splitSeriesArguments('a,'));
    final carried = carryLatest(
      _days('2026-12-01', [80, null, null, null, 81, null]),
      3,
    );
    equal(
      [for (final d in carried) d.value ?? '-'].join(','),
      '80.0,80.0,80.0,-,81.0,81.0',
    );
    final ratio = combineSeries(
      'ratio',
      _days('2026-12-01', [160, 120, null, 90]),
      _days('2026-12-01', [80, 0, 80, 90]),
    );
    equal([for (final d in ratio) d.value ?? '-'].join(','), '2.0,-,-,1.0');
    equal(
      combineSeries(
        'difference',
        _days('2026-12-01', [5]),
        _days('2026-12-01', [7]),
      ).single.value,
      -2.0,
    );

    final dir = await Directory.systemTemp.createTemp('bodytmi-derived-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> run(
        String command,
        Map<String, Object?> f,
      ) async =>
          (await executeCommand(command, {
                'schemaVersion': 1,
                'database': db,
                'from': '2026-11-11',
                'until': '2026-12-10',
                ...f,
              }))['data']!
              as Map<String, Object?>;
      const mass = 'measure:body-mass;context=health';
      final raw = await run('series get', {'name': mass});
      final carried = await run('series get', {'name': 'latest($mass,7)'});
      equal((carried['series']! as Map)['unit'], 'kg');
      check(
        (carried['daysWithValue']! as int) >= (raw['daysWithValue']! as int),
        'carried $carried',
      );
      final perKg = await run('series get', {
        'name': 'ratio(measure:steps,latest($mass,7))',
      });
      final series = perKg['series']! as Map;
      equal(series['unit'], 'step/kg');
      equal(series['source'], 'derived');
      equal((series['formula']! as Map)['op'], 'ratio');
      equal(perKg['days'], 29);
      // A ratio is known only where steps are.
      final steps = await run('series get', {'name': 'measure:steps'});
      check(
        (perKg['daysWithValue']! as int) <= (steps['daysWithValue']! as int),
        '$perKg',
      );
      final change = await run('series stats', {
        'name': 'difference($mass,latest($mass,7))',
        'op': 'summary',
      });
      equal(((change['result']! as Map)['max']), 0.0);
      final corr = await run('series stats', {
        'name': mass,
        'op': 'correlate',
        'other': 'latest($mass,3)',
      });
      equal((corr['other']! as Map)['name'], 'latest($mass,3)');
      final list = await executeCommand('series list', {
        'schemaVersion': 1,
        'database': db,
      });
      equal(((list['data']! as Map)['derived']! as List).first, 'ratio(A,B)');
      for (final bad in [
        'sum(measure:steps,$mass)',
        'ratio(measure:steps)',
        'latest($mass,0)',
        'latest($mass,x)',
        'mean($mass,$mass)',
        'ratio($mass,$mass',
        'latest(latest(latest(latest(latest($mass,2),2),2),2),2)',
      ]) {
        try {
          await run('series get', {'name': bad});
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('outliers and change points', () async {
    final steady = <double?>[10, 11, 10, 12, 11, 10, 11, 12, 10, 11, 30];
    final o = statsOutliers(_days('2026-12-01', steady), lead: 0);
    equal(o['tooFewEarlier'], 7);
    equal(o['judged'], 4);
    final found = [for (final x in o['outliers']! as List) x as Map];
    equal(found.length, 1);
    equal(found.single['date'], '2026-12-11');
    equal(found.single['median'], 11.0);
    equal(found.single['mad'], 1.0);
    check((found.single['robustZ']! as double) > 12, '$found');
    final flat = statsOutliers(
      _days('2026-12-01', [5, 5, 5, 5, 5, 5, 5, 9]),
      lead: 0,
    );
    equal(flat['noSpread'], 1);
    equal((flat['outliers']! as List).length, 0);
    rejects(
      () => statsOutliers(_days('2026-12-01', steady), lead: 0, window: 3),
    );

    final step = <double?>[
      for (var i = 0; i < 10; i++) 10.0 + i % 2,
      for (var i = 0; i < 10; i++) 20.0 + i % 2,
    ];
    final c = statsChangePoints(_days('2026-12-01', step), minSegment: 5);
    equal(c['status'], 'computed');
    final changes = [for (final x in c['changes']! as List) x as Map];
    equal(changes.length, 1);
    equal(changes.single['date'], '2026-12-11');
    equal(changes.single['before'], 10.5);
    equal(changes.single['after'], 20.5);
    equal(changes.single['difference'], 10.0);
    equal(((c['segments']! as List).last as Map)['until'], '2026-12-21');
    // Two shifts, with an unknown day that does not count.
    final twice = statsChangePoints(
      _days('2026-12-01', [
        for (var i = 0; i < 8; i++) 10.0 + i % 2,
        null,
        for (var i = 0; i < 8; i++) 30.0 + i % 2,
        for (var i = 0; i < 8; i++) 20.0 + i % 2,
      ]),
      minSegment: 5,
    );
    equal(
      [for (final x in twice['changes']! as List) (x as Map)['date']].join(','),
      '2026-12-10,2026-12-18',
    );
    equal(
      statsChangePoints(_days('2026-12-01', step.sublist(0, 9)))['status'],
      'too-few-values',
    );
    equal(
      statsChangePoints(
        _days('2026-12-01', [for (var i = 0; i < 20; i++) 4]),
      )['status'],
      'no-variation',
    );
    final quiet = statsChangePoints(
      _days('2026-12-01', [for (var i = 0; i < 30; i++) 10.0 + i % 3]),
    );
    equal((quiet['changes']! as List).length, 0);

    final dir = await Directory.systemTemp.createTemp('bodytmi-shift-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> stats(Map<String, Object?> f) async =>
          (await executeCommand('series stats', {
                'schemaVersion': 1,
                'database': db,
                'name': 'measure:body-mass;context=health',
                'from': '2026-10-15',
                'until': '2026-12-10',
                ...f,
              }))['data']!
              as Map<String, Object?>;
      final shifts = await stats({'op': 'changepoints'});
      check(
        const {
          'computed',
          'too-few-values',
        }.contains((shifts['result']! as Map)['status']),
        '$shifts',
      );
      final odd = await stats({'op': 'outliers', 'window': 14});
      check(((odd['result']! as Map)['judged']! as int) > 0, '$odd');
      for (final bad in [
        {'op': 'outliers', 'window': 400},
        {'op': 'outliers', 'threshold': 0},
        {'op': 'changepoints', 'maxPoints': 0},
        {'op': 'changepoints', 'window': 7},
      ]) {
        try {
          await stats(bad);
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
