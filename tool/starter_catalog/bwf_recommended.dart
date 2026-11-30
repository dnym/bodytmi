import 'dsl.dart';

/// One exercise progression of the Recommended Routine: its variations in
/// order of difficulty (all done for repetitions) and the rep range climbed
/// on each before moving to the next.
typedef _Ladder = ({
  String id,
  String exercise,
  String name,
  String sv,
  List<String> variations,
  int low,
  int high,
});

const _ladders = <_Ladder>[
  (
    id: 'pull-up',
    exercise: 'pull-up-progression',
    name: 'Pull-up progression',
    sv: 'Chinsprogression',
    variations: [
      'scapular-pulls',
      'arch-hangs',
      'pull-up-negatives',
      'pull-ups',
    ],
    low: 5,
    high: 8,
  ),
  (
    id: 'squat',
    exercise: 'squat-progression',
    name: 'Squat progression',
    sv: 'Knäböjsprogression',
    variations: [
      'assisted-squat',
      'squat',
      'split-squat',
      'bulgarian-split-squat',
      'beginner-shrimp-squat',
      'intermediate-shrimp-squat',
      'advanced-shrimp-squat',
    ],
    low: 5,
    high: 8,
  ),
  (
    id: 'dip',
    exercise: 'dip-progression',
    name: 'Dip progression',
    sv: 'Dipsprogression',
    variations: ['negative-dips', 'parallel-bar-dips'],
    low: 5,
    high: 8,
  ),
  (
    id: 'hinge',
    exercise: 'hinge-progression',
    name: 'Hinge progression',
    sv: 'Höftfällningsprogression',
    variations: [
      'romanian-deadlift',
      'single-legged-deadlift',
      'banded-nordic-curl-negatives',
      'banded-nordic-curl',
      'nordic-curl',
    ],
    low: 5,
    high: 8,
  ),
  (
    id: 'row',
    exercise: 'row-progression',
    name: 'Row progression',
    sv: 'Roddprogression',
    variations: [
      'vertical-rows',
      'incline-rows',
      'horizontal-rows',
      'wide-rows',
    ],
    low: 5,
    high: 8,
  ),
  (
    id: 'push-up',
    exercise: 'push-up-progression',
    name: 'Push-up progression',
    sv: 'Armhävningsprogression',
    variations: [
      'vertical-push-up',
      'incline-push-up',
      'full-push-up',
      'diamond-push-up',
      'pseudo-planche-push-up',
    ],
    low: 5,
    high: 8,
  ),
];

final List<Json> bwfExercises = [
  for (final l in _ladders)
    exercise(
      l.exercise,
      l.name,
      l.sv,
      notes:
          'r/bodyweightfitness Recommended Routine: one variation at a time, '
          'from ${l.variations.first} to ${l.variations.last}.',
    ),
  exercise(
    'yuris-shoulder-band-warmup',
    "Yuri's shoulder band warm-up",
    'Yuris axeluppvärmning med band',
    notes:
        'A band warm-up for the shoulders; stick dislocates are a lesser '
        'substitute.',
  ),
  exercise(
    'gmb-wrist-prep',
    'GMB wrist prep',
    'GMB handledsförberedelse',
    notes: 'Wrist mobility drills on hands and knees.',
  ),
  exercise(
    'ring-ab-rollout',
    'Ring ab rollout',
    'Utrullning i ringar',
    notes:
        'Straight elbows, hollow body; higher rings are easier, raised feet '
        'harder.',
  ),
  exercise(
    'banded-pallof-press',
    'Banded Pallof press',
    'Pallof press med band',
    notes: 'Press the band straight out and pause with the arms extended.',
  ),
];

