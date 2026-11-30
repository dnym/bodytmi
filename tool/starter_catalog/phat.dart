import 'dsl.dart';
import 'phul.dart';

final List<Json> phatExercises = [
  exercise(
    'rack-chin',
    'Rack chin',
    'Rackchins',
    notes:
        'A bar set in a rack at about chest height, heels on a bench or box '
        'in front: pull the chest to the bar like a chin-up with the feet '
        'supported.',
  ),
  exercise(
    'donkey-calf-raise',
    'Donkey calf raise',
    'Åsnetåhävning',
    notes:
        'Hips bent about 90 degrees, torso supported, a machine or partner '
        'loading the hips: raise and lower the heels through the full range.',
  ),
];

/// Layne Norton's PHAT: two power days, then back/shoulders, lower body and
/// chest/arms hypertrophy days that open with speed work at 65–70% of the
/// power lift's 3–5 rep weight.
Json phat() {
  const powerRest = 180, powerMax = 360, hypRest = 60, hypMax = 120;
  // Speed work: six triples at a percentage of the heaviest weight the
  // matching power lift has been done with in this run.
  const speedSets = 6;
  ({List<Json> slots, List<Json> plan}) speed(
    String libraryId,
    String kind,
    String powerStart,
  ) => (
    slots: [
      {
        'id': 'speed',
        'exercise': library(libraryId),
        'implementation': kind,
        'equipment': kind,
        'targets': {'load': choice(powerStart), 'reps': reps(3)},
      },
    ],
    plan: [
      repeat(
        'speed',
        speedSets,
        effort('speed-set', 'speed'),
        rest: 60,
        restMax: 90,
      ),
      rest('speed-after', hypRest, max: hypMax),
    ],
  );
  final row = speed('1698', 'barbell', 'upper-power-row');
  final squat = speed('615', 'barbell', 'lower-power-squat');
  final press = speed('75', 'dumbbell', 'upper-power-press');
  final days = {
    'upper-power': rangeDay(
      'upper-power',
      'PHAT upper body power',
      [
        lift('row', 'Bent-over row', '1698', 'barbell', 3, 3, 5),
        lift(
          'pull-up',
          'Weighted pull-up',
          '475',
          'bodyweight',
          2,
          6,
          10,
          equipment: 'pull-up-bar',
          added: true,
        ),
        lift(
          'rack-chin',
          'Rack chin',
          'own:rack-chin',
          'bodyweight',
          2,
          6,
          10,
          equipment: '',
          added: true,
        ),
        lift('press', 'Flat dumbbell press', '75', 'dumbbell', 3, 3, 5),
        lift(
          'dip',
          'Weighted dip',
          '194',
          'bodyweight',
          2,
          6,
          10,
          equipment: 'dip-station',
          added: true,
        ),
        lift(
          'shoulder-press',
          'Seated dumbbell shoulder press',
          '1967',
          'dumbbell',
          3,
          6,
          10,
        ),
        lift(
          'curl',
          'Cambered (EZ) bar curl',
          '94',
          'barbell',
          3,
          6,
          10,
          equipment: '',
        ),
        lift(
          'skullcrusher',
          'Skull crusher',
          '246',
          'barbell',
          3,
          6,
          10,
          equipment: '',
        ),
      ],
      rpe: '8',
      restSeconds: powerRest,
      restMax: powerMax,
    ),
    'lower-power': rangeDay(
      'lower-power',
      'PHAT lower body power',
      [
        lift('squat', 'Squat', '615', 'barbell', 3, 3, 5),
        lift('hack-squat', 'Hack squat', '1414', 'machine', 2, 6, 10),
        lift('leg-extension', 'Leg extension', '369', 'machine', 2, 6, 10),
        lift(
          'stiff-leg-deadlift',
          'Stiff-legged deadlift',
          '627',
          'barbell',
          3,
          5,
          8,
        ),
        lift(
          'leg-curl',
          'Lying leg curl (or glute-ham raise)',
          '365',
          'machine',
          2,
          6,
          10,
        ),
        lift(
          'standing-calf',
          'Standing calf raise',
          '622',
          'machine',
          3,
          6,
          10,
        ),
        lift('seated-calf', 'Seated calf raise', '590', 'machine', 2, 6, 10),
      ],
      rpe: '8',
      restSeconds: powerRest,
      restMax: powerMax,
    ),
    'back-shoulders': rangeDay(
      'back-shoulders',
      'PHAT back and shoulders hypertrophy',
      [
        lift(
          'rack-chin',
          'Rack chin',
          'own:rack-chin',
          'bodyweight',
          3,
          8,
          12,
          equipment: '',
          added: true,
        ),
        lift(
          'cable-row',
          'Seated cable row',
          '1117',
          'machine',
          3,
          8,
          12,
          equipment: 'cable-machine',
        ),
        lift(
          'incline-row',
          'Chest-supported dumbbell row (or shrug)',
          '310',
          'dumbbell',
          2,
          12,
          15,
        ),
        lift(
          'pulldown',
          'Close-grip pulldown',
          '158',
          'machine',
          2,
          15,
          20,
          equipment: 'lat-pulldown-machine',
        ),
        lift(
          'shoulder-press',
          'Seated dumbbell press',
          '1967',
          'dumbbell',
          3,
          8,
          12,
        ),
        lift(
          'upright-row',
          'Upright row',
          '693',
          'barbell',
          2,
          12,
          15,
          equipment: '',
        ),
        lift(
          'lateral-raise',
          'Side lateral raise',
          '348',
          'dumbbell',
          3,
          12,
          20,
        ),
      ],
      rpe: '8',
      restSeconds: hypRest,
      restMax: hypMax,
      leadingSlots: row.slots,
      leadingPlan: row.plan,
    ),
    'lower-hypertrophy': rangeDay(
      'lower-hypertrophy',
      'PHAT lower body hypertrophy',
      [
        lift('hack-squat', 'Hack squat', '1414', 'machine', 3, 8, 12),
        lift(
          'leg-press',
          'Leg press',
          '371',
          'machine',
          2,
          12,
          15,
          equipment: 'leg-press-machine',
        ),
        lift('leg-extension', 'Leg extension', '369', 'machine', 3, 15, 20),
        lift(
          'romanian-deadlift',
          'Romanian deadlift',
          '1700',
          'barbell',
          3,
          8,
          12,
        ),
        lift('lying-leg-curl', 'Lying leg curl', '365', 'machine', 2, 12, 15),
        lift('seated-leg-curl', 'Seated leg curl', '366', 'machine', 2, 15, 20),
        lift(
          'donkey-calf',
          'Donkey calf raise',
          'own:donkey-calf-raise',
          'machine',
          4,
          10,
          15,
        ),
        lift('seated-calf', 'Seated calf raise', '590', 'machine', 3, 15, 20),
      ],
      rpe: '8',
      restSeconds: hypRest,
      restMax: hypMax,
      leadingSlots: squat.slots,
      leadingPlan: squat.plan,
    ),
    'chest-arms': rangeDay(
      'chest-arms',
      'PHAT chest and arms hypertrophy',
      [
        lift(
          'incline-press',
          'Incline dumbbell press',
          '537',
          'dumbbell',
          3,
          8,
          12,
        ),
        lift(
          'chest-press',
          'Hammer Strength chest press',
          '379',
          'machine',
          3,
          12,
          15,
        ),
        lift(
          'cable-flye',
          'Incline cable flye',
          '1690',
          'machine',
          2,
          15,
          20,
          equipment: 'cable-machine',
        ),
        lift(
          'preacher-curl',
          'Cambered (EZ) bar preacher curl',
          '465',
          'barbell',
          3,
          8,
          12,
          equipment: '',
        ),
        lift(
          'concentration-curl',
          'Dumbbell concentration curl',
          '202',
          'dumbbell',
          2,
          12,
          15,
        ),
        lift('spider-curl', 'Spider curl', '1465', 'dumbbell', 2, 15, 20),
        lift(
          'triceps-extension',
          'Seated cambered (EZ) bar triceps extension',
          '1519',
          'barbell',
          3,
          8,
          12,
          equipment: '',
        ),
        lift(
          'pressdown',
          'Rope cable pressdown',
          '1900',
          'machine',
          2,
          12,
          15,
          equipment: 'cable-machine',
        ),
        lift(
          'kickback',
          'Cable kickback',
          '1509',
          'machine',
          2,
          15,
          20,
          equipment: 'cable-machine',
        ),
      ],
      rpe: '8',
      restSeconds: hypRest,
      restMax: hypMax,
      leadingSlots: press.slots,
      leadingPlan: press.plan,
    ),
  };
  // The graph: per power lift, its heaviest load in this run times the
  // speed percentage, rounded down to the lift's weight step.
  List<Json> speedNodes(
    String id,
    String workout,
    String slot,
    String step,
  ) => [
    {'id': '$id-max', 'kind': 'source', 'unit': 'kg', 'sourceId': '$id-max'},
    {
      'id': '$id-percent',
      'kind': 'scale',
      'unit': 'kg',
      'input': '$id-max',
      'factor': choice('speed-percent'),
    },
    {
      'id': '$id-speed',
      'kind': 'round',
      'unit': 'kg',
      'input': '$id-percent',
      'rounding': 'atMost',
      'scale': {
        'id': '$id-loads',
        'unit': {r'$unit': step},
        'range': {
          'start': '0',
          'step': {r'$value': step},
          'count': 1000,
        },
      },
    },
  ];
  Json history(String workout, String slot) => {
    'kind': 'history',
    'metric': 'load',
    'direction': 'highest',
    'templateId': {r'$workoutId': workout},
    'slotId': slot,
  };
  Json plan(String workout, String node) => {
    'id': workout,
    'templateId': {r'$workoutId': workout},
    'revision': {r'$workoutRevision': workout},
    'bindings': [
      for (var i = 0; i < speedSets; i++)
        {
          'occurrenceId': 'workout/speed[$i]/speed-set',
          'metric': 'load',
          'nodeId': node,
        },
    ],
  };
  Json speedDay(String key, String label) => {
    ...workoutDay(key, key, label),
    'derivedPlan': {
      'graphId': {r'$graphId': 'speed'},
      'graphRevision': {r'$graphRevision': 'speed'},
      'planId': key,
    },
  };
  return {
    'id': 'phat',
    'name': 'PHAT',
    'source':
        'Layne Norton, "PHAT: Power Hypertrophy Adaptive Training", in '
        '"Layne Norton Training Series + Full Power/Hypertrophy Routine", '
        'Simply Shredded.',
    'notes':
        'Five days a week, every muscle twice: upper and lower body power '
        'days (3–5 reps, heavy, rest as long as you need, up to 5–6 minutes), '
        'a rest day, then back/shoulders, lower body and chest/arms '
        'hypertrophy days (8–20 reps, 1–2 minutes of rest), then rest. Each '
        'hypertrophy day opens with speed work: six triples of the matching '
        'power lift at 65–70% of the weight you use for it on the power '
        'day, moved as fast as possible, resting no more than 90 seconds; '
        'too heavy if it does not move explosively. Here that weight is the '
        'heaviest you have logged for the power lift in this run, so do the '
        'power days first. Stop sets 1–2 reps short of failure (no failure '
        'for the first 3–6 weeks; later, failure only on the last set or two '
        'of an exercise). This volume is for lifters already used to '
        'frequent training: drop an assistance exercise a day to start. '
        'Rotate the power exercises every 2–3 weeks (substitute them); when '
        'progress stalls, change exercises and work on weak points. Deload '
        'when needed, typically every 6–12 weeks, for 1–3 weeks at 60–70% of '
        'normal weights. The source gives set and rep ranges but no '
        'progression rule: here each lift starts at the bottom of its rep '
        'range, adds reps until every set reaches the top, then adds weight '
        'and starts again at the bottom (double progression).',
    'choices': [
      {
        'id': 'speed-percent',
        'kind': 'number',
        'label': 'Speed work, fraction of the power-day weight',
        'notes': 'The source: 65–70% (0.65–0.70).',
        'minimum': '0.65',
        'maximum': '0.70',
        'default': '0.65',
      },
      ...stepChoices('PHAT', bodyweight: true),
      for (final d in days.values) ...d.choices,
    ],
    'workouts': {for (final e in days.entries) e.key: e.value.workout},
    'graphs': {
      'speed': {
        'name': 'PHAT speed work',
        'nodes': [
          ...speedNodes('row', 'upper-power', 'row', 'barbell-step'),
          ...speedNodes('squat', 'lower-power', 'squat', 'barbell-step'),
          ...speedNodes('press', 'upper-power', 'press', 'dumbbell-step'),
        ],
        'bindings': {
          'row-max': history('upper-power', 'row'),
          'squat-max': history('lower-power', 'squat'),
          'press-max': history('upper-power', 'press'),
        },
        'plans': [
          plan('back-shoulders', 'row-speed'),
          plan('lower-hypertrophy', 'squat-speed'),
          plan('chest-arms', 'press-speed'),
        ],
      },
    },
    'program': {
      'name': 'PHAT',
      'plan': {
        'id': 'week',
        'type': 'group',
        'label': 'Five-day split',
        'children': [
          workoutDay('upper-power', 'upper-power', 'Upper body power'),
          workoutDay('lower-power', 'lower-power', 'Lower body power'),
          speedDay('back-shoulders', 'Back and shoulders hypertrophy'),
          speedDay('lower-hypertrophy', 'Lower body hypertrophy'),
          speedDay('chest-arms', 'Chest and arms hypertrophy'),
        ],
      },
    },
    'presets': {for (final d in days.values) ...d.presets},
  };
}
