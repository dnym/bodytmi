import 'dsl.dart';

/// r/Fitness Basic Beginner Routine: A/B, 3x5+ on every lift, weight added
/// every session, a double step after more than ten reps on the last set and
/// a 10% deload under fifteen total reps.
Json basicBeginner() {
  Json lift(String id, String libraryId, String equipment, String start) => {
    'id': id,
    'exercise': library(libraryId),
    'implementation': equipment == 'pull-up-bar' ? 'bodyweight' : 'barbell',
    'equipment': equipment,
    'targets': {'load': choice(start), 'reps': reps(5)},
    'progression': presetRef(
      const {'squat', 'deadlift'}.contains(id) ? 'lower' : 'upper',
    ),
  };
  // Three sets of five, the last as many as possible; 2-3 minutes between
  // sets.
  Json sets(String id) => seq(id, [
    repeat('$id-sets', 2, effort('$id-set', id), rest: 120, restMax: 180),
    rest('$id-rest', 120, max: 180),
    effort('$id-last', id, objectives: amrap(5)),
  ]);
  // Up to five minutes between exercises.
  Json between(String id) => rest(id, 120, max: 300);
  Json workout(String name, List<Json> slots) => {
    'name': name,
    'slots': slots,
    'plan': seq('workout', [
      sets(slots[0]['id'] as String),
      between('next-1'),
      sets(slots[1]['id'] as String),
      between('next-2'),
      sets(slots[2]['id'] as String),
    ]),
  };
  Json preset(String step, String bonus) => {
    'name': 'Basic Beginner Routine',
    'ruleType': 'threshold',
    'rule': {
      'metric': 'reps',
      'performance': {
        'direction': 'higher',
        'failureLimit': reps(15),
        'advancementLimit': reps(15),
      },
      'aggregation': {'mode': 'total'},
      'failureAggregation': {'mode': 'total'},
      'increments': {'load': choice(step)},
      'incrementBands': {
        'aggregation': {'mode': 'last'},
        'bands': [
          {
            'id': 'over-ten',
            'threshold': reps(11),
            'increments': {'load': choice(bonus)},
          },
        ],
      },
      'deloadAfter': 1,
      'deloadMetrics': ['load'],
      'deloadPercent': '10',
    },
  };
  Json start(String id, String label, {String value = '20'}) => quantityChoice(
    id,
    label,
    defaultValue: q(value, 'kg'),
    notes: value == '0'
        ? 'Weight added to your body weight. Can\'t do chin-ups yet? The '
              'source suggests negatives, a lat pulldown, assisted chin-ups or '
              'a bodyweight progression; substitute the exercise in the '
              'workout.'
        : 'The source: start with the empty bar and add 10–20 lb (5–10 kg) '
              'a set until form or bar speed falters; that weight is your '
              'start. Be conservative.',
  );
  Json step(String id, String label, String kg, String source) =>
      quantityChoice(
        id,
        label,
        notes: 'The source: $source, on the total weight (not per side).',
        minimum: q('0.25', 'kg'),
        defaultValue: q(kg, 'kg'),
      );
  return {
    'id': 'basic-beginner-routine',
    'name': 'Basic Beginner Routine',
    'source':
        'r/Fitness wiki, "r/Fitness Basic Beginner Routine", The Fitness '
        'Wiki (thefitness.wiki).',
    'notes':
        'A "training wheels" barbell routine for complete beginners. '
        'Alternate workout A and B with a full day of rest between (for '
        'example Monday, Wednesday, Friday). Every lift is 3x5+: three sets '
        'of five, the last set as many reps as possible, stopping with one or '
        'two reps left (not at failure). Rest 2–3 minutes between sets and up '
        'to 5 between exercises. Each session adds weight to every lift: '
        'more after more than ten reps on the last set. Under fifteen total '
        'reps, the next session is 10% lighter. Do at least two cardio or '
        'conditioning sessions a week as well, one easy (15–30 minutes) and '
        'one hard (10–15 minutes), after lifting or on other days. Run it '
        'for at most three months, then move on to a fuller programme such '
        'as GZCLP.',
    'choices': [
      start('row-start', 'Barbell row starting weight'),
      start('bench-start', 'Bench press starting weight'),
      start('squat-start', 'Squat starting weight'),
      start('chinup-start', 'Chin-up added weight', value: '0'),
      start('ohp-start', 'Overhead press starting weight'),
      start('deadlift-start', 'Deadlift starting weight'),
      step(
        'upper-step',
        'Weight added per session, upper body',
        '1.25',
        '2.5 lb (about 1.25 kg) to rows, bench press, overhead press and '
            'chin-ups',
      ),
      step(
        'lower-step',
        'Weight added per session, squat and deadlift',
        '2.5',
        '5 lb (about 2.5 kg) to squats and deadlifts',
      ),
      step(
        'upper-bonus',
        'Upper-body step after more than ten reps',
        '2.5',
        '5 lb (about 2.5 kg) instead when the last set passes ten reps',
      ),
      step(
        'lower-bonus',
        'Lower-body step after more than ten reps',
        '5',
        '10 lb (about 5 kg) instead when the last set passes ten reps',
      ),
    ],
    'workouts': {
      'a': workout('Basic Beginner A', [
        lift('row', '1698', 'barbell', 'row-start'),
        lift('bench', '73', 'barbell', 'bench-start'),
        lift('squat', '615', 'barbell', 'squat-start'),
      ]),
      'b': workout('Basic Beginner B', [
        lift('chinup', '1292', 'pull-up-bar', 'chinup-start'),
        lift('ohp', '687', 'barbell', 'ohp-start'),
        lift('deadlift', '184', 'barbell', 'deadlift-start'),
      ]),
    },
    'program': {
      'name': 'Basic Beginner Routine',
      'plan': {
        'id': 'rotation',
        'type': 'group',
        'label': 'A B',
        'children': [
          workoutDay('a', 'a', 'Workout A'),
          workoutDay('b', 'b', 'Workout B'),
        ],
      },
    },
    'presets': {
      'upper': preset('upper-step', 'upper-bonus'),
      'lower': preset('lower-step', 'lower-bonus'),
    },
  };
}
