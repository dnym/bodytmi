import 'dsl.dart';

const _lifts = {
  'squat': ('Squat', '615', 'lower'),
  'bench': ('Bench press', '73', 'upper'),
  'deadlift': ('Deadlift', '184', 'lower'),
  'press': ('Overhead press', '687', 'upper'),
};

/// Week → core sets (factor, reps; the third as many as possible) and the
/// first-set-last factor.
const _weeks = {
  1: ([('0.65', 5), ('0.75', 5), ('0.85', 5)], '0.65'),
  2: ([('0.70', 3), ('0.80', 3), ('0.90', 3)], '0.70'),
  3: ([('0.75', 5), ('0.85', 3), ('0.95', 1)], '0.75'),
};

/// Day → main lifts in order, and the assistance of the source's
/// "Bodyweight" template (push, pull, single leg or core).
const _days = {
  1: (
    ['squat', 'bench'],
    [('push-ups', '1551'), ('chin-ups', '1292'), ('leg-raises', '376')],
  ),
  2: (
    ['deadlift', 'press'],
    [('dips', '194'), ('inverted-rows', '1198'), ('split-squats', '1907')],
  ),
  3: (
    ['bench', 'squat'],
    [('push-ups', '1551'), ('pull-ups', '475'), ('leg-raises', '376')],
  ),
};

/// 5/3/1 for Beginners (Jim Wendler) as described by the r/Fitness wiki:
/// three days a week, two main lifts a day on a three-week wave of training
/// max percentages, then the training maxes go up.
Json fiveThreeOne() {
  List<Json> mainLift(String lift) => [
    for (final (i, (factor, n)) in [
      ('0.40', 5),
      ('0.50', 5),
      ('0.60', 3),
    ].indexed)
      tmSet('$lift-warm-up-${i + 1}', lift, lift, factor, n, role: 'warmup'),
  ];
  Json workout(int week, int day) {
    final (lifts, assistance) = _days[day]!;
    final (core, fsl) = _weeks[week]!;
    return {
      'name': '5/3/1 for Beginners, week $week day $day',
      'slots': [
        {
          'id': 'jumps',
          'exercise': library('1373'),
          'implementation': 'bodyweight',
          'targets': {'reps': reps(5)},
        },
        for (final lift in lifts) tmLift(lift, _lifts[lift]!.$2),
        for (final (id, lib) in assistance)
          {
            'id': id,
            'exercise': library(lib),
            'implementation': 'bodyweight',
            'targets': {'reps': reps(5)},
            'prefill': ['reps'],
          },
      ],
      'plan': seq('workout', [
        repeat(
          'jumps',
          3,
          effort('jump-set', 'jumps', role: 'warmup'),
          rest: 60,
        ),
        for (final lift in lifts)
          seq(lift, [
            ...mainLift(lift),
            for (final (i, (factor, n)) in core.indexed) ...[
              rest('$lift-rest-${i + 1}', 90, max: 180),
              tmSet('$lift-${i + 1}', lift, lift, factor, n, amrap: i == 2),
            ],
            rest('$lift-fsl-rest', 90, max: 180),
            repeat(
              '$lift-fsl',
              5,
              tmSet('$lift-fsl-set', lift, lift, fsl, 5),
              rest: 60,
              restMax: 120,
            ),
            rest('$lift-after', 120, max: 180),
          ]),
        // 50–100 reps of each; the source's bodyweight template starts at
        // ten sets of five, the last set as many as possible.
        repeat(
          'assistance',
          10,
          seq('assistance-round', [
            for (final (id, _) in assistance) effort('$id-set', id),
          ]),
          rest: 60,
        ),
      ]),
    };
  }

  // The last session of a cycle where a lift appears moves its training
  // max, whatever the reps.
  const lastDay = {'squat': 3, 'bench': 3, 'deadlift': 2, 'press': 2};
  return {
    'id': 'five-three-one-beginners',
    'name': '5/3/1 for Beginners',
    'source':
        'Jim Wendler, "5/3/1 for Beginners"; as described by the r/Fitness '
        'wiki, "5/3/1 for Beginners", The Fitness Wiki (thefitness.wiki).',
    'notes':
        'Three days a week (for example Monday, Wednesday, Friday), each with '
        'two main lifts: squat and bench press, deadlift and overhead press, '
        'bench press and squat. Every weight is a percentage of a training '
        'max, set at 90% of your estimated one-rep max. Weeks 1–3: 65/75/85% '
        'for 5/5/5+, 70/80/90% for 3/3/3+, 75/85/95% for 5/3/1+, each '
        'followed by five sets of five at the first set\'s weight (first set '
        'last). The + set is as many reps as possible with crisp, fast reps, '
        'never grinders. The 40/50/60% warm-up sets are optional (skip them '
        'if you like); warm up first with 10–15 jumps or throws over 2–3 '
        'sets. Rest 1.5–3 minutes between main sets, less for the five sets '
        'of five and assistance. Assistance: 50–100 reps each of a push, a '
        'pull and a single-leg or core exercise; the bodyweight template '
        'here starts at 10x5 (last set as many as possible), works up to '
        '10x10, then to fewer, longer sets up to 5x20. Swap in other '
        'exercises from the source if you like. After each three-week cycle '
        'the training maxes go up (5 lb upper, 10 lb lower) whatever the '
        'reps: apply it from the cycle\'s last session of each lift. If a '
        'lift keeps missing its reps for a whole cycle, lower its training '
        'max by three increments.',
    'choices': [
      for (final e in _lifts.entries)
        quantityChoice(
          '${e.key}-max',
          '${e.value.$1}: estimated one-rep max',
          notes:
              'The source: work up to a weight you can do 3–5 good reps with '
              'and estimate your one-rep max from it. The training max '
              'starts at 90% of this.',
          minimum: q('20', 'kg'),
        ),
      quantityChoice(
        'upper-step',
        'Training max step per cycle, bench and overhead press',
        notes: 'The source: 5 lb (about 2.5 kg).',
        minimum: q('0.5', 'kg'),
        defaultValue: q('2.5', 'kg'),
      ),
      quantityChoice(
        'lower-step',
        'Training max step per cycle, squat and deadlift',
        notes: 'The source: 10 lb (about 5 kg).',
        minimum: q('0.5', 'kg'),
        defaultValue: q('5', 'kg'),
      ),
      quantityChoice(
        'rounding',
        'Round weights to',
        notes: 'The smallest step your plates allow.',
        minimum: q('0.25', 'kg'),
        defaultValue: q('2.5', 'kg'),
      ),
    ],
    'workouts': {
      for (var week = 1; week <= 3; week++)
        for (var day = 1; day <= 3; day++) 'w${week}d$day': workout(week, day),
    },
    'program': {
      'name': '5/3/1 for Beginners',
      'plan': {
        'id': 'cycle',
        'type': 'group',
        'label': 'Three-week cycle',
        'children': [
          for (var week = 1; week <= 3; week++)
            {
              'id': 'week-$week',
              'type': 'group',
              'label': 'Week $week',
              'children': [
                for (var day = 1; day <= 3; day++)
                  workoutDay(
                    'w${week}d$day',
                    'w${week}d$day',
                    'Week $week, day $day',
                  ),
              ],
            },
        ],
      },
      'trainingMaxes': {
        for (final e in _lifts.entries)
          e.key: tmDeclaration(e.value.$1, '${e.key}-max', {
            'day': 'w3d${lastDay[e.key]}',
            'slot': e.key,
            'metric': 'reps',
            'bands': [
              {'minimum': reps(0), 'increment': choice('${e.value.$3}-step')},
            ],
          }),
      },
    },
  };
}
