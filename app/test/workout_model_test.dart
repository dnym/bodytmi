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

  test('structures the editor cannot write back are refused', () {
    // Drop sets (bouts), clusters and rest-pause.
    expect(
      () => decodeWorkout(example('structures-practice.json')),
      throwsA(isA<NotEditable>()),
    );
    for (final name in [
      'amrap-block-workout.json',
      'unilateral-row.json',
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
}
