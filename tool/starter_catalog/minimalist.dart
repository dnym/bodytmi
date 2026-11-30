import 'dsl.dart';

final List<Json> minimalistExercises = [
  exercise(
    'walking-lunge',
    'Walking lunge',
    'Gående utfallssteg',
    notes:
        'Step forward into a lunge, lower the back knee towards the floor, '
        'then bring the back foot through into the next step.',
  ),
];

/// r/bodyweightfitness's Minimalist Routine: a circuit of lunges, push-ups,
/// rows and plank shoulder taps, 2–6 rounds with little or no rest.
Json minimalist() {
  Json move(String id, Object exercise) => {
    'id': id,
    'exercise': exercise,
    'implementation': 'bodyweight',
    'targets': {'reps': reps(8)},
    'prefill': ['reps'],
  };
  Json set(String slot) => {...effort(slot, slot), 'rpe': '8'};
  return {
    'id': 'minimalist-routine',
    'name': 'Minimalist Routine',
    'source':
        'r/bodyweightfitness, "The Minimalist Routine" (r/bodyweightfitness '
        'wiki).',
    'notes':
        'A quick, bare-minimum, balanced routine for people who just want to '
        'move more. Do 2–6 circuits of walking lunges, push-ups, rows and '
        'plank shoulder taps, one set of each per circuit, with little to no '
        'rest. Stop every set one or two reps short of failure; if you fail '
        'the last rep, plan one or two reps fewer next time. Any rep range '
        'works (the counts start from what you did last time), but be able '
        'to do at least three sets of 8–10 before making an exercise harder: '
        'push-ups towards diamond or pseudo-planche push-ups, rows towards '
        'pull-ups, lunges towards squats, cossack, shrimp or pistol squats '
        '(substitute the exercise). It can be done every day; for strength '
        'and muscle, three times a week with harder variations over time is '
        'better. Rows can be done under a table, on a broomstick across two '
        'chairs, with towels over a bar, rings, or a knotted sheet in a door. '
        'Keep push-up and row volume roughly equal, and take a break every '
        'few months.',
    'choices': [
      integerChoice(
        'circuits',
        'Circuits',
        minimum: 1,
        maximum: 6,
        defaultValue: 2,
        notes:
            'The source: 2–6, but at least one; results grow with volume. '
            'At six circuits, move to harder variations instead of more.',
      ),
    ],
    'workouts': {
      'circuit': {
        'name': 'Minimalist Routine',
        'slots': [
          move('lunges', 'walking-lunge'),
          move('push-ups', library('1551')),
          move('rows', library('1198')),
          move('shoulder-taps', library('1091')),
        ],
        'plan': repeat(
          'circuits',
          choice('circuits'),
          seq('circuit', [
            set('lunges'),
            set('push-ups'),
            set('rows'),
            set('shoulder-taps'),
          ]),
        ),
      },
    },
    'program': {
      'name': 'Minimalist Routine',
      'plan': {
        'id': 'routine',
        'type': 'group',
        'label': 'Circuit',
        'children': [workoutDay('circuit', 'circuit', 'Circuit')],
      },
    },
  };
}
