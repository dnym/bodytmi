import 'dart:io';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'support.dart';

Map<String, Object?> _kg(String v) => {'value': v, 'unit': 'kg'};

WorkoutDefinition _workout(
  Map<String, Object?> scheme, {
  String work = '200',
}) => WorkoutDefinition.fromJson({
  'id': 'bench',
  'name': 'Bench',
  'slots': [
    {
      'id': 'bench',
      'exercise': 'bench-press',
      'implementation': 'barbell',
      'targets': {
        'mass': _kg(work),
        'reps': {'value': '5', 'unit': 'rep'},
      },
    },
  ],
  'plan': {
    'id': 'workout',
    'type': 'sequence',
    'children': [
      {
        'id': 'ramp',
        'type': 'warmup',
        'slot': 'bench',
        'scheme': scheme,
        'roundTo': _kg('2.5'),
        'restSeconds': 60,
      },
      {'id': 'ready', 'type': 'rest', 'durationSeconds': 120},
      {
        'id': 'sets',
        'type': 'repeat',
        'count': 3,
        'restBetweenSeconds': 180,
        'child': {'id': 'set', 'type': 'effort', 'slot': 'bench'},
      },
    ],
  },
});

List<String> _ramp(TrainingSession s) => [
  for (final set in s.sets)
    if (set.role == 'warmup')
      '${set.suggested['mass']!.enteredValue}x${set.suggested['reps']!.enteredValue}',
];

