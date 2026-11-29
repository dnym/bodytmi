import 'dart:convert';

import 'workout_model.dart';

typedef Node = Map<String, Object?>;

/// The advanced view of a workout: its plan as the tree it is (sequence,
/// repeat, effort, rest, time window, AMRAP placement, …), edited in place,
/// so nothing the app cannot show is lost. Slots are drafts like in the
/// simple view; AMRAP blocks keep their own round workout.
final class Outline {
  Outline({
    required this.id,
    required this.name,
    required this.slots,
    required this.plan,
    required this.amraps,
  });

  factory Outline.fromDefinition(Map<String, Object?> definition) => Outline(
    id: '${definition['id'] ?? ''}',
    name: '${definition['name'] ?? ''}',
    slots: [
      for (final s in (definition['slots'] as List?) ?? const [])
        exerciseFromJson((s as Map).cast<String, Object?>()),
    ],
    plan: _copy(definition['plan'])! as Node,
    amraps: [
      for (final a in (definition['amraps'] as List?) ?? const [])
        _copy(a)! as Node,
    ],
  );

  /// A new workout whose plan is one sequence with one effort on [slot].
  factory Outline.single(ExerciseDraft slot) => Outline(
    id: '',
    name: '',
    slots: [slot],
    plan: {
      'id': 'workout',
      'type': 'sequence',
      'children': [
        {'id': '${slot.slotId}-set', 'type': 'effort', 'slot': slot.slotId},
      ],
    },
    amraps: [],
  );

  String id;
  String name;
  final List<ExerciseDraft> slots;
  Node plan;
  final List<Node> amraps;

  Map<String, Object?> definition() => {
    'id': id,
    if (name.trim().isNotEmpty) 'name': name.trim(),
    'slots': [for (final s in slots) s.toJson()],
    'plan': _copy(plan),
    if (amraps.isNotEmpty) 'amraps': [for (final a in amraps) _copy(a)],
  };

  ExerciseDraft? slot(String id) =>
      slots.where((s) => s.slotId == id).firstOrNull;

  Node? amrap(String id) => amraps.where((a) => a['id'] == id).firstOrNull;

  // ---------------------------------------------------------------- ids

  /// Every identifier in use: plan nodes, slots and AMRAP blocks.
  Set<String> get takenIds {
    final ids = <String>{
      for (final s in slots) s.slotId,
      for (final a in amraps) '${a['id']}',
    };
    void walk(Node n) {
      ids.add('${n['id']}');
      for (final c in children(n)) {
        walk(c);
      }
    }

    walk(plan);
    return ids;
  }

  String fresh(String base) => freshId(base, takenIds, fallback: 'node');

  // ---------------------------------------------------------------- tree

  /// The child nodes of [n]: a sequence's children, a repeat's or time
  /// window's single child, a variant's branches (by value), none
  /// otherwise.
  static List<Node> children(Node n) => switch (n['type']) {
    'sequence' => [for (final c in n['children']! as List) c! as Node],
    'repeat' || 'window' => [n['child']! as Node],
    'variant' => [
      for (final v in branchValues(n)) (n['branches']! as Map)[v]! as Node,
    ],
    _ => const [],
  };

  /// A variant's branch values in order (the order the core keeps).
  static List<String> branchValues(Node variant) =>
      [for (final k in (variant['branches']! as Map).keys) '$k']..sort();

  /// For a node directly in a variant's branch: (variant, value).
  (Node, String)? branchOf(List<int> path) {
    if (path.isEmpty) return null;
    final parent = node(path.sublist(0, path.length - 1));
    if (parent['type'] != 'variant') return null;
    return (parent, branchValues(parent)[path.last]);
  }

  static bool isContainer(Node n) =>
      const {'sequence', 'repeat', 'window'}.contains(n['type']);

  Node node(List<int> path) {
    var n = plan;
    for (final i in path) {
      n = children(n)[i];
    }
    return n;
  }

  /// Every node in order with its path and depth (root first).
  List<(List<int>, Node)> rows() {
    final out = <(List<int>, Node)>[];
    void walk(Node n, List<int> path) {
      out.add((path, n));
      for (final (i, c) in children(n).indexed) {
        walk(c, [...path, i]);
      }
    }

    walk(plan, const []);
    return out;
  }

