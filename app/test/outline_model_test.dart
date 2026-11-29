import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/outline_model.dart';
import 'package:bodytmi_app/src/workout_model.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> stored(Map<String, Object?> d) =>
    WorkoutDefinition.fromJson(d).toJson();

Map<String, Object?> example(String name) => stored(
  (jsonDecode(File('../examples/$name').readAsStringSync())
          as Map<String, Object?>)['definition']!
      as Map<String, Object?>,
);

void main() {
  test('every example workout round-trips through the outline', () {
    var count = 0;
    for (final f in Directory('../examples').listSync()) {
      if (!f.path.endsWith('.json')) continue;
      final json = jsonDecode(File(f.path).readAsStringSync());
      final def = json is Map ? json['definition'] : null;
      if (def is! Map || def['slots'] == null || def['plan'] == null) continue;
      Map<String, Object?> canonical;
      try {
        canonical = stored(def.cast<String, Object?>());
      } on BodyTmiException {
        continue; // Not a workout definition (a program, …).
      }
      final outline = Outline.fromDefinition(canonical);
      expect(stored(outline.definition()), canonical, reason: f.path);
      count++;
    }
    expect(count, greaterThan(20));
  });

  test('add, wrap, unwrap, move and remove keep the workout valid', () {
    final o = Outline.fromDefinition(example('upper-a.json'));
    // Root is a sequence of [repeat heavy, effort light].
    o.insertAfter([1], Templates.rest(o));
    o.insertAfter([2], Templates.set(o, 'bench-light'));
    expect(Outline.children(o.plan).length, 4);
    stored(o.definition());

    // Inside a repeat: its child becomes a sequence of both.
    o.addInside([0], Templates.set(o, 'bench-heavy', role: 'backoff'));
    final heavy = o.node([0]);
    expect((heavy['child']! as Map)['type'], 'sequence');
    stored(o.definition());

    o.wrap([1], 'window');
    expect(o.node([1])['type'], 'window');
    o.unwrap([1]);
    expect(o.node([1])['type'], 'effort');

    o.move([3], -1);
    expect(o.node([2])['type'], 'effort');
    expect(o.canMove([0], -1), isFalse);

    // Removing the repeat's sequence child removes what holds it.
    o.remove([0, 0, 1]);
    stored(o.definition());
    expect(o.canRemove(const []), isFalse);
    o.remove([0]);
    expect(Outline.children(o.plan).length, 3);
    stored(o.definition());
  });

  test('a single-node plan grows into a sequence', () {
    final o = Outline.fromDefinition(example('unilateral-row.json'));
    expect(o.plan['type'], 'repeat');
    o.insertAfter(const [], Templates.rest(o));
    expect(o.plan['type'], 'sequence');
    expect(Outline.children(o.plan).length, 2);
    stored(o.definition());
  });

  test('every template is a valid workout part', () {
    final o = Outline.fromDefinition(example('upper-a.json'));
    o.slots.add(
      ExerciseDraft(
        slotId: 'plank',
        exercise: 'plank',
        implementation: 'standard',
        targets: {
          'duration': {'value': '45', 'unit': 's'},
        },
      ),
    );
    for (final add in <Node Function()>[
      () => Templates.sets(o, 'bench-heavy'),
      () => Templates.dropSet(o, 'bench-heavy'),
      () => Templates.cluster(o, 'bench-light'),
      () => Templates.restPause(o, 'bench-light'),
      () => Templates.emom(o, 'plank'),
      () => Templates.superset(o, ['bench-light', 'plank']),
      () => Templates.amrap(
        o,
        ExerciseDraft(
          slotId: 'burpee',
          exercise: 'burpee',
          implementation: 'standard',
          targets: {
            'reps': {'value': '10', 'unit': 'rep'},
          },
        ),
      ),
    ]) {
      o.insertAfter([Outline.children(o.plan).length - 1], add());
      stored(o.definition());
    }
    final drops = Outline.children(o.node([3]));
    expect(drops.map((n) => n['role']), ['work', 'drop', 'drop']);
    expect((drops[1]['targets']! as Map)['mass'], {
      'value': '48',
      'unit': 'kg',
    });
    expect(o.amraps, hasLength(1));
    // Removing the placement drops its AMRAP block too.
    o.remove([Outline.children(o.plan).length - 1]);
    expect(o.amraps, isEmpty);
    stored(o.definition());
  });

  test('renaming a slot moves its efforts along', () {
    final o = Outline.fromDefinition(example('upper-a.json'));
    o.slots.first.slotId = 'bench-main';
    o.renameSlot('bench-heavy', 'bench-main');
    expect(o.usedSlots, {'bench-main', 'bench-light'});
    stored(o.definition());
  });

  test('variants: branches open as children; vary by and keep a branch', () {
    final def = example('set-scheme-practice.json');
    final o = Outline.fromDefinition(def);
    final variant = o.node([0]);
    expect(variant['type'], 'variant');
    expect(Outline.branchValues(variant), ['doubles', 'singles', 'triples']);
    // The doubles branch's set is reachable and editable.
    final (v, value) = o.branchOf([0, 0])!;
    expect(v['lever'], 'scheme');
    expect(value, 'doubles');
    expect(o.node([0, 0, 0])['type'], 'effort');
    o.replace(
      [0, 0],
      {
        ...o.node([0, 0]),
        'count': 7,
      },
    );
    expect(
      ((stored(o.definition())['plan']! as Map)['children'] as List).first,
      containsPair(
        'branches',
        containsPair('doubles', containsPair('count', 7)),
      ),
    );
    // A set added after a branch's repeat makes that branch a sequence.
    o.insertAfter([0, 1], Templates.rest(o));
    expect(o.node([0, 1])['type'], 'sequence');
    stored(o.definition());

    // Keep one branch: the variant becomes that structure.
    o.keepBranch([0], 'triples');
    expect(o.node([0])['type'], 'repeat');
    stored(o.definition());

    // Vary it again: three copies with their own identifiers.
    o.varyBy([0], 'squat', 'scheme', ['triples', 'doubles', 'singles']);
    final again = o.node([0]);
    expect(again['type'], 'variant');
    final ids = o.rows().map((r) => r.$2['id']).toList();
    expect(ids.toSet().length, ids.length);
    stored(o.definition());
    expect(o.usedSlots, {'squat'});
  });
}
