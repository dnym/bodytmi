import 'dsl.dart';

/// One exercise of a split day: library ID, kind (barbell, dumbbell or
/// machine for the weight step), equipment, set-count choice and rep range.
typedef Lift = ({
  String id,
  String name,
  String library,
  String kind,
  String? equipment,
  Object sets,
  int low,
  int high,
  bool added,
});

Lift lift(
  String id,
  String name,
  String libraryId,
  String kind,
  Object sets,
  int low,
  int high, {
  String? equipment,
  bool added = false,
}) => (
  id: id,
  name: name,
  library: libraryId,
  kind: kind,
  equipment:
      equipment ??
      switch (kind) {
        'barbell' => 'barbell',
        'dumbbell' => 'dumbbell',
        _ => null,
      },
  sets: sets,
  low: low,
  high: high,
  added: added,
);

/// Shared shape of rep-range split routines: each lift is a number of
/// straight sets in a rep range, progressed by double progression (add reps
/// up to the top of the range on every set, then add weight and start again
/// at the bottom), and its starting weight is a choice.
({Json workout, List<Json> choices, Map<String, Json> presets}) rangeDay(
  String key,
  String name,
  List<Lift> lifts, {
  String? rpe,
  int? restSeconds,
  int? restMax,
  List<Json> leadingSlots = const [],
  List<Json> leadingPlan = const [],
}) {
  final choices = <Json>[];
  final presets = <String, Json>{};
  final slots = <Json>[...leadingSlots];
  final plan = <Json>[...leadingPlan];
  for (final l in lifts) {
    final start = '$key-${l.id}';
    choices.add(
      l.added
          ? quantityChoice(
              start,
              '${l.name} added weight',
              defaultValue: q(0, 'kg'),
              notes: 'Weight added to your body weight.',
            )
          : quantityChoice(start, '${l.name} starting weight'),
    );
    final preset = 'reps-${l.low}-${l.high}-${l.kind}';
    presets[preset] = {
      'name': '${l.low}–${l.high} reps, then add weight',
      'ruleType': 'double',
      'rule': {
        'objective': 'reps',
        'lever': 'load',
        'lower': reps(l.low),
        'upper': reps(l.high),
        'objectiveStep': reps(1),
        'leverStep': choice('${l.kind}-step'),
        'deload': false,
      },
    };
    slots.add({
      'id': l.id,
      'exercise': l.library.startsWith('own:')
          ? l.library.substring(4)
          : library(l.library),
      'implementation': l.kind,
      'equipment': ?(l.equipment == '' ? null : l.equipment),
      'targets': {'load': choice(start), 'reps': reps(l.low)},
      'progression': presetRef(preset),
    });
    if (restSeconds != null && plan.isNotEmpty)
      plan.add(rest('${l.id}-before', restSeconds, max: restMax));
    plan.add(
      repeat(
        l.id,
        l.sets,
        {...effort('${l.id}-set', l.id), 'rpe': ?rpe},
        rest: restSeconds,
        restMax: restMax,
      ),
    );
  }
  return (
    workout: {'name': name, 'slots': slots, 'plan': seq('workout', plan)},
    choices: choices,
    presets: presets,
  );
}

List<Json> stepChoices(String source, {bool bodyweight = false}) => [
  for (final (kind, label, kg) in [
    ('barbell', 'barbell lifts', '2.5'),
    ('dumbbell', 'dumbbell lifts (per dumbbell)', '2'),
    ('machine', 'machine and cable lifts', '5'),
    if (bodyweight) ('bodyweight', 'weighted bodyweight lifts', '2.5'),
  ])
    quantityChoice(
      '$kind-step',
      'Weight added to $label',
      notes:
          '$source gives no fixed step; added once every set reaches the top '
          'of its rep range.',
      minimum: q('0.25', 'kg'),
      defaultValue: q(kg, 'kg'),
    ),
];

