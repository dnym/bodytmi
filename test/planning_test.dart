import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

void planningTests() {
  test('daily metrics, targets and planning records validate', () {
    DailyMetric.fromJson({'source': 'sleep', 'field': 'onsetClock'});
    DailyMetric.fromJson({
      'source': 'observation',
      'measure': 'pain',
      'attributes': {'site': 'knee'},
      'summary': 'max',
    });
    rejects(() => DailyMetric.fromJson({'source': 'weather'}));
    rejects(() => DailyMetric.fromJson({'source': 'sleep', 'field': 'naps'}));
    rejects(
      () => DailyMetric.fromJson({
        'source': 'observation',
        'measure': 'body-mass',
        'resolved': true,
        'summary': 'mean',
      }),
    );
    rejects(
      () => DailyMetric.fromJson({
        'source': 'activity',
        'category': 'movement',
        'kind': 'walk',
        'field': 'minutes',
      }),
    );
    final within = Target.fromJson({
      'relation': 'within',
      'minimum': '420',
      'maximum': '540',
    });
    check(within.met(480) && !within.met(400));
    rejects(
      () => Target.fromJson({
        'relation': 'within',
        'minimum': '5',
        'maximum': '4',
      }),
    );
    final stats = describeValues([
      (date: 'a', status: 'value', value: 1),
      (date: 'b', status: 'value', value: 2),
      (date: 'c', status: 'unknown', value: null),
      (date: 'd', status: 'value', value: 6),
    ]);
    equal(stats['known'], 3);
    equal(stats['mean'], 3.0);
    equal(stats['median'], 2.0);
    equal(stats['sd'], 2.646);
    rejects(
      () => Goal.fromJson({
        'id': 'g',
        'version': 1,
        'name': 'G',
        'metric': {'source': 'sleep', 'field': 'onsetClock'},
        'aggregate': 'sum',
        'target': {'relation': 'atMost', 'value': '0'},
        'from': '2026-11-01',
        'status': 'active',
      }),
    );
    final r = Routine.fromJson({
      'id': 'r',
      'version': 1,
      'name': 'R',
      'action': {'kind': 'check'},
      'schedule': {
        'weekdays': [1, 3, 5],
        'relative': {'anchor': 'meal', 'meal': 'lunch', 'offsetMinutes': 60},
      },
      'from': '2026-11-16',
    });
    equal(r.dueSince('2026-11-16', null), '2026-11-16');
    equal(r.dueSince('2026-11-17', null), null);
    equal(r.dueSince('2026-11-09', null), null);
    check(!r.staysDue);
    rejects(
      () => Routine.fromJson({
        'id': 'r',
        'version': 1,
        'name': 'R',
        'action': {'kind': 'check'},
        'schedule': {
          'relative': {'anchor': 'meal'},
        },
        'from': '2026-11-16',
      }),
    );
  });

  test('weekly and longer routines stay due; intervals follow the log', () {
    Routine routine(
      Map<String, Object?> schedule, {
      Map<String, Object?> action = const {
        'kind': 'observation',
        'measure': 'circumference',
        'attributes': {'site': 'waist'},
      },
      String? until,
    }) => Routine.fromJson({
      'id': 'r',
      'version': 1,
      'name': 'R',
      'action': action,
      'schedule': schedule,
      'from': '2026-11-02', // a Monday
      'until': ?until,
    });

    // One weekday: due each Sunday, and until logged or skipped.
    final weekly = routine({
      'weekdays': [7],
    });
    check(weekly.staysDue);
    equal(weekly.dueSince('2026-11-07', null), null);
    equal(weekly.dueSince('2026-11-08', null), '2026-11-08');
    equal(weekly.dueSince('2026-11-10', null), '2026-11-08');
    equal(weekly.dueSince('2026-11-11', '2026-11-10'), null);
    // A Saturday value does not answer for Sunday.
    equal(weekly.dueSince('2026-11-15', '2026-11-14'), '2026-11-15');
    equal(weekly.nextDue('2026-11-10', '2026-11-09'), '2026-11-15');
    equal(weekly.nextDue('2026-11-15', null, doneToday: true), '2026-11-22');

    // Daily, several weekdays and weekly ticks lapse with their day.
    check(!routine({}).staysDue);
    final several = routine({
      'weekdays': [1, 4],
    });
    equal(several.dueSince('2026-11-03', null), null);
    final tick = routine(
      {
        'weekdays': [7],
      },
      action: {'kind': 'check'},
    );
    equal(tick.dueSince('2026-11-09', null), null);

    // Every four weeks near a Sunday, counted from the last value.
    final monthly = routine({
      'weekdays': [7],
      'every': {'count': 4, 'unit': 'week'},
    });
    equal(monthly.dueSince('2026-11-07', null), null);
    equal(monthly.dueSince('2026-11-09', null), '2026-11-08');
    // Two days late (Tuesday) or a day early (Saturday): Sunday again.
    equal(monthly.nextDue('2026-11-11', '2026-11-10'), '2026-12-06');
    equal(monthly.nextDue('2026-11-15', '2026-11-14'), '2026-12-13');
    equal(monthly.dueSince('2026-12-20', '2026-11-10'), '2026-12-06');
    // A value from before the reminder counts, but is never overdue.
    equal(monthly.nextDue('2026-11-02', '2026-10-25'), '2026-11-22');
    equal(monthly.nextDue('2026-11-02', '2026-01-04'), '2026-11-08');

    // Months keep the day or end with the month.
    final months = routine({
      'every': {'count': 3, 'unit': 'month'},
    });
    equal(months.nextDue('2026-12-01', '2026-11-30'), '2027-02-28');
    equal(
      routine({
        'every': {'count': 60, 'unit': 'month'},
      }).nextDue('2026-11-03', '2026-11-02'),
      '2031-11-02',
    );
    equal(
      routine({
        'every': {'count': 3, 'unit': 'month'},
      }, until: '2026-12-01').nextDue('2026-11-03', '2026-11-02'),
      null,
    );

    for (final bad in <Map<String, Object?>>[
      {'weekdays': <Object?>[]},
      {
        'every': {'count': 0, 'unit': 'week'},
      },
      {
        'every': {'count': 2, 'unit': 'day'},
      },
      {
        'every': {'count': 61, 'unit': 'month'},
      },
    ]) {
      rejects(() => routine(bad));
    }
    rejects(
      () => routine(
        {},
        action: {
          'kind': 'observation',
          'measure': 'height',
          'attributes': <String, Object?>{},
        },
      ),
    );
  });
}
