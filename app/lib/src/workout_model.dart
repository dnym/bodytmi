import 'package:bodytmi_core/bodytmi_core.dart';

/// The common shape of workout the app edits: a list of blocks, each either
/// one exercise done in groups of straight sets (warm-ups, work sets,
/// back-offs…) or a superset of exercises alternated for a number of
/// rounds, with optional rests between blocks.
///
/// [decodeWorkout] reads a published definition into this shape and
/// [encodeWorkout] writes it back. A definition is only editable when
/// encoding its decoded form gives back exactly the same definition, so the
/// editor can never drop a structure it does not understand (time windows,
/// AMRAP blocks, variants, sides, objectives, drop-set bouts…).

typedef QuantityJson = Map<String, Object?>; // {value, unit}

final class ExerciseDraft {
  ExerciseDraft({
    required this.slotId,
    required this.exercise,
    required this.implementation,
    this.equipment,
    Map<String, QuantityJson>? targets,
    List<String>? prefill,
    this.preset,
    Map<String, Object?>? extra,
  }) : targets = targets ?? {},
       prefill = prefill ?? [],
       extra = extra ?? {};

  String slotId;
  String exercise;
  String implementation;
  String? equipment;

  /// The slot's default (work) targets, metric → quantity.
  Map<String, QuantityJson> targets;
  List<String> prefill;

  /// Pinned progression preset, `{id, revision}`.
  ({String id, int revision})? preset;

  /// Slot fields the editor does not show (setup note, timing, convention
  /// …), kept as they are.
  Map<String, Object?> extra;

  ExerciseDraft copy() => ExerciseDraft(
    slotId: slotId,
    exercise: exercise,
    implementation: implementation,
    equipment: equipment,
    targets: {
      for (final e in targets.entries) e.key: {...e.value},
    },
    prefill: [...prefill],
    preset: preset,
    extra: {...extra},
  );

  Map<String, Object?> toJson() => {
    ...extra,
    'id': slotId,
    'exercise': exercise,
    'implementation': implementation,
    'equipment': ?equipment,
    'targets': {
      for (final e in targets.entries) e.key: {...e.value},
    },
    'prefill': [
      for (final p in prefill)
        if (targets.containsKey(p)) p,
    ],
    if (preset case final p?)
      'progression': {
        'preset': {'id': p.id, 'revision': p.revision},
      },
  };
}

/// Sets of one role done back to back: `count` efforts with `restBetween`
/// seconds between them, then `restAfter` seconds before the next group.
final class SetGroup {
  SetGroup({
    required this.id,
    required this.effortId,
    this.role = 'work',
    this.count = 3,
    this.restBetween = 120,
    this.restAfter = 0,
    this.restAfterId,
    Map<String, QuantityJson>? targets,
    this.bare = false,
  }) : targets = targets ?? {};

  String id; // the repeat node
  String effortId;
  String role;
  int count;
  int restBetween;
  int restAfter;
  String? restAfterId;

  /// Per-effort overrides of the exercise's targets; empty uses them as is.
  Map<String, QuantityJson> targets;

  /// Decoded from a bare effort (no repeat); kept bare while count is 1.
  bool bare;
}

final class BlockDraft {
  BlockDraft.straight({
    required this.id,
    required ExerciseDraft exercise,
    required this.groups,
    this.wrapped = false,
  }) : exercises = [exercise],
       superset = false,
       effortIds = [],
       rounds = 0,
       restBetween = 0,
       sequenceId = null;

  BlockDraft.superset({
    required this.id,
    required this.exercises,
    required this.effortIds,
    required this.sequenceId,
    this.rounds = 3,
    this.restBetween = 90,
  }) : superset = true,
       groups = [],
       wrapped = false;

  /// The block's node: the repeat (one group or superset) or the sequence
  /// holding several groups.
  String id;
  final bool superset;
  final List<ExerciseDraft> exercises;

  // Straight sets.
  final List<SetGroup> groups;

  /// A straight block decoded as a sequence of groups even with one group.
  bool wrapped;

  // Superset.
  final List<String> effortIds;
  String? sequenceId;
  int rounds;
  int restBetween;

  /// Rest before the next block, in seconds (0 = none).
  int restAfter = 0;
  String? restAfterId;
}