/// Brandon Campbell's PHUL: four days, two power and two hypertrophy, upper
/// and lower.
Json phul() {
  const main = {r'$choice': 'main-sets'};
  const small = {r'$choice': 'small-sets'};
  const press = {r'$choice': 'leg-press-sets'};
  final days = [
    rangeDay('upper-power', 'PHUL upper power', [
      lift('bench', 'Barbell bench press', '73', 'barbell', main, 3, 5),
      lift(
        'incline-db',
        'Incline dumbbell press',
        '537',
        'dumbbell',
        main,
        6,
        10,
      ),
      lift('row', 'Bent-over row', '1698', 'barbell', main, 3, 5),
      lift(
        'pulldown',
        'Lat pulldown',
        '723',
        'machine',
        main,
        6,
        10,
        equipment: 'lat-pulldown-machine',
      ),
      lift('ohp', 'Overhead press', '687', 'barbell', small, 5, 8),
      lift('curl', 'Barbell curl', '91', 'barbell', small, 6, 10),
      lift(
        'skullcrusher',
        'Skullcrusher',
        '246',
        'barbell',
        small,
        6,
        10,
        equipment: '',
      ),
    ], rpe: '9'),
    rangeDay('lower-power', 'PHUL lower power', [
      lift('squat', 'Squat', '615', 'barbell', main, 3, 5),
      lift('deadlift', 'Deadlift', '184', 'barbell', main, 3, 5),
      lift(
        'leg-press',
        'Leg press',
        '371',
        'machine',
        press,
        10,
        15,
        equipment: 'leg-press-machine',
      ),
      lift('leg-curl', 'Leg curl', '364', 'machine', main, 6, 10),
      lift('calf', 'Standing calf raise', '622', 'machine', 4, 6, 10),
    ], rpe: '9'),
    rangeDay('upper-hypertrophy', 'PHUL upper hypertrophy', [
      lift(
        'incline-bench',
        'Incline barbell bench press',
        '538',
        'barbell',
        main,
        8,
        12,
      ),
      lift('flye', 'Flat dumbbell flye', '238', 'dumbbell', main, 8, 12),
      lift(
        'cable-row',
        'Seated cable row',
        '1117',
        'machine',
        main,
        8,
        12,
        equipment: 'cable-machine',
      ),
      lift('db-row', 'One-arm dumbbell row', '81', 'dumbbell', main, 8, 12),
      lift(
        'lateral-raise',
        'Dumbbell lateral raise',
        '348',
        'dumbbell',
        main,
        8,
        12,
      ),
      lift(
        'incline-curl',
        'Seated incline dumbbell curl',
        '204',
        'dumbbell',
        main,
        8,
        12,
      ),
      lift(
        'triceps',
        'Cable triceps extension',
        '659',
        'machine',
        main,
        8,
        12,
        equipment: 'cable-machine',
      ),
    ], rpe: '9'),
    rangeDay('lower-hypertrophy', 'PHUL lower hypertrophy', [
      lift('front-squat', 'Front squat', '257', 'barbell', main, 8, 12),
      lift('lunge', 'Barbell lunge', '46', 'barbell', main, 8, 12),
      lift('leg-extension', 'Leg extension', '369', 'machine', main, 10, 15),
      lift('leg-curl', 'Leg curl', '364', 'machine', main, 10, 15),
      lift('seated-calf', 'Seated calf raise', '590', 'machine', main, 8, 12),
      lift(
        'calf-press',
        'Calf press',
        '146',
        'machine',
        main,
        8,
        12,
        equipment: 'leg-press-machine',
      ),
    ], rpe: '9'),
  ];
  const keys = [
    'upper-power',
    'lower-power',
    'upper-hypertrophy',
    'lower-hypertrophy',
  ];
  return {
    'id': 'phul',
    'name': 'PHUL',
    'source':
        'Brandon Campbell, "Power Hypertrophy Upper Lower (P.H.U.L.) '
        'Workout", Muscle & Strength, 2013, updated 2021.',
    'notes':
        'A four-day upper/lower split for intermediates: two power days '
        '(heavy compound lifts, 3–5 reps) and two hypertrophy days (8–15 '
        'reps), so every muscle is trained twice a week. Suggested week: '
        'upper power, lower power, rest, upper hypertrophy, lower '
        'hypertrophy, rest, rest. Leave at least one rep in the tank on '
        'every set (RPE 9 at most): struggle on heavy sets, but never miss '
        'reps. Start with the lower set counts until you are used to the '
        'workload. The main compound lifts stay; other exercises may be '
        'swapped for similar ones. Abs can be trained at the end of a '
        'session or on off days. The source gives set and rep ranges but no '
        'progression rule: here each lift starts at the bottom of its rep '
        'range, adds reps until every set reaches the top, then adds weight '
        'and starts again at the bottom (double progression).',
    'choices': [
      integerChoice(
        'main-sets',
        'Sets per exercise (3–4)',
        minimum: 3,
        maximum: 4,
        defaultValue: 3,
        notes: 'The source: start with less volume until used to it.',
      ),
      integerChoice(
        'small-sets',
        'Sets of overhead press, curls and skullcrushers (2–3)',
        minimum: 2,
        maximum: 3,
        defaultValue: 2,
      ),
      integerChoice(
        'leg-press-sets',
        'Sets of leg press (3–5)',
        minimum: 3,
        maximum: 5,
        defaultValue: 3,
      ),
      ...stepChoices('PHUL'),
      for (final d in days) ...d.choices,
    ],
    'workouts': {
      for (var i = 0; i < keys.length; i++) keys[i]: days[i].workout,
    },
    'program': {
      'name': 'PHUL',
      'plan': {
        'id': 'week',
        'type': 'group',
        'label': 'Four-day split',
        'children': [
          workoutDay('upper-power', 'upper-power', 'Upper power'),
          workoutDay('lower-power', 'lower-power', 'Lower power'),
          workoutDay(
            'upper-hypertrophy',
            'upper-hypertrophy',
            'Upper hypertrophy',
          ),
          workoutDay(
            'lower-hypertrophy',
            'lower-hypertrophy',
            'Lower hypertrophy',
          ),
        ],
      },
    },
    'presets': {for (final d in days) ...d.presets},
  };
}