  void _set(List<int> path, Node value) {
    if (path.isEmpty) {
      plan = value;
      return;
    }
    final parent = node(path.sublist(0, path.length - 1));
    final i = path.last;
    if (parent['type'] == 'sequence') {
      (parent['children']! as List)[i] = value;
    } else if (parent['type'] == 'variant') {
      (parent['branches']! as Map)[branchValues(parent)[i]] = value;
    } else {
      parent['child'] = value;
    }
  }

  void replace(List<int> path, Node value) => _set(path, value);

  /// Puts [value] right after the node at [path]. A repeat's or window's
  /// child becomes a sequence of both; after the root, the root becomes
  /// (or grows) a sequence.
  void insertAfter(List<int> path, Node value) {
    if (path.isEmpty) {
      if (plan['type'] == 'sequence' && plan['bout'] != true) {
        (plan['children']! as List).add(value);
      } else {
        plan = {
          'id': fresh('workout'),
          'type': 'sequence',
          'children': [plan, value],
        };
      }
      return;
    }
    final parentPath = path.sublist(0, path.length - 1);
    final parent = node(parentPath);
    if (parent['type'] == 'sequence') {
      (parent['children']! as List).insert(path.last + 1, value);
    } else {
      _set(path, {
        'id': fresh('group'),
        'type': 'sequence',
        'children': [node(path), value],
      });
    }
  }

  /// Adds [value] as the last child of the container at [path].
  void addInside(List<int> path, Node value) {
    final n = node(path);
    if (n['type'] == 'sequence') {
      (n['children']! as List).add(value);
    } else if (n['type'] == 'repeat' || n['type'] == 'window') {
      final child = n['child']! as Node;
      if (child['type'] == 'sequence' && child['bout'] != true) {
        (child['children']! as List).add(value);
      } else {
        n['child'] = {
          'id': fresh('group'),
          'type': 'sequence',
          'children': [child, value],
        };
      }
    }
  }

  /// The node at [path] can be removed (never the whole plan).
  bool canRemove(List<int> path) {
    if (path.isEmpty) return false;
    var p = path;
    // Removing an only child removes its parent too, up to the root.
    while (p.isNotEmpty) {
      final parent = node(p.sublist(0, p.length - 1));
      if (parent['type'] == 'sequence' &&
          (parent['children']! as List).length > 1) {
        return true;
      }
      p = p.sublist(0, p.length - 1);
    }
    return false;
  }

  void remove(List<int> path) {
    if (!canRemove(path)) return;
    final removed = node(path);
    final parentPath = path.sublist(0, path.length - 1);
    final parent = node(parentPath);
    if (parent['type'] == 'sequence' &&
        (parent['children']! as List).length > 1) {
      (parent['children']! as List).removeAt(path.last);
    } else {
      remove(parentPath);
    }
    _dropUnplacedAmraps(removed);
  }

  /// AMRAP blocks whose placement went away with [removed].
  void _dropUnplacedAmraps(Node removed) {
    final gone = <String>{};
    void walk(Node n) {
      if (n['type'] == 'amrap') gone.add('${n['amrapId']}');
      children(n).forEach(walk);
    }

    walk(removed);
    final placed = {
      for (final (_, n) in rows())
        if (n['type'] == 'amrap') '${n['amrapId']}',
    };
    amraps.removeWhere(
      (a) => gone.contains(a['id']) && !placed.contains(a['id']),
    );
  }

  /// Siblings in a sequence can swap places.
  bool canMove(List<int> path, int delta) {
    if (path.isEmpty) return false;
    final parent = node(path.sublist(0, path.length - 1));
    if (parent['type'] != 'sequence') return false;
    final to = path.last + delta;
    return to >= 0 && to < (parent['children']! as List).length;
  }

  void move(List<int> path, int delta) {
    if (!canMove(path, delta)) return;
    final list = node(path.sublist(0, path.length - 1))['children']! as List;
    final item = list.removeAt(path.last);
    list.insert(path.last + delta, item);
  }

  /// Wraps the node at [path] in a new repeat, sequence or time window.
  void wrap(List<int> path, String type) {
    final n = node(path);
    _set(path, switch (type) {
      'repeat' => {
        'id': fresh('repeat'),
        'type': 'repeat',
        'count': 3,
        'restBetweenSeconds': 0,
        'child': n,
      },
      'window' => {
        'id': fresh('window'),
        'type': 'window',
        'durationSeconds': 60,
        'child': n,
      },
      _ => {
        'id': fresh('group'),
        'type': 'sequence',
        'children': [n],
      },
    });
  }