void warmupRampTests() {
  test('warm-up schemes follow the first work set', () {
    TrainingSession started(
      Map<String, Object?> scheme, {
      String work = '200',
    }) {
      final s = const TrainingService().start(
        sessionId: 's',
        revision: WorkoutRevision.publish(_workout(scheme, work: work)),
        startedAt: instant(1),
      );
      // Unexpanded, a ramp has no sets.
      equal(s.sets.length, 3);
      return const TrainingService().expandWarmups(s);
    }

    // Start 20 kg, +20 kg: every step below 200 kg, so nine sets.
    jsonEqual(
      _ramp(
        started({
          'mode': 'increment',
          'start': _kg('20'),
          'step': _kg('20'),
          'reps': 5,
          'repsDrop': 1,
        }),
      ),
      [
        '20x5',
        '40x4',
        '60x3',
        '80x2',
        '100x1',
        '120x1',
        '140x1',
        '160x1',
        '180x1',
      ],
    );
    // The count follows the working weight.
    equal(
      _ramp(
        started({
          'mode': 'increment',
          'start': _kg('20'),
          'step': _kg('20'),
          'reps': 5,
        }, work: '205'),
      ).length,
      10,
    );
    // Start 20 kg, five even steps (20, 56, 92, 128, 164) rounded down to
    // 2.5 kg.
    jsonEqual(
      _ramp(
        started({'mode': 'count', 'start': _kg('20'), 'sets': 5, 'reps': 5}),
      ),
      ['20x5', '55x5', '90x5', '127.5x5', '162.5x5'],
    );
    // Percentages of the work set, rounded down to 2.5 kg.
    final pct = {
      'mode': 'percent',
      'steps': [
        {'reps': 4, 'percent': '55'},
        {'reps': 3, 'percent': '70'},
        {'reps': 2, 'percent': '80'},
      ],
    };
    jsonEqual(_ramp(started(pct)), ['110x4', '140x3', '160x2']);
    jsonEqual(_ramp(started(pct, work: '102.5')), ['55x4', '70x3', '80x2']);
    // Rests between warm-ups, then the authored rest before work.
    final s = started(pct);
    jsonEqual(
      [
        for (final o in s.definition.plan.occurrences())
          o.id.split('/').skip(1).join('/'),
      ],
      [
        'ramp/w1',
        'ramp/r1',
        'ramp/w2',
        'ramp/r2',
        'ramp/w3',
        'ready',
        'sets[0]/set',
        'sets[0]/between',
        'sets[1]/set',
        'sets[1]/between',
        'sets[2]/set',
      ],
    );
    // Frozen in the session and checked on reading.
    jsonEqual(sessionFromJson(s.toJson()).toJson(), s.toJson());
    // Reps never below one; no warm-ups when the start is not below work.
    jsonEqual(
      _ramp(
        started({
          'mode': 'count',
          'start': _kg('20'),
          'sets': 3,
          'reps': 2,
          'repsDrop': 5,
        }, work: '20'),
      ),
      <String>[],
    );
    rejects(
      () => _workout({
        'mode': 'percent',
        'steps': [
          {'reps': 3, 'percent': '100'},
        ],
      }),
    );
    // A slot with a ramp has no authored warm-ups.
    rejects(
      () => WorkoutDefinition.fromJson({
        ..._workout(pct).toJson(),
        'plan': {
          'id': 'workout',
          'type': 'sequence',
          'children': [
            {
              'id': 'ramp',
              'type': 'warmup',
              'slot': 'bench',
              'scheme': pct,
              'roundTo': _kg('2.5'),
            },
            {'id': 'w', 'type': 'effort', 'slot': 'bench', 'role': 'warmup'},
            {'id': 'x', 'type': 'effort', 'slot': 'bench'},
          ],
        },
      }),
    );
  });

  test('back-off and drop sets follow the work set live', () {
    WorkoutDefinition workout(String work, {Map<String, Object?>? drop}) =>
        WorkoutDefinition.fromJson({
          'id': 'bench',
          'name': 'Bench',
          'slots': [
            {
              'id': 'bench',
              'exercise': 'bench-press',
              'implementation': 'barbell',
              'targets': {
                'mass': _kg(work),
                'reps': {'value': '5', 'unit': 'rep'},
              },
            },
          ],
          'plan': {
            'id': 'workout',
            'type': 'sequence',
            'children': [
              {
                'id': 'sets',
                'type': 'repeat',
                'count': 2,
                'child': {'id': 'set', 'type': 'effort', 'slot': 'bench'},
              },
              {
                'id': 'backoff',
                'type': 'effort',
                'slot': 'bench',
                'role': 'backoff',
                'relative': {
                  'mass': {
                    'of': 'firstWork',
                    'factor': '0.9',
                    'roundTo': _kg('2.5'),
                  },
                },
              },
              drop ??
                  {
                    'id': 'drop',
                    'type': 'effort',
                    'slot': 'bench',
                    'role': 'drop',
                    'relative': {
                      'mass': {
                        'of': 'previous',
                        'factor': '0.8',
                        'roundTo': _kg('2.5'),
                      },
                    },
                  },
            ],
          },
        });
    List<String> masses(String work) {
      final s = const TrainingService().applyRelativeTargets(
        const TrainingService().start(
          sessionId: 's',
          revision: WorkoutRevision.publish(workout(work)),
          startedAt: instant(1),
        ),
      );
      jsonEqual(sessionFromJson(s.toJson()).toJson(), s.toJson());
      return [for (final x in s.sets) x.suggested['mass']!.enteredValue];
    }

    // 90 % of 100 = 90; 80 % of 90 = 72, rounded down to 70.
    jsonEqual(masses('100'), ['100', '100', '90', '70']);
    // The work set moves; the back-off and drop follow.
    jsonEqual(masses('110'), ['110', '110', '97.5', '77.5']);
    // Work sets are moved by progression, not relative targets.
    rejects(
      () => workout(
        '100',
        drop: {
          'id': 'extra',
          'type': 'effort',
          'slot': 'bench',
          'relative': {
            'mass': {'of': 'previous', 'factor': '0.8', 'roundTo': _kg('2.5')},
          },
        },
      ),
    );
    // Only kinds the slot has.
    rejects(
      () => workout(
        '100',
        drop: {
          'id': 'drop',
          'type': 'effort',
          'slot': 'bench',
          'role': 'drop',
          'relative': {
            'reps': {'of': 'previous', 'factor': '0.8', 'roundTo': _kg('2.5')},
          },
        },
      ),
    );
  });

  test('stored starts generate warm-ups from the progressed weight', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-ramp-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      await training.publish(
        _workout({'mode': 'count', 'start': _kg('20'), 'sets': 5, 'reps': 5}),
        0,
      );
      final s = await training.start('s1', 'bench', 1, instant(1));
      jsonEqual(_ramp(s), ['20x5', '55x5', '90x5', '127.5x5', '162.5x5']);
      jsonEqual(_ramp(await training.session('s1')), _ramp(s));
      // A retried start returns the same frozen warm-ups.
      jsonEqual(
        _ramp(await training.start('s1', 'bench', 1, instant(1))),
        _ramp(s),
      );
      await store.archive();
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });
}