final class WorkoutDraft {
  WorkoutDraft({
    required this.id,
    required this.name,
    required this.blocks,
    this.planId = 'workout',
    List<String>? slotOrder,
  }) : slotOrder = slotOrder ?? [];

  String id;
  String name;
  String planId;
  final List<BlockDraft> blocks;

  /// Slot order of the published definition; new slots go after it.
  final List<String> slotOrder;

  Iterable<ExerciseDraft> get exercises => blocks.expand((b) => b.exercises);

  /// Every identifier in use (slots and plan nodes), for fresh ones.
  Set<String> get takenIds => {
    planId,
    for (final b in blocks) ...[
      b.id,
      ?b.sequenceId,
      ?b.restAfterId,
      ...b.effortIds,
      for (final e in b.exercises) e.slotId,
      for (final g in b.groups) ...[g.id, g.effortId, ?g.restAfterId],
    ],
  };
}

/// A fresh identifier from [text], not in [taken].
String freshId(String text, Set<String> taken, {String fallback = 'item'}) {
  var base = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (base.isEmpty) base = fallback;
  if (!taken.contains(base)) return base;
  for (var n = 2; ; n++) {
    if (!taken.contains('$base-$n')) return '$base-$n';
  }
}

/// Why a published definition cannot be edited in the app.
final class NotEditable implements Exception {
  const NotEditable(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

Map<String, Object?> _map(Object? v) =>
    v is Map ? v.cast<String, Object?>() : throw const NotEditable('shape');

Map<String, QuantityJson> _quantities(Object? v) => {
  for (final e in ((v as Map?) ?? const {}).entries)
    '${e.key}': {...(e.value as Map).cast<String, Object?>()},
};

/// Reads [definition] (a workout definition as published) into a draft.
/// Throws [NotEditable] when the definition uses anything the app's editor
/// cannot write back unchanged.
WorkoutDraft decodeWorkout(Map<String, Object?> definition) {
  if (definition['amraps'] != null) throw const NotEditable('amrap');
  final slots = <String, ExerciseDraft>{};
  final order = <String>[];
  for (final raw in (definition['slots'] as List?) ?? const []) {
    final s = _map(raw);
    final extra = {...s}
      ..remove('id')
      ..remove('exercise')
      ..remove('implementation')
      ..remove('equipment')
      ..remove('targets')
      ..remove('prefill')
      ..remove('progression');
    if (extra.containsKey('categories')) throw const NotEditable('settings');
    final preset = (s['progression'] as Map?)?['preset'] as Map?;
    final draft = ExerciseDraft(
      slotId: '${s['id']}',
      exercise: '${s['exercise']}',
      implementation: '${s['implementation']}',
      equipment: s['equipment'] as String?,
      targets: _quantities(s['targets']),
      prefill: [for (final p in (s['prefill'] as List?) ?? const []) '$p'],
      preset: preset == null
          ? null
          : (id: '${preset['id']}', revision: preset['revision']! as int),
      extra: extra,
    );
    slots[draft.slotId] = draft;
    order.add(draft.slotId);
  }
  final used = <String>{};
  ExerciseDraft slot(Object? id) {
    final s = slots['$id'];
    if (s == null || !used.add('$id')) throw const NotEditable('shared slot');
    return s;
  }

  final plan = _map(definition['plan']);
  if (plan['type'] != 'sequence' || plan['bout'] == true) {
    throw const NotEditable('plan');
  }
  final blocks = <BlockDraft>[];
  for (final raw in (plan['children'] as List?) ?? const []) {
    final node = _map(raw);
    if (node['type'] == 'rest') {
      final last = blocks.lastOrNull;
      if (last == null || last.restAfterId != null) {
        throw const NotEditable('rest');
      }
      last
        ..restAfterId = '${node['id']}'
        ..restAfter = _restSeconds(node);
      continue;
    }
    blocks.add(_block(node, slot));
  }
  if (blocks.isEmpty || used.length != slots.length) {
    throw const NotEditable('plan');
  }
  final draft = WorkoutDraft(
    id: '${definition['id']}',
    name: '${definition['name'] ?? ''}',
    planId: '${plan['id']}',
    blocks: blocks,
    slotOrder: order,
  );
  if (!_same(encodeWorkout(draft), definition)) {
    throw const NotEditable('round trip');
  }
  return draft;
}

int _restSeconds(Map<String, Object?> node) {
  final d = node['durationSeconds'];
  if (d is! int || node.length != 3) throw const NotEditable('rest');
  return d;
}

/// One set group: a repeat of one effort, or a bare effort.
SetGroup? _group(Map<String, Object?> node) {
  Map<String, Object?> effort;
  var count = 1, rest = 0, bare = false;
  if (node['type'] == 'effort') {
    effort = node;
    bare = true;
  } else if (node['type'] == 'repeat' &&
      _map(node['child'])['type'] == 'effort') {
    effort = _map(node['child']);
    count = node['count']! as int;
    rest = (node['restBetweenSeconds'] as int?) ?? 0;
  } else {
    return null;
  }
  return SetGroup(
    id: bare ? '' : '${node['id']}',
    effortId: '${effort['id']}',
    role: '${effort['role'] ?? 'work'}',
    count: count,
    restBetween: rest,
    targets: _quantities(effort['targets']),
    bare: bare,
  );
}

String _slotOf(Map<String, Object?> node) => node['type'] == 'effort'
    ? '${node['slot']}'
    : '${_map(node['child'])['slot']}';

BlockDraft _block(
  Map<String, Object?> node,
  ExerciseDraft Function(Object? id) slot,
) {
  // Superset: a repeat of a sequence of efforts on different slots.
  if (node['type'] == 'repeat' && _map(node['child'])['type'] == 'sequence') {
    final seq = _map(node['child']);
    final efforts = [for (final c in seq['children'] as List) _map(c)];
    if (efforts.length < 2 || efforts.any((e) => e['type'] != 'effort')) {
      throw const NotEditable('superset');
    }
    return BlockDraft.superset(
      id: '${node['id']}',
      sequenceId: '${seq['id']}',
      exercises: [for (final e in efforts) slot(e['slot'])],
      effortIds: [for (final e in efforts) '${e['id']}'],
      rounds: node['count']! as int,
      restBetween: (node['restBetweenSeconds'] as int?) ?? 0,
    );
  }
  final single = _group(node);
  if (single != null) {
    return BlockDraft.straight(
      id: single.bare ? single.effortId : single.id,
      exercise: slot(_slotOf(node)),
      groups: [single],
    );
  }
  // Several groups of one exercise, with rests between them.
  if (node['type'] != 'sequence') throw const NotEditable('structure');
  final groups = <SetGroup>[];
  String? slotId;
  for (final raw in node['children'] as List) {
    final child = _map(raw);
    if (child['type'] == 'rest') {
      final last = groups.lastOrNull;
      if (last == null || last.restAfterId != null) {
        throw const NotEditable('rest');
      }
      last
        ..restAfterId = '${child['id']}'
        ..restAfter = _restSeconds(child);
      continue;
    }
    final g = _group(child);
    if (g == null) throw const NotEditable('structure');
    final s = _slotOf(child);
    if (slotId != null && s != slotId) throw const NotEditable('structure');
    slotId = s;
    groups.add(g);
  }
  if (groups.isEmpty) throw const NotEditable('structure');
  return BlockDraft.straight(
    id: '${node['id']}',
    exercise: slot(slotId),
    groups: groups,
    wrapped: true,
  );
}

bool _same(Map<String, Object?> a, Map<String, Object?> b) {
  try {
    return _deepEqual(
      WorkoutDefinition.fromJson(a).toJson(),
      WorkoutDefinition.fromJson(b).toJson(),
    );
  } on Object {
    return false;
  }
}

bool _deepEqual(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _deepEqual(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEqual(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

Map<String, Object?> _effort(
  String id,
  String slot,
  String role, [
  Map<String, QuantityJson> targets = const {},
]) => {
  'id': id,
  'type': 'effort',
  'slot': slot,
  'role': role,
  if (targets.isNotEmpty)
    'targets': {
      for (final e in targets.entries) e.key: {...e.value},
    },
};

Map<String, Object?> _groupNode(SetGroup g, String slot) {
  final effort = _effort(g.effortId, slot, g.role, g.targets);
  if (g.bare && g.count == 1) return effort;
  return {
    'id': g.id,
    'type': 'repeat',
    'count': g.count,
    'restBetweenSeconds': g.count > 1 ? g.restBetween : 0,
    'child': effort,
  };
}

Map<String, Object?> _rest(String id, int seconds) => {
  'id': id,
  'type': 'rest',
  'durationSeconds': seconds,
};

/// Gives every node of [draft] that lacks one a fresh identifier.
void assignIds(WorkoutDraft draft) {
  final taken = draft.takenIds..remove('');
  String fresh(String base) {
    final id = freshId(base, taken);
    taken.add(id);
    return id;
  }

  for (final b in draft.blocks) {
    final name = b.exercises.first.slotId;
    if (b.superset) {
      if (b.id.isEmpty) b.id = fresh('$name-superset');
      if ((b.sequenceId ?? '').isEmpty) b.sequenceId = fresh('${b.id}-round');
      for (final (i, e) in b.exercises.indexed) {
        if (i >= b.effortIds.length) b.effortIds.add('');
        if (b.effortIds[i].isEmpty) b.effortIds[i] = fresh('${e.slotId}-set');
      }
      b.effortIds.length = b.exercises.length;
    } else {
      for (final g in b.groups) {
        if (g.bare && g.count != 1) g.bare = false;
        if (!g.bare && g.id.isEmpty) g.id = fresh('$name-${g.role}');
        if (g.effortId.isEmpty) g.effortId = fresh('$name-${g.role}-set');
      }
      if (b.groups.length > 1) b.wrapped = true;
      if (b.wrapped &&
          (b.id.isEmpty ||
              b.groups.any((g) => g.id == b.id || g.effortId == b.id))) {
        b.id = fresh('$name-sets');
      }
    }
    if (b.restAfter > 0 && (b.restAfterId ?? '').isEmpty) {
      b.restAfterId = fresh('$name-rest');
    }
    for (final g in b.groups) {
      if (g.restAfter > 0 && (g.restAfterId ?? '').isEmpty) {
        g.restAfterId = fresh('$name-${g.role}-rest');
      }
    }
  }
}

/// The workout definition [draft] describes, for `store publish`. Rests
/// after the last group or block are left out.
Map<String, Object?> encodeWorkout(WorkoutDraft draft) {
  assignIds(draft);
  final children = <Object?>[];
  for (final (bi, b) in draft.blocks.indexed) {
    if (b.superset) {
      children.add({
        'id': b.id,
        'type': 'repeat',
        'count': b.rounds,
        'restBetweenSeconds': b.rounds > 1 ? b.restBetween : 0,
        'child': {
          'id': b.sequenceId,
          'type': 'sequence',
          'children': [
            for (final (i, e) in b.exercises.indexed)
              _effort(b.effortIds[i], e.slotId, 'work'),
          ],
        },
      });
    } else {
      final slot = b.exercises.single.slotId;
      if (!b.wrapped) {
        children.add(_groupNode(b.groups.single, slot));
      } else {
        children.add({
          'id': b.id,
          'type': 'sequence',
          'children': [
            for (final (gi, g) in b.groups.indexed) ...[
              _groupNode(g, slot),
              if (g.restAfter > 0 && gi < b.groups.length - 1)
                _rest(g.restAfterId!, g.restAfter),
            ],
          ],
        });
      }
    }
    if (b.restAfter > 0 && bi < draft.blocks.length - 1) {
      children.add(_rest(b.restAfterId!, b.restAfter));
    }
  }
  final bySlot = {for (final e in draft.exercises) e.slotId: e};
  final ordered = [
    for (final id in draft.slotOrder) ?bySlot.remove(id),
    ...bySlot.values,
  ];
  return {
    'id': draft.id,
    if (draft.name.trim().isNotEmpty) 'name': draft.name.trim(),
    'slots': [for (final e in ordered) e.toJson()],
    'plan': {'id': draft.planId, 'type': 'sequence', 'children': children},
  };
}

/// Metric names a progression rule refers to (keys and string values that
/// name a metric the editor offers), to tell which presets fit a slot.
Set<String> ruleMetrics(Object? rule, {Set<String>? known}) {
  final names = known ?? const {'reps', 'mass', 'load', 'duration', 'distance'};
  final found = <String>{};
  void walk(Object? v) {
    if (v is Map) {
      for (final e in v.entries) {
        if (names.contains('${e.key}')) found.add('${e.key}');
        walk(e.value);
      }
    } else if (v is List) {
      v.forEach(walk);
    } else if (v is String && names.contains(v)) {
      found.add(v);
    }
  }

  walk(rule);
  return found;
}