/// r/bodyweightfitness's Recommended Routine: warm-up, three pairs and a
/// core triplet, three times a week, each exercise climbing a ladder of
/// variations at 3x5 to 3x8.
Json bwfRecommended() {
  Json ladderSlot(_Ladder l) => {
    'id': l.id,
    'exercise': l.exercise,
    'implementation': 'bodyweight',
    'targets': {'reps': reps(l.low)},
    'categories': {
      'variation': {'values': l.variations, 'default': choice('${l.id}-start')},
    },
    'progression': presetRef(l.id),
  };
  Json coreSlot(String id, Object exercise) => {
    'id': id,
    'exercise': exercise,
    'implementation': 'bodyweight',
    'targets': {'reps': reps(8)},
    'progression': presetRef(id),
  };
  Json ladderPreset(String name, List<String>? variations, int low, int high) =>
      {
        'name': name,
        'ruleType': 'ordinal',
        'rule': {
          'metric': 'reps',
          'performance': {'direction': 'higher', 'mode': 'target'},
          'levels': [
            for (final v in variations ?? const [null])
              for (var n = low; n <= high; n++)
                {
                  'id': v == null ? 'reps-$n' : '$v-$n',
                  'targets': {'reps': reps(n)},
                  if (v != null) 'settings': {'variation': v},
                },
          ],
        },
      };
  Json warmUp(String id, Object exercise, Json target) => {
    'id': id,
    'exercise': exercise,
    'implementation': 'bodyweight',
    'targets': target,
  };
  Json set(String slot) => {...effort('$slot-set', slot), 'rpe': '9'};
  // A pair: a set of each, 90 s after each, three times.
  Json pair(String a, String b) => repeat(
    '$a-$b',
    3,
    seq('$a-$b-round', [set(a), rest('$a-rest', 90, max: 180), set(b)]),
    rest: 90,
    restMax: 180,
  );
  return {
    'id': 'bwf-recommended-routine',
    'name': 'Recommended Routine (bodyweight)',
    'source':
        'r/bodyweightfitness, "The Recommended Routine" and its exercise '
        'progression pages (r/bodyweightfitness wiki).',
    'notes':
        'A full-body bodyweight routine for strength and muscle, three times '
        'a week with a rest day between. Warm up (5–10 minutes), then three '
        'pairs and a core triplet: a set of the first exercise, 90 seconds '
        'of rest, a set of the second, 90 seconds, three rounds (up to 3 '
        'minutes if your reps drop). Each exercise climbs a progression: '
        'pick a variation you can do for 3x5, add a rep per set each session '
        'until 3x8 (3x8–12 for the core), then move to the next variation '
        'at 3x5. Stop one rep short of failure (7-7-7, not 8-6-5). Tempo '
        '10X0: one second down, no pause, up as fast as you can. Some steps '
        'of the source are holds and are not in the ladders here: work up to '
        'three 60-second parallel-bar support holds before negative dips, and '
        'a 30-second plank before ring rollouts. After a ladder\'s last '
        'variation, add weight (weighted pull-ups, dips, rows or shrimp '
        'squats) or take an alternative path from the source. Add these to '
        'the warm-up as you progress: 10 arch hangs after reaching pull-up '
        'negatives, a 30-second support hold after negative dips, 10 reps '
        'of an easier squat variation after Bulgarian split squats and 10 of '
        'an easier hinge after banded Nordic curls. Single-leg variations '
        'are 5–8 reps each leg. With a barbell and rack, the source '
        'recommends barbell squats and deadlifts instead of the leg '
        'progressions once you have the basic movements. Rows cannot be '
        'replaced by pull-ups. Too much? Do 1–2 sets instead of 3.',
    'choices': [
      for (final l in _ladders)
        {
          'id': '${l.id}-start',
          'kind': 'setting',
          'label': '${l.name}: starting variation',
          'notes': 'The hardest you can do for 3 sets of 5 with good form.',
          'options': l.variations,
          'default': l.variations.first,
        },
    ],
    'workouts': {
      'routine': {
        'name': 'Recommended Routine',
        'slots': [
          warmUp('band-warm-up', 'yuris-shoulder-band-warmup', {
            'reps': reps(5),
          }),
          warmUp('sky-reaches', library('2528'), {'reps': reps(5)}),
          warmUp('wrist-prep', 'gmb-wrist-prep', {'reps': reps(10)}),
          {
            ...warmUp('deadbugs', library('178'), {'duration': seconds(30)}),
            'timing': {'metric': 'duration', 'confirmOnTarget': true},
          },
          for (final l in _ladders) ladderSlot(l),
          coreSlot('anti-extension', 'ring-ab-rollout'),
          coreSlot('anti-rotation', 'banded-pallof-press'),
          coreSlot('extension', library('1809')),
        ],
        'plan': seq('workout', [
          for (final id in ['band-warm-up', 'sky-reaches', 'wrist-prep'])
            effort('$id-warm-up', id, role: 'warmup'),
          effort('deadbugs-warm-up', 'deadbugs', role: 'warmup'),
          pair('pull-up', 'squat'),
          pair('dip', 'hinge'),
          pair('row', 'push-up'),
          repeat(
            'core',
            3,
            seq('core-round', [
              set('anti-extension'),
              rest('anti-extension-rest', 60),
              set('anti-rotation'),
              rest('anti-rotation-rest', 60),
              set('extension'),
            ]),
            rest: 60,
          ),
        ]),
      },
    },
    'program': {
      'name': 'Recommended Routine',
      'plan': {
        'id': 'week',
        'type': 'group',
        'label': 'Full body',
        'children': [workoutDay('routine', 'routine', 'Full body')],
      },
    },
    'presets': {
      for (final l in _ladders)
        l.id: ladderPreset(l.name, l.variations, l.low, l.high),
      'anti-extension': ladderPreset('Ring ab rollouts', null, 8, 12),
      'anti-rotation': ladderPreset('Banded Pallof press', null, 8, 12),
      'extension': ladderPreset('Reverse hyperextension', null, 8, 12),
    },
  };
}