  /// A container can give its children to its place: a repeat or window
  /// always (one child), a sequence when it has one child or sits in a
  /// sequence.
  bool canUnwrap(List<int> path) {
    final n = node(path);
    if (n['type'] == 'repeat' || n['type'] == 'window') return true;
    if (n['type'] != 'sequence') return false;
    if ((n['children']! as List).length == 1) return true;
    if (path.isEmpty) return false;
    return node(path.sublist(0, path.length - 1))['type'] == 'sequence';
  }

  void unwrap(List<int> path) {
    if (!canUnwrap(path)) return;
    final n = node(path);
    final kids = children(n);
    if (kids.length == 1) {
      _set(path, kids.single);
      return;
    }
    final list = node(path.sublist(0, path.length - 1))['children']! as List;
    list
      ..removeAt(path.last)
      ..insertAll(path.last, kids);
  }

  // ---------------------------------------------------------------- slots

  Set<String> get usedSlots => {
    for (final (_, n) in rows()) ...[
      if (n['type'] == 'effort' || n['type'] == 'warmup') '${n['slot']}',
      // Variants keep their efforts in closed branches.
      if (n['type'] == 'variant') ..._variantSlots(n),
    ],
  };

  static Iterable<String> _variantSlots(Node n) sync* {
    yield '${n['slot']}';
    final text = jsonEncode(n['branches']);
    for (final m in RegExp(r'"slot":"([^"]+)"').allMatches(text)) {
      yield m[1]!;
    }
  }

  /// Points every effort on [from] at [to] (a slot's id changed).
  void renameSlot(String from, String to) {
    if (from == to) return;
    for (final (_, n) in rows()) {
      if ((n['type'] == 'effort' || n['type'] == 'variant') &&
          n['slot'] == from) {
        n['slot'] = to;
      }
    }
  }

  // ---------------------------------------------------------------- variants

  /// Makes the node at [path] vary by [lever] of [slot]: one branch per
  /// value, each a copy (with its own identifiers) to change separately.
  void varyBy(List<int> path, String slot, String lever, List<String> values) {
    final n = node(path);
    final taken = takenIds;
    String fresh(String base) {
      final id = freshId(base, taken, fallback: 'node');
      taken.add(id);
      return id;
    }

    Node copy(Node c, String value) {
      final out = _copy(c)! as Node;
      void rename(Node x) {
        x['id'] = fresh('${x['id']}-$value');
        // The branch decides this setting for the slot's sets.
        if (x['type'] == 'effort' && x['slot'] == slot) {
          final settings = (x['settings'] as Map?)?..remove(lever);
          if (settings != null && settings.isEmpty) x.remove('settings');
        }
        for (final k in children(x)) {
          rename(k);
        }
      }

      rename(out);
      return out;
    }

    _set(path, {
      'id': fresh('${n['id']}-by-$lever'),
      'type': 'variant',
      'slot': slot,
      'lever': lever,
      'branches': {for (final v in values) v: copy(n, v)},
    });
  }

  /// Replaces the variant at [path] by its branch for [value].
  void keepBranch(List<int> path, String value) {
    final n = node(path);
    if (n['type'] != 'variant') return;
    _set(path, (n['branches']! as Map)[value]! as Node);
  }
}

Object? _copy(Object? v) => v == null ? null : jsonDecode(jsonEncode(v));

// ---------------------------------------------------------------- templates

/// Ready-made structures for the advanced view's Add menu.
abstract final class Templates {
  static Node set(Outline o, String slot, {String role = 'work'}) => {
    'id': o.fresh('$slot-set'),
    'type': 'effort',
    'slot': slot,
    'role': role,
  };

  static Node sets(Outline o, String slot) => {
    'id': o.fresh('$slot-sets'),
    'type': 'repeat',
    'count': 3,
    'restBetweenSeconds': 120,
    'child': set(o, slot),
  };

  static Node rest(Outline o) => {
    'id': o.fresh('rest'),
    'type': 'rest',
    'durationSeconds': 120,
  };

