import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/workout_model.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// A definition as `store revision` returns it (canonical form).
Map<String, Object?> stored(Map<String, Object?> definition) =>
    WorkoutDefinition.fromJson(definition).toJson();

Map<String, Object?> example(String name) {
  final json = jsonDecode(
    File('../examples/$name').readAsStringSync(),
  ) as Map<String, Object?>;
  return stored(json['definition']! as Map<String, Object?>);
}

QuantityJson q(String v, String unit) => {'value': v, 'unit': unit};

void main() {
  test('a straight-set workout decodes and re-encodes unchanged', () {
    final def = example('upper-a.json');
    final draft = decodeWorkout(def);
    expect(draft.blocks.length, 2);
    expect(draft.blocks.first.groups.single.count, 3);
    expect(draft.blocks.first.groups.single.restBetween, 120);
    expect(draft.blocks.last.groups.single.bare, isTrue);
    expect(stored(encodeWorkout(draft)), def);
  });

  test('effort targets and outcome rests round-trip', () {
    final draft = decodeWorkout(example('upper-a.json'));
    final g = draft.blocks.first.groups.single
      ..rpe = '8'
      ..restBetweenHard = 180
      ..restBetweenFailed = 240;
    final def = stored(encodeWorkout(draft));
    final again = decodeWorkout(def).blocks.first.groups.single;
    expect(again.rpe, '8');
    expect(again.restBetweenHard, 180);
    expect(again.restBetweenFailed, 240);
    expect(g.rpe, again.rpe);
    expect(stored(encodeWorkout(decodeWorkout(def))), def);
  });

  test('generated warm-ups round-trip as a set group', () {
    final def = stored({
      'id': 'bench',
      'name': 'Bench',
      'slots': [
        {
          'id': 'bench',
          'exercise': 'bench-press',
          'implementation': 'barbell',
          'targets': {'mass': q('100', 'kg'), 'reps': q('5', 'rep')},
        },
      ],
      'plan': {
        'id': 'workout',
        'type': 'sequence',
        'children': [
          {
            'id': 'bench-sets',
            'type': 'sequence',
            'children': [
              {
                'id': 'bench-warmup',
                'type': 'warmup',
                'slot': 'bench',
                'scheme': {
                  'mode': 'increment',
                  'start': q('20', 'kg'),
                  'step': q('20', 'kg'),
                  'reps': 5,
                  'repsDrop': 1,
                },
                'roundTo': q('2.5', 'kg'),
                'restSeconds': 60,
              },
              {
                'id': 'bench-warmup-rest',
                'type': 'rest',
                'durationSeconds': 120,
              },
              {
                'id': 'bench-work',
                'type': 'repeat',
                'count': 3,
                'restBetweenSeconds': 180,
                'child': {
                  'id': 'bench-work-set',
                  'type': 'effort',
                  'slot': 'bench',
                },
              },
            ],
          },
        ],
      },
    });
    final draft = decodeWorkout(def);
    final ramp = draft.blocks.single.groups.first;
    expect(draft.blocks.single.groups.length, 2);
    expect(ramp.ramp?['scheme'], isA<Map<String, Object?>>());
    expect(ramp.restBetween, 60);
    expect(stored(encodeWorkout(draft)), def);
  });

  test('a duplicated block gets its own slot and identifiers', () {
    final draft = decodeWorkout(example('upper-a.json'));
    final first = draft.blocks.first;
    final copy = duplicateBlock(first, draft.takenIds);
    draft.blocks.insert(1, copy);
    final def = stored(encodeWorkout(draft));
    final slots = [for (final s in def['slots']! as List) (s as Map)['id']];
    expect(slots.toSet().length, slots.length);
    expect(copy.exercises.single.slotId, isNot(first.exercises.single.slotId));
    expect(copy.groups.single.count, first.groups.single.count);
    expect(decodeWorkout(def).blocks.length, draft.blocks.length);
  });

  test('grid rows write back unchanged, and edits split groups', () {
    var checked = 0;
    for (final f in Directory('../examples').listSync()) {
      if (!f.path.endsWith('.json')) continue;
      final json = jsonDecode(File(f.path).readAsStringSync());
      if (json is! Map || json['definition'] is! Map) continue;
      final Map<String, Object?> def;
      final WorkoutDraft draft;
      try {
        def = stored((json['definition'] as Map).cast());
        draft = decodeWorkout(def);
      } on Object {
        continue;
      }
      for (final b in draft.blocks.where((b) => !b.superset)) {
        setRows(b, rowsOf(b));
      }
      expect(stored(encodeWorkout(draft)), def, reason: f.path);
      checked++;
    }
    expect(checked, greaterThan(5));

    // Five work sets; the fourth becomes a back-off at 90 % of the first.
    final draft = decodeWorkout(example('upper-a.json'));
    final b = draft.blocks.first;
    final rows = rowsOf(b);
    expect(rows.length, b.groups.single.count);
    rows.last
      ..role = 'backoff'
      ..relative = {
        'mass': {'of': 'firstWork', 'factor': '0.9', 'roundTo': q('2.5', 'kg')},
      };
    setRows(b, rows);
    expect(
      [for (final g in b.groups) '${g.role}×${g.count}'],
      ['work×${rows.length - 1}', 'backoff×1'],
    );
    final def = stored(encodeWorkout(draft));
    final again = decodeWorkout(def);
    expect(rowsOf(again.blocks.first).last.relative.keys, ['mass']);
    // The first group keeps its identifiers.
    expect(
      b.groups.first.id,
      decodeWorkout(example('upper-a.json')).blocks.first.groups.single.id,
    );
  });

  test('structures the editor cannot write back are refused', () {
    // Drop sets (bouts), clusters and rest-pause.
    expect(
      () => decodeWorkout(example('structures-practice.json')),
      throwsA(isA<NotEditable>()),
    );
    for (final name in [
      'amrap-block-workout.json',
      'categorical-practice.json',
      'emom-workout.json',
    ]) {
      expect(
        () => decodeWorkout(example(name)),
        throwsA(isA<NotEditable>()),
        reason: name,
      );
    }
  });

  test('a new workout: warm-ups, work, back-off, a superset and rests', () {
    final squat = ExerciseDraft(
      slotId: 'squat',
      exercise: 'squat',
      implementation: 'barbell-back-squat',
      equipment: 'barbell',
      targets: {'mass': q('100', 'kg'), 'reps': q('5', 'rep')},
      prefill: ['mass'],
      preset: (id: 'strength-3-5', revision: 1),
    );
    final draft = WorkoutDraft(
      id: 'legs',
      name: 'Legs',
      blocks: [
        BlockDraft.straight(
          id: '',
          exercise: squat,
          groups: [
            SetGroup(
              id: '',
              effortId: '',
              role: 'warmup',
              count: 2,
              restBetween: 60,
              restAfter: 90,
              targets: {'mass': q('60', 'kg')},
            ),
            SetGroup(id: '', effortId: '', count: 3, restBetween: 180),
            SetGroup(
              id: '',
              effortId: '',
              role: 'backoff',
              count: 1,
              targets: {'mass': q('80', 'kg'), 'reps': q('8', 'rep')},
            ),
          ],
        )..restAfter = 120,
        BlockDraft.superset(
          id: '',
          sequenceId: '',
          effortIds: [],
          rounds: 3,
          restBetween: 60,
          exercises: [
            ExerciseDraft(
              slotId: 'curl',
              exercise: 'curl',
              implementation: 'standard',
              targets: {'reps': q('12', 'rep'), 'mass': q('10', 'kg')},
            ),
            ExerciseDraft(
              slotId: 'plank',
              exercise: 'plank',
              implementation: 'standard',
              targets: {'duration': q('45', 's')},
            ),
          ],
        ),
      ],
    );
    final json = encodeWorkout(draft);
    final def = stored(json); // validates
    final plan = def['plan']! as Map;
    final kids = plan['children']! as List;
    expect(kids.length, 3); // squat sets, rest, superset
    expect((kids[1] as Map)['durationSeconds'], 120);
    final squatSets = (kids[0] as Map)['children']! as List;
    expect(squatSets.length, 4); // warm-ups, rest, work, back-off
    expect(((squatSets[0] as Map)['child'] as Map)['role'], 'warmup');
    // Re-decoding gives the same definition; ids are stable.
    final again = decodeWorkout(def);
    expect(stored(encodeWorkout(again)), def);
    final ids = WorkoutDefinition.fromJson(def).plan.nodes.map((n) => n.id);
    expect(ids.toSet().length, ids.length);
  });

  test('growing a bare single effort keeps identifiers unique', () {
    final draft = decodeWorkout(example('upper-a.json'));
    draft.blocks.last.groups.add(SetGroup(id: '', effortId: '', count: 2));
    final def = stored(encodeWorkout(draft));
    final ids = WorkoutDefinition.fromJson(def).plan.nodes.map((n) => n.id);
    expect(ids.toSet().length, ids.length);
    expect(stored(encodeWorkout(decodeWorkout(def))), def);
  });

  test('rule metrics tell which presets fit', () {
    expect(
      ruleMetrics({
        'objective': 'reps',
        'lever': 'mass',
        'leverStep': {'value': '2.5', 'unit': 'kg'},
      }),
      {'reps', 'mass'},
    );
  });

  test('an exercise keeps its own progression settings', () {
    final def = example('upper-a.json');
    ((def['slots']! as List).first as Map)['progression'] = {
      'preset': {'id': 'double-8-12', 'revision': 1},
      'step': {'value': '2.5', 'unit': 'kg'},
      'equipmentStep': true,
      'equipmentMaximum': true,
      'deload': 'after-3-drop-10',
    };
    final draft = decodeWorkout(def);
    final first = draft.blocks.first.exercises.first;
    expect(first.preset, (id: 'double-8-12', revision: 1));
    expect(first.progress['deload'], 'after-3-drop-10');
    expect(first.progress['equipmentStep'], isTrue);
    expect(first.copy().progress, first.progress);
    expect(stored(encodeWorkout(draft)), stored(def));
  });

  test('a single-block plan with each-side sets is editable', () {
    final def = example('unilateral-row.json');
    final draft = decodeWorkout(def);
    final g = draft.blocks.single.groups.single;
    expect(g.eachSide, isTrue);
    expect(g.count, 2);
    expect(draft.rootIsBlock, isTrue);
    expect(stored(encodeWorkout(draft)), def);
    // Adding a second exercise wraps the plan in a sequence.
    draft.blocks.add(
      BlockDraft.straight(
        id: '',
        exercise: ExerciseDraft(
          slotId: 'curl',
          exercise: 'curl',
          implementation: 'standard',
          targets: {'reps': q('10', 'rep')},
        ),
        groups: [SetGroup(id: '', effortId: '')],
      ),
    );
    final wrapped = stored(encodeWorkout(draft));
    expect((wrapped['plan']! as Map)['type'], 'sequence');
    expect(stored(encodeWorkout(decodeWorkout(wrapped))), wrapped);
  });

  test('rep ranges, max reps, each side and rest ranges round-trip', () {
    final row = ExerciseDraft(
      slotId: 'row',
      exercise: 'row',
      implementation: 'dumbbell',
      targets: {'mass': q('24', 'kg'), 'reps': q('10', 'rep')},
      extra: {'setupNote': 'Bench at 30°'},
    );
    final draft = WorkoutDraft(
      id: 'pull',
      name: 'Pull',
      blocks: [
        BlockDraft.straight(
            id: '',
            exercise: row,
            groups: [
              SetGroup(
                id: '',
                effortId: '',
                count: 3,
                restBetween: 90,
                restBetweenMax: 120,
                restAfter: 0,
                restAfterManual: true,
                eachSide: true,
                rightFirst: true,
                objectives: {
                  'reps': {
                    'mode': 'range',
                    'minimum': q('8', 'rep'),
                    'maximum': q('12', 'rep'),
                    'upperMeaning': 'progressionThreshold',
                  },
                },
              ),
              SetGroup(
                id: '',
                effortId: '',
                count: 1,
                objectives: {
                  'reps': {'mode': 'maxEffort', 'unit': 'rep'},
                },
              ),
            ],
          )
          ..restAfter = 120
          ..restAfterMax = 180,
        BlockDraft.superset(
          id: '',
          sequenceId: '',
          effortIds: [],
          exercises: [
            ExerciseDraft(
              slotId: 'curl',
              exercise: 'curl',
              implementation: 'standard',
              targets: {'reps': q('12', 'rep')},
            ),
            ExerciseDraft(
              slotId: 'plank',
              exercise: 'plank',
              implementation: 'standard',
              targets: {'duration': q('45', 's')},
              extra: {
                'timing': {
                  'metric': 'duration',
                  'preparationMilliseconds': 5000,
                },
              },
            ),
          ],
        )..restBetweenMax = 120,
      ],
    );
    final def = stored(encodeWorkout(draft)); // validates
    final children = (def['plan']! as Map)['children']! as List;
    final groups = (children.first as Map)['children']! as List;
    final sides = (((groups.first as Map)['child'] as Map)['children'] as List)
        .map((e) => (e as Map)['side'])
        .toList();
    expect(sides, ['right', 'left']);
    expect((groups.first as Map)['restBetweenMaxSeconds'], 120);
    expect((groups[1] as Map)['manual'], isTrue);
    expect((children[1] as Map)['maxDurationSeconds'], 180);
    expect((children[2] as Map)['restBetweenMaxSeconds'], 120);
    final again = decodeWorkout(def);
    final g = again.blocks.first.groups;
    expect(g.first.eachSide, isTrue);
    expect(g.first.rightFirst, isTrue);
    expect(g.first.restAfterManual, isTrue);
    expect((g.last.objectives['reps']! as Map)['mode'], 'maxEffort');
    expect(
      again.blocks.first.exercises.single.extra['setupNote'],
      'Bench at 30°',
    );
    expect(stored(encodeWorkout(again)), def);
  });

  test(
    'the rest before the next exercise can follow the rest between sets',
    () {
      ExerciseDraft ex(String id) => ExerciseDraft(
        slotId: id,
        exercise: id,
        implementation: 'barbell',
        targets: {'mass': q('100', 'kg'), 'reps': q('5', 'rep')},
      );
      final draft = WorkoutDraft(
        id: 'heavy',
        name: 'Heavy',
        blocks: [
          BlockDraft.straight(
            id: '',
            exercise: ex('deadlift'),
            groups: [SetGroup(id: '', effortId: '', restBetween: 240)],
          )..restAfterFollows = true,
          BlockDraft.straight(
            id: '',
            exercise: ex('squat'),
            groups: [SetGroup(id: '', effortId: '', restBetween: 180)],
          )..restAfterFollows = true,
        ],
      );
      Map rest(Map<String, Object?> def) =>
          ((def['plan']! as Map)['children']! as List)[1] as Map;
      var def = stored(encodeWorkout(draft));
      expect(rest(def)['durationSeconds'], 240);
      // Changing the sets' rest moves the rest after along.
      draft.blocks.first.groups.single.restBetween = 300;
      def = stored(encodeWorkout(draft));
      expect(rest(def)['durationSeconds'], 300);
      // Read back, it follows again; an own value does not.
      final again = decodeWorkout(def);
      expect(again.blocks.first.restAfterFollows, isTrue);
      again.blocks.first
        ..restAfterFollows = false
        ..restAfter = 60;
      def = stored(encodeWorkout(again));
      expect(rest(def)['durationSeconds'], 60);
      expect(decodeWorkout(def).blocks.first.restAfterFollows, isFalse);
    },
  );
}
