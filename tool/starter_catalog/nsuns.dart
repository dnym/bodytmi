import 'dsl.dart';

typedef _Sets = List<(String, int)>;

// The T1 lifts' nine sets (factor of the lift's training max, reps); the
// third (1+) and last are as many as possible except where noted.
const _t1Volume = <(String, int)>[
  ('0.65', 8),
  ('0.75', 6),
  ('0.85', 4),
  ('0.85', 4),
  ('0.85', 4),
  ('0.80', 5),
  ('0.75', 6),
  ('0.70', 7),
  ('0.65', 8),
];
const _squatOhp = <(String, int)>[
  ('0.75', 5),
  ('0.85', 3),
  ('0.95', 1),
  ('0.90', 3),
  ('0.85', 3),
  ('0.80', 3),
  ('0.75', 5),
  ('0.70', 5),
  ('0.65', 5),
];
const _deadlift = <(String, int)>[
  ('0.75', 5),
  ('0.85', 3),
  ('0.95', 1),
  ('0.90', 3),
  ('0.85', 3),
  ('0.80', 3),
  ('0.75', 3),
  ('0.70', 3),
  ('0.65', 3),
];
const _benchHeavy = <(String, int)>[
  ('0.75', 5),
  ('0.85', 3),
  ('0.95', 1),
  ('0.90', 3),
  ('0.85', 5),
  ('0.80', 3),
  ('0.75', 5),
  ('0.70', 3),
  ('0.65', 5),
];

/// T2 sets: three ramping sets, then five more at the third set's weight.
_Sets _t2(String a, String b, String c, {int first = 6}) => [
  (a, first),
  (b, 5),
  (c, 3),
  (c, 5),
  (c, 7),
  (c, 4),
  (c, 6),
  (c, 8),
];

