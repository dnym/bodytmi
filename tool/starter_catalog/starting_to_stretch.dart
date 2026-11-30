import 'dsl.dart';

typedef _Stretch = ({String id, Object exercise, bool sided});

const _upper = <_Stretch>[
  (id: 'shoulder-backbend', exercise: 'shoulder-backbend', sided: false),
  (id: 'spine-backbend', exercise: 'spine-backbend', sided: false),
  (id: 'rear-hand-clasp', exercise: 'rear-hand-clasp', sided: true),
  (id: 'lying-cross', exercise: 'lying-cross', sided: true),
  (id: 'wrist-biceps', exercise: 'wrist-biceps-stretch', sided: true),
];

final _lower = <_Stretch>[
  (id: 'one-leg-pike', exercise: 'one-leg-pike', sided: true),
  (id: 'kneeling-lunge', exercise: 'kneeling-lunge-stretch', sided: true),
  (id: 'pancake', exercise: 'seated-pancake', sided: false),
  (id: 'butterfly', exercise: library('1843'), sided: false),
  (id: 'calf', exercise: library('1239'), sided: true),
];

/// The stretches the exercise library does not have, in the source's words
/// shortened.
final List<Json> stretchExercises = [
  exercise(
    'shoulder-backbend',
    'Shoulder backbend',
    'Axelbakåtböjning',
    notes:
        'Stand with a straight body line and tensed glutes, raise the arms '
        'overhead and move them backwards without losing the line.',
  ),
  exercise(
    'spine-backbend',
    'Spine backbend',
    'Bröstryggsbakåtböjning',
    notes:
        'Hands (or fingertips) on the shoulder blades, glutes tensed; lean '
        'back without arching the lower back. Knees may bend a little.',
  ),
  exercise(
    'rear-hand-clasp',
    'Rear hand clasp',
    'Handgrepp bakom ryggen',
    notes:
        'Hold a towel or band with one hand overhead and the other behind '
        'the back; the upper arm gently pulls the lower one upwards.',
  ),
  exercise(
    'lying-cross',
    'Lying cross',
    'Liggande kors',
    notes:
        'From all fours, thread one arm under the other until the shoulder '
        'touches the floor; to go deeper, lie down and reach the free arm '
        'forward.',
  ),
  exercise(
    'wrist-biceps-stretch',
    'Wrist-biceps stretch',
    'Handleds- och bicepsstretch',
    notes:
        'Palm on a wall beside you, fingers pointing back; straighten the '
        'arm and turn the upper body away.',
  ),
  exercise(
    'one-leg-pike',
    'One-leg pike',
    'Enbenspik',
    notes:
        'One foot on a chair, lean forward with a straight back. Once you '
        'reach your toes with a straight back, do it standing.',
  ),
  exercise(
    'kneeling-lunge-stretch',
    'Kneeling lunge stretch',
    'Knästående utfallssträckning',
    notes:
        'One foot forward, back knee down; extend slowly with a straight '
        'back, hands for balance.',
  ),
  exercise(
    'seated-pancake',
    'Pancake stretch',
    'Pannkaka',
    notes:
        'Sit with a straight back, legs wide to the sides, and lean '
        'forward.',
  ),
];

/// r/flexibility's Starting To Stretch: ten stretches, each eased into with
/// gentle bounces and held for 10, 20 and 30 seconds.
Json startingToStretch() {
  // Ten bounces, hold 10 s, ten bounces, hold 20 s, ten bounces, hold 30 s.
  List<Json> protocol(String id, [String? side]) {
    final at = side == null ? id : '$id-$side';
    return [
      for (final hold in [10, 20, 30]) ...[
        effort('$at-bounce-$hold', '$id-bounce', side: side),
        effort(
          '$at-hold-$hold',
          '$id-hold',
          side: side,
          targets: hold == 10 ? null : {'duration': seconds(hold)},
        ),
      ],
    ];
  }

  List<Json> slots(List<_Stretch> stretches) => [
    for (final s in stretches) ...[
      {
        'id': '${s.id}-bounce',
        'exercise': s.exercise,
        'implementation': 'bounces',
        'targets': {'reps': reps(10)},
      },
      {
        'id': '${s.id}-hold',
        'exercise': s.exercise,
        'implementation': 'hold',
        'targets': {'duration': seconds(10)},
        'timing': {'metric': 'duration', 'confirmOnTarget': true},
      },
    ],
  ];
  List<Json> plan(List<_Stretch> stretches) => [
    for (final s in stretches)
      seq(s.id, [
        if (s.sided) ...[
          ...protocol(s.id, 'left'),
          ...protocol(s.id, 'right'),
        ] else
          ...protocol(s.id),
      ]),
  ];
  Json workout(String name, List<_Stretch> stretches) => {
    'name': name,
    'slots': slots(stretches),
    'plan': seq('workout', plan(stretches)),
  };
  return {
    'id': 'starting-to-stretch',
    'name': 'Starting To Stretch',
    'source':
        'r/flexibility, "Starting To Stretch" (r/flexibility wiki, '
        'announced on r/Fitness by u/tykato).',
    'notes':
        'A full-body flexibility routine for inflexible beginners: shoulders, '
        'thoracic spine, hips, hamstrings, wrists and calves, about 30 '
        'minutes. Do it two or three times a week, after a workout or on '
        'rest days, not before training. Every stretch follows the same '
        'protocol: ten small, gentle bounces into the stretch, hold 10 '
        'seconds, ten bounces, hold 20 seconds, ten bounces, hold 30 seconds, '
        'going a little deeper after each round of bounces. One-sided '
        'stretches are done on both sides. Breathe. Short of time? Do the '
        'upper-body and lower-body halves (separate workouts here) on '
        'alternate days instead of the whole routine. Replace any stretch you '
        'dislike: stretches you skip do nothing for you.',
    'workouts': {
      'full': {
        'name': 'Starting To Stretch',
        'slots': [...slots(_upper), ...slots(_lower)],
        'plan': seq('workout', [...plan(_upper), ...plan(_lower)]),
      },
      'upper': workout('Starting To Stretch: upper body', _upper),
      'lower': workout('Starting To Stretch: lower body', _lower),
    },
    'program': {
      'name': 'Starting To Stretch',
      'plan': {
        'id': 'routine',
        'type': 'group',
        'label': 'Full body',
        'children': [workoutDay('full', 'full', 'Full body')],
      },
    },
  };
}