  /// A top set and two drops at about 80 % and 60 % of the weight, no rest
  /// between, counted as one set.
  static Node dropSet(Outline o, String slot) {
    final targets = o.slot(slot)?.targets ?? const {};
    final key = targets.containsKey('mass')
        ? 'mass'
        : targets.containsKey('load')
        ? 'load'
        : null;
    Node drop(String factor) {
      final n = set(o, slot, role: 'drop');
      if (key != null) {
        n['targets'] = {key: _scaled(targets[key]!, factor)};
      }
      return n;
    }

    final top = set(o, slot);
    final seq = <String, Object?>{
      'id': o.fresh('$slot-drop-set'),
      'type': 'sequence',
      'bout': true,
      'children': <Object?>[top],
    };
    // Ids must be unique while the template is still detached.
    final first = drop('0.8');
    first['id'] = '${top['id']}-drop-1';
    final second = drop('0.6');
    second['id'] = '${top['id']}-drop-2';
    (seq['children']! as List).addAll([first, second]);
    return seq;
  }

  /// Four mini-sets with 20 s between, counted as one set.
  static Node cluster(Outline o, String slot) => {
    'id': o.fresh('$slot-cluster'),
    'type': 'repeat',
    'count': 4,
    'restBetweenSeconds': 20,
    'bout': true,
    'child': set(o, slot),
  };

  /// A set, then two as-many-as-possible mini-sets after 15 s each,
  /// counted as one set.
  static Node restPause(Outline o, String slot) {
    final reps = o.slot(slot)?.targets.containsKey('reps') ?? false;
    final base = '$slot-rest-pause';
    Node mini(int i) => {
      'id': '$base-$i',
      'type': 'effort',
      'slot': slot,
      'role': 'work',
      if (reps)
        'objectives': {
          'reps': {'mode': 'maxEffort', 'unit': 'rep'},
        },
    };
    Node pause(int i) => {
      'id': '$base-pause-$i',
      'type': 'rest',
      'durationSeconds': 15,
    };
    return {
      'id': o.fresh(base),
      'type': 'sequence',
      'bout': true,
      'children': [
        {'id': '$base-0', 'type': 'effort', 'slot': slot, 'role': 'work'},
        pause(1),
        mini(1),
        pause(2),
        mini(2),
      ],
    };
  }

  /// Every minute on the minute for 10 minutes.
  static Node emom(Outline o, String slot) {
    final id = o.fresh('$slot-emom');
    return {
      'id': id,
      'type': 'repeat',
      'count': 10,
      'restBetweenSeconds': 0,
      'child': {
        'id': '$id-minute',
        'type': 'window',
        'durationSeconds': 60,
        'child': {
          'id': '$id-set',
          'type': 'effort',
          'slot': slot,
          'role': 'work',
        },
      },
    };
  }

  /// Exercises one after another for three rounds, 90 s between rounds.
  static Node superset(Outline o, List<String> slots) {
    final id = o.fresh('superset');
    return {
      'id': id,
      'type': 'repeat',
      'count': 3,
      'restBetweenSeconds': 90,
      'child': {
        'id': '$id-round',
        'type': 'sequence',
        'children': [
          for (final s in slots)
            {'id': '$id-$s', 'type': 'effort', 'slot': s, 'role': 'work'},
        ],
      },
    };
  }

  /// An AMRAP block of [minutes] whose round does [round] (slots of its
  /// own), and its placement in the plan.
  static Node amrap(Outline o, ExerciseDraft round, {int minutes = 10}) {
    final id = o.fresh('amrap');
    o.amraps.add({
      'id': id,
      'durationMilliseconds': minutes * 60000,
      'maxRounds': 100,
      'maxOccurrences': 1000,
      'roundDefinition': Outline.single(round).definition()
        ..['id'] = '$id-round'
        ..['name'] = 'AMRAP round',
    });
    return {'id': o.fresh('$id-place'), 'type': 'amrap', 'amrapId': id};
  }
}

/// [q] times [factor], rounded to 0.5 in its entered unit.
QuantityJson _scaled(QuantityJson q, String factor) {
  final v = double.parse('${q['value']}') * double.parse(factor);
  final rounded = (v * 2).round() / 2;
  final text = rounded == rounded.roundToDouble()
      ? '${rounded.toInt()}'
      : '$rounded';
  return {'value': text, 'unit': q['unit']};
}