/// nSuns 5/3/1 LP, five-day version, from its author's spreadsheet.
Json nsuns() {
  // day → (T1 slot, library, training max, sets, AMRAP set ordinals),
  //       (T2 slot, library, training max, sets).
  final days = {
    'monday': (
      ('bench', '73', 'bench', _t1Volume, {9}),
      ('press', '687', 'press', _t2('0.50', '0.60', '0.70')),
    ),
    'tuesday': (
      ('squat', '615', 'squat', _squatOhp, {3, 9}),
      (
        'sumo-deadlift',
        '630',
        'deadlift',
        _t2('0.50', '0.60', '0.70', first: 5),
      ),
    ),
    'wednesday': (
      ('press', '687', 'press', _squatOhp, {3, 9}),
      ('incline-bench', '538', 'bench', _t2('0.40', '0.50', '0.60')),
    ),
    'thursday': (
      ('deadlift', '184', 'deadlift', _deadlift, {3, 9}),
      ('front-squat', '257', 'squat', _t2('0.35', '0.45', '0.55', first: 5)),
    ),
    'friday': (
      ('bench', '73', 'bench', _benchHeavy, {3, 9}),
      ('close-grip-bench', '76', 'bench', _t2('0.40', '0.50', '0.60')),
    ),
  };
  const names = {
    'monday': 'Monday: bench volume, overhead press',
    'tuesday': 'Tuesday: squat, sumo deadlift',
    'wednesday': 'Wednesday: overhead press, incline bench',
    'thursday': 'Thursday: deadlift, front squat',
    'friday': 'Friday: bench, close-grip bench',
  };
  Json workout(String day) {
    final (t1, t2) = days[day]!;
    return {
      'name': 'nSuns ${names[day]}',
      'slots': [tmLift(t1.$1, t1.$2), tmLift(t2.$1, t2.$2)],
      'plan': seq('workout', [
        seq('t1', [
          for (final (i, (factor, n)) in t1.$4.indexed) ...[
            if (i > 0) rest('t1-rest-$i', 120, max: 180),
            tmSet(
              't1-${i + 1}',
              t1.$1,
              t1.$3,
              factor,
              n,
              amrap: t1.$5.contains(i + 1),
            ),
          ],
        ]),
        rest('t2-before', 120, max: 180),
        seq('t2', [
          for (final (i, (factor, n)) in t2.$4.indexed) ...[
            if (i > 0) rest('t2-rest-$i', 90, max: 120),
            tmSet('t2-${i + 1}', t2.$1, t2.$3, factor, n),
          ],
        ]),
      ]),
    };
  }

  // Each lift's training max moves by its 1+ set (the third T1 set).
  const driver = {
    'squat': 'tuesday',
    'press': 'wednesday',
    'deadlift': 'thursday',
    'bench': 'friday',
  };
  const liftNames = {
    'squat': 'Squat',
    'bench': 'Bench press',
    'deadlift': 'Deadlift',
    'press': 'Overhead press',
  };
  return {
    'id': 'nsuns-lp-5-day',
    'name': 'nSuns 5/3/1 LP (5 days)',
    'source':
        'u/nSuns, "nSuns 5/3/1 LP" (the original r/Fitness post and its '
        '4/5/6-day spreadsheet, 5-day sheet); summary in the r/Fitness wiki.',
    'notes':
        'Five lifting days a week, each with a T1 lift (nine sets) and a '
        'T2 lift (eight sets), every weight a percentage of a training max '
        'set at 90% of your one-rep max. Warm up to the first set, do all '
        'sets of the first lift, then the second; then accessories as you '
        'need (the source suggests chest, arms and back on Monday; legs and '
        'abs on Tuesday; shoulders and chest on Wednesday; back and abs on '
        'Thursday; arms and other on Friday). Sets marked + are as many '
        'reps as possible. Each week, the training max of a lift moves by '
        'its 1+ set (Tuesday squat, Wednesday press, Thursday deadlift, '
        'Friday bench): 0–1 reps no change, 2–3 reps +5 lb, 4–5 reps '
        '+5–10 lb, more than 5 reps +10–15 lb; apply it after that '
        'session. The T2 lifts use the training max of their main lift '
        '(sumo deadlift the deadlift, incline and close-grip bench the '
        'bench, front squat the squat).',
    'choices': [
      for (final e in liftNames.entries)
        quantityChoice(
          '${e.key}-max',
          '${e.value}: one-rep max',
          notes: 'The training max starts at 90% of this.',
          minimum: q('20', 'kg'),
        ),
      quantityChoice(
        'step-2',
        'Training max step after 2–3 reps',
        notes: 'The source: 5 lb (about 2.5 kg).',
        minimum: q('0', 'kg'),
        defaultValue: q('2.5', 'kg'),
      ),
      quantityChoice(
        'step-4',
        'Training max step after 4–5 reps',
        notes: 'The source: 5–10 lb (about 2.5–4.5 kg).',
        minimum: q('0', 'kg'),
        defaultValue: q('2.5', 'kg'),
      ),
      quantityChoice(
        'step-6',
        'Training max step after more than 5 reps',
        notes: 'The source: 10–15 lb (about 4.5–7 kg).',
        minimum: q('0', 'kg'),
        defaultValue: q('5', 'kg'),
      ),
      quantityChoice(
        'rounding',
        'Round weights to',
        notes: 'The spreadsheet rounds to 2.5 kg (5 lb).',
        minimum: q('0.25', 'kg'),
        defaultValue: q('2.5', 'kg'),
      ),
    ],
    'workouts': {for (final day in days.keys) day: workout(day)},
    'program': {
      'name': 'nSuns 5/3/1 LP (5 days)',
      'plan': {
        'id': 'week',
        'type': 'group',
        'label': 'Five days',
        'children': [
          for (final day in days.keys)
            workoutDay(day, day, names[day]!.split(':').first),
        ],
      },
      'trainingMaxes': {
        for (final e in liftNames.entries)
          e.key: tmDeclaration(e.value, '${e.key}-max', {
            'day': driver[e.key],
            'slot': e.key,
            'metric': 'reps',
            'workSet': 3,
            'bands': [
              {'minimum': reps(0), 'increment': q('0', 'kg')},
              {'minimum': reps(2), 'increment': choice('step-2')},
              {'minimum': reps(4), 'increment': choice('step-4')},
              {'minimum': reps(6), 'increment': choice('step-6')},
            ],
          }),
      },
    },
  };
}
