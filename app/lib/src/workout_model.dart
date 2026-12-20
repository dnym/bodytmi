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
    Map<String, Object?>? progress,
    Map<String, Object?>? extra,
  }) : targets = targets ?? {},
       progress = progress ?? {},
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

  /// What the exercise itself gives its progression (used with [preset]):
  /// `step` {value, unit}, `equipmentStep`, `equipmentMaximum`, `deload`
  /// (a deload id), and `objective`/`lever` when the workout names them.
  Map<String, Object?> progress;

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
    progress: {...progress},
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
        ...progress,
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
    this.restBetweenMax,
    this.restAfterMax,
    this.restAfterManual = false,
    this.restBetweenHard,
    this.restBetweenFailed,
    this.restAfterHard,
    this.restAfterFailed,
    Map<String, Object?>? objectives,
    this.eachSide = false,
    this.sideSequenceId = '',
    List<String>? sideEffortIds,
    this.rightFirst = false,
    this.rpe,
    this.ramp,
    Map<String, Object?>? relative,
  }) : relative = relative ?? {},
       targets = targets ?? {},
       objectives = objectives ?? {},
       sideEffortIds = sideEffortIds ?? [];

  String id; // the repeat node
  String effortId;
  String role;
  int count;
  int restBetween;
  int restAfter;
  String? restAfterId;

  /// Per-effort overrides of the exercise's targets; empty uses them as is.
  Map<String, QuantityJson> targets;

  /// The target effort as RPE ("8"; RPE 10 = 0 reps in reserve), else null.
  String? rpe;

  /// Targets taken at session start from another set (metric → `{of:
  /// firstWork|previous, factor, roundTo}`), as published.
  Map<String, Object?> relative;

  /// A generated warm-up ramp instead of fixed sets: the warm-up node's
  /// `scheme`, `roundTo` and `restSeconds` (sets follow the day's first
  /// work set), else null.
  Map<String, Object?>? ramp;

  /// A copy with fresh (empty) node identifiers.
  SetGroup duplicate() => SetGroup(
    id: '',
    effortId: '',
    role: role,
    count: count,
    restBetween: restBetween,
    restAfter: restAfter,
    targets: {
      for (final e in targets.entries) e.key: {...e.value},
    },
    restBetweenMax: restBetweenMax,
    restAfterMax: restAfterMax,
    restAfterManual: restAfterManual,
    restBetweenHard: restBetweenHard,
    restBetweenFailed: restBetweenFailed,
    restAfterHard: restAfterHard,
    restAfterFailed: restAfterFailed,
    objectives: {...objectives},
    eachSide: eachSide,
    rightFirst: rightFirst,
    rpe: rpe,
    ramp: ramp == null ? null : {...ramp!},
    relative: {...relative},
  );

  /// Decoded from a bare effort (no repeat); kept bare while count is 1.
  bool bare;

  /// The upper end of a rest range ("2–3 min"), else null.
  int? restBetweenMax, restAfterMax;

  /// The rest suggested after a hard or failed set, else null.
  int? restBetweenHard, restBetweenFailed, restAfterHard, restAfterFailed;

  /// The rest after this group lasts until you are ready (no clock).
  bool restAfterManual;

  /// Per-effort objectives as published (metric → objective JSON), e.g.
  /// a rep range or as many reps as possible; kept as they are.
  Map<String, Object?> objectives;

  /// Each set is one effort per side, left then right (or right first).
  bool eachSide;
  String sideSequenceId;
  final List<String> sideEffortIds;
  bool rightFirst;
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
  int? restBetweenMax, restBetweenHard, restBetweenFailed;

  /// Rest before the next block, in seconds (0 = none), up to
  /// [restAfterMax] when a range, or until ready when [restAfterManual].
  int restAfter = 0;
  int? restAfterMax, restAfterHard, restAfterFailed;
  bool restAfterManual = false;
  String? restAfterId;

  /// The rest before the next block follows this block's rest between sets
  /// (or rounds) instead of its own value, also when that changes.
  bool restAfterFollows = false;

  /// The rest between this block's sets (its last group's) or rounds:
  /// (seconds, range end, after a hard set, after a failed set).
  (int, int?, int?, int?) get restBetweenSets => superset
      ? (restBetween, restBetweenMax, restBetweenHard, restBetweenFailed)
      : (
          groups.last.restBetween,
          groups.last.restBetweenMax,
          groups.last.restBetweenHard,
          groups.last.restBetweenFailed,
        );

  /// The rest before the next block in force: its own, or the one between
  /// sets when it follows that.
  (int, int?, bool, int?, int?) get effectiveRestAfter => restAfterFollows
      ? (
          restBetweenSets.$1,
          restBetweenSets.$2,
          false,
          restBetweenSets.$3,
          restBetweenSets.$4,
        )
      : (
          restAfter,
          restAfterMax,
          restAfterManual,
          restAfterHard,
          restAfterFailed,
        );
}

final class WorkoutDraft {
  WorkoutDraft({
    required this.id,
    required this.name,
    required this.blocks,
    this.planId = 'workout',
    List<String>? slotOrder,
    this.rootIsBlock = false,
  }) : slotOrder = slotOrder ?? [];

  /// The published plan was one block itself, not a sequence of blocks;
  /// it stays so while the workout has one block and no rest after it.
  bool rootIsBlock;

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
      for (final g in b.groups) ...[
        g.id,
        g.effortId,
        ?g.restAfterId,
        g.sideSequenceId,
        ...g.sideEffortIds,
      ],
    ],
  };
}

/// A fresh identifier from [text], not in [taken].
String freshId(String text, Set<String> taken, {String fallback = 'item'}) {
  const fold = {
    'å': 'a',
    'ä': 'a',
    'ö': 'o',
    'é': 'e',
    'ü': 'u',
    'æ': 'ae',
    'ø': 'o',
  };
  var base = text
      .toLowerCase()
      .split('')
      .map((c) => fold[c] ?? c)
      .join()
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

/// One published slot as a draft; fields the editor does not show stay in
/// `extra` unchanged.
ExerciseDraft exerciseFromJson(Map<String, Object?> s) {
  final extra = {...s}
    ..remove('id')
    ..remove('exercise')
    ..remove('implementation')
    ..remove('equipment')
    ..remove('targets')
    ..remove('prefill')
    ..remove('progression');
  final progression = (s['progression'] as Map?)?.cast<String, Object?>();
  final preset = progression?['preset'] as Map?;
  return ExerciseDraft(
    slotId: '${s['id']}',
    exercise: '${s['exercise']}',
    implementation: '${s['implementation']}',
    equipment: s['equipment'] as String?,
    targets: _quantities(s['targets']),
    prefill: [for (final p in (s['prefill'] as List?) ?? const []) '$p'],
    preset: preset == null
        ? null
        : (id: '${preset['id']}', revision: preset['revision']! as int),
    progress: {...?progression}..remove('preset'),
    extra: extra,
  );
}

/// Reads [definition] (a workout definition as published) into a draft.
/// Throws [NotEditable] when the definition uses anything the app's editor
/// cannot write back unchanged.
WorkoutDraft decodeWorkout(Map<String, Object?> definition) {
  if (definition['amraps'] != null) throw const NotEditable('amrap');
  final slots = <String, ExerciseDraft>{};
  final order = <String>[];
  for (final raw in (definition['slots'] as List?) ?? const []) {
    final draft = exerciseFromJson(_map(raw));
    if (draft.extra.containsKey('categories')) {
      throw const NotEditable('settings');
    }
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
  if (plan['bout'] == true) throw const NotEditable('plan');
  final rootIsBlock = plan['type'] != 'sequence';
  final blocks = <BlockDraft>[];
  for (final raw
      in rootIsBlock ? [plan] : (plan['children'] as List? ?? const [])) {
    final node = _map(raw);
    if (node['type'] == 'rest') {
      final last = blocks.lastOrNull;
      if (last == null || last.restAfterId != null) {
        throw const NotEditable('rest');
      }
      final (seconds, max, manual, hard, failed) = _restNode(node);
      last
        ..restAfterId = '${node['id']}'
        ..restAfter = seconds
        ..restAfterMax = max
        ..restAfterManual = manual
        ..restAfterHard = hard
        ..restAfterFailed = failed;
      continue;
    }
    blocks.add(_block(node, slot));
  }
  if (blocks.isEmpty || used.length != slots.length) {
    throw const NotEditable('plan');
  }
  for (final b in blocks) {
    final (between, max, hard, failed) = b.restBetweenSets;
    b.restAfterFollows =
        !b.restAfterManual &&
        between > 0 &&
        b.restAfter == between &&
        b.restAfterMax == max &&
        b.restAfterHard == hard &&
        b.restAfterFailed == failed;
  }
  final draft = WorkoutDraft(
    id: '${definition['id']}',
    name: '${definition['name'] ?? ''}',
    planId: '${plan['id']}',
    blocks: blocks,
    slotOrder: order,
    rootIsBlock: rootIsBlock,
  );
  if (!_same(encodeWorkout(draft), definition)) {
    throw const NotEditable('round trip');
  }
  return draft;
}

/// A rest node: (seconds, range end, until ready, hard, failed).
(int, int?, bool, int?, int?) _restNode(Map<String, Object?> node) {
  if (node['manual'] == true) return (0, null, true, null, null);
  final d = node['durationSeconds'];
  if (d is! int) throw const NotEditable('rest');
  return (
    d,
    node['maxDurationSeconds'] as int?,
    false,
    node['hardSeconds'] as int?,
    node['failedSeconds'] as int?,
  );
}

/// One set group: a repeat of one effort, or a bare effort.
SetGroup? _group(Map<String, Object?> node) {
  if (node['type'] == 'warmup') {
    return SetGroup(
      id: '${node['id']}',
      effortId: '',
      role: 'warmup',
      count: 0,
      restBetween: (node['restSeconds'] as int?) ?? 0,
      ramp: {...node}
        ..remove('id')
        ..remove('type')
        ..remove('slot')
        ..remove('restSeconds'),
    );
  }
  Map<String, Object?> effort;
  var count = 1, rest = 0, bare = false;
  int? restMax, restHard, restFailed;
  List<Map<String, Object?>>? sides;
  String sideSequence = '';
  if (node['type'] == 'effort') {
    effort = node;
    bare = true;
  } else if (node['type'] == 'repeat' &&
      _map(node['child'])['type'] == 'effort') {
    effort = _map(node['child']);
  } else if (node['type'] == 'repeat' && _eachSide(_map(node['child']))) {
    final seq = _map(node['child']);
    sides = [for (final c in seq['children'] as List) _map(c)];
    sideSequence = '${seq['id']}';
    effort = sides.first;
  } else {
    return null;
  }
  if (!bare) {
    count = node['count']! as int;
    rest = (node['restBetweenSeconds'] as int?) ?? 0;
    restMax = node['restBetweenMaxSeconds'] as int?;
    restHard = node['restBetweenHardSeconds'] as int?;
    restFailed = node['restBetweenFailedSeconds'] as int?;
  }
  return SetGroup(
    id: bare ? '' : '${node['id']}',
    effortId: sides == null ? '${effort['id']}' : '',
    role: '${effort['role'] ?? 'work'}',
    count: count,
    restBetween: rest,
    restBetweenMax: restMax,
    restBetweenHard: restHard,
    restBetweenFailed: restFailed,
    targets: _quantities(effort['targets']),
    objectives: {...((effort['objectives'] as Map?) ?? const {}).cast()},
    bare: bare,
    eachSide: sides != null,
    sideSequenceId: sideSequence,
    sideEffortIds: [for (final e in sides ?? const []) '${e['id']}'],
    rightFirst: sides != null && sides.first['side'] == 'right',
    rpe: effort['rpe'] as String?,
    relative: {...((effort['relative'] as Map?) ?? const {}).cast()},
  );
}

/// A set done on each side: a sequence of exactly two efforts on one slot,
/// one left and one right, otherwise identical.
bool _eachSide(Map<String, Object?> seq) {
  if (seq['type'] != 'sequence' || seq['bout'] == true) return false;
  final c = [for (final x in (seq['children'] as List?) ?? const []) _map(x)];
  if (c.length != 2 || c.any((e) => e['type'] != 'effort')) return false;
  final sides = {c[0]['side'], c[1]['side']};
  if (sides.length != 2 || !sides.containsAll(const ['left', 'right'])) {
    return false;
  }
  String same(Map<String, Object?> e) => _plain(
    {...e}
      ..remove('id')
      ..remove('side'),
  );
  return same(c[0]) == same(c[1]);
}

String _plain(Object? v) => v is Map
    ? '{${[for (final k in (v.keys.map((k) => '$k').toList()..sort())) '$k:${_plain(v[k])}'].join(',')}}'
    : v is List
    ? '[${v.map(_plain).join(',')}]'
    : '$v';

String _slotOf(Map<String, Object?> node) {
  if (node['type'] == 'effort' || node['type'] == 'warmup') {
    return '${node['slot']}';
  }
  final child = _map(node['child']);
  if (child['type'] == 'effort') return '${child['slot']}';
  return '${_map((child['children'] as List).first)['slot']}';
}

BlockDraft _block(
  Map<String, Object?> node,
  ExerciseDraft Function(Object? id) slot,
) {
  // Superset: a repeat of a sequence of efforts on different slots.
  if (node['type'] == 'repeat' &&
      _map(node['child'])['type'] == 'sequence' &&
      !_eachSide(_map(node['child']))) {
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
      )
      ..restBetweenMax = node['restBetweenMaxSeconds'] as int?
      ..restBetweenHard = node['restBetweenHardSeconds'] as int?
      ..restBetweenFailed = node['restBetweenFailedSeconds'] as int?;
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
      final (seconds, max, manual, hard, failed) = _restNode(child);
      last
        ..restAfterId = '${child['id']}'
        ..restAfter = seconds
        ..restAfterMax = max
        ..restAfterManual = manual
        ..restAfterHard = hard
        ..restAfterFailed = failed;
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
  Map<String, Object?> objectives = const {},
  String? side,
  String? rpe,
  Map<String, Object?> relative = const {},
]) => {
  'id': id,
  'type': 'effort',
  'slot': slot,
  'role': role,
  'side': ?side,
  'rpe': ?rpe,
  if (relative.isNotEmpty) 'relative': {...relative},
  if (targets.isNotEmpty)
    'targets': {
      for (final e in targets.entries) e.key: {...e.value},
    },
  if (objectives.isNotEmpty) 'objectives': {...objectives},
};

Map<String, Object?> _groupNode(SetGroup g, String slot) {
  if (g.ramp case final ramp?) {
    return {
      ...ramp,
      'id': g.id,
      'type': 'warmup',
      'slot': slot,
      if (g.restBetween > 0) 'restSeconds': g.restBetween,
    };
  }
  final Map<String, Object?> child;
  if (g.eachSide) {
    final order = g.rightFirst ? ['right', 'left'] : ['left', 'right'];
    child = {
      'id': g.sideSequenceId,
      'type': 'sequence',
      'children': [
        for (final (i, side) in order.indexed)
          _effort(
            g.sideEffortIds[i],
            slot,
            g.role,
            g.targets,
            g.objectives,
            side,
            g.rpe,
            g.relative,
          ),
      ],
    };
  } else {
    child = _effort(
      g.effortId,
      slot,
      g.role,
      g.targets,
      g.objectives,
      null,
      g.rpe,
      g.relative,
    );
    if (g.bare && g.count == 1) return child;
  }
  final ranged = g.count > 1 && g.restBetween > 0 && g.restBetweenMax != null;
  return {
    'id': g.id,
    'type': 'repeat',
    'count': g.count,
    'restBetweenSeconds': g.count > 1 ? g.restBetween : 0,
    if (ranged) 'restBetweenMaxSeconds': g.restBetweenMax,
    if (g.count > 1 && g.restBetween > 0) ...{
      'restBetweenHardSeconds': ?g.restBetweenHard,
      'restBetweenFailedSeconds': ?g.restBetweenFailed,
    },
    'child': child,
  };
}

/// A rest node, or null when there is no rest.
Map<String, Object?>? _rest(
  String? id,
  int seconds,
  int? max,
  bool manual, [
  int? hard,
  int? failed,
]) {
  if (manual) return {'id': id, 'type': 'rest', 'manual': true};
  if (seconds <= 0) return null;
  return {
    'id': id,
    'type': 'rest',
    'durationSeconds': seconds,
    if (max != null && max > seconds) 'maxDurationSeconds': max,
    'hardSeconds': ?hard,
    'failedSeconds': ?failed,
  };
}

bool _rests(int seconds, bool manual) => manual || seconds > 0;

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
        if (g.ramp != null) {
          if (g.id.isEmpty) g.id = fresh('$name-warmup');
          continue;
        }
        if (g.bare && (g.count != 1 || g.eachSide)) g.bare = false;
        if (!g.bare && g.id.isEmpty) g.id = fresh('$name-${g.role}');
        if (g.eachSide) {
          if (g.sideSequenceId.isEmpty) {
            g.sideSequenceId = fresh('$name-${g.role}-sides');
          }
          while (g.sideEffortIds.length < 2) {
            final side = g.sideEffortIds.isEmpty ? 'left' : 'right';
            g.sideEffortIds.add(fresh('$name-${g.role}-$side'));
          }
        } else if (g.effortId.isEmpty) {
          g.effortId = fresh('$name-${g.role}-set');
        }
      }
      if (b.groups.length > 1) b.wrapped = true;
      if (b.wrapped &&
          (b.id.isEmpty ||
              b.groups.any((g) => g.id == b.id || g.effortId == b.id))) {
        b.id = fresh('$name-sets');
      }
    }
    final (after, _, afterManual, _, _) = b.effectiveRestAfter;
    if (_rests(after, afterManual) && (b.restAfterId ?? '').isEmpty) {
      b.restAfterId = fresh('$name-rest');
    }
    for (final g in b.groups) {
      if (_rests(g.restAfter, g.restAfterManual) &&
          (g.restAfterId ?? '').isEmpty) {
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
        if (b.rounds > 1 && b.restBetween > 0 && b.restBetweenMax != null)
          'restBetweenMaxSeconds': b.restBetweenMax,
        if (b.rounds > 1 && b.restBetween > 0) ...{
          'restBetweenHardSeconds': ?b.restBetweenHard,
          'restBetweenFailedSeconds': ?b.restBetweenFailed,
        },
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
              if (gi < b.groups.length - 1)
                ?_rest(
                  g.restAfterId,
                  g.restAfter,
                  g.restAfterMax,
                  g.restAfterManual,
                  g.restAfterHard,
                  g.restAfterFailed,
                ),
            ],
          ],
        });
      }
    }
    if (bi < draft.blocks.length - 1) {
      final (seconds, max, manual, hard, failed) = b.effectiveRestAfter;
      final rest = _rest(b.restAfterId, seconds, max, manual, hard, failed);
      if (rest != null) children.add(rest);
    }
  }
  final Map<String, Object?> plan;
  if (draft.rootIsBlock &&
      children.length == 1 &&
      (children.single! as Map)['type'] != 'rest') {
    plan = children.single! as Map<String, Object?>;
  } else {
    if (draft.rootIsBlock) {
      // The single block became several: wrap them in a fresh sequence.
      draft.planId = freshId('workout', draft.takenIds);
      draft.rootIsBlock = false;
    }
    plan = {'id': draft.planId, 'type': 'sequence', 'children': children};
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
    'plan': plan,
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

/// A copy of [b] for the same workout: new slots (with identifiers made
/// fresh against [taken], which is updated) and empty node identifiers for
/// [assignIds] to fill.
BlockDraft duplicateBlock(BlockDraft b, Set<String> taken) {
  ExerciseDraft copy(ExerciseDraft e) {
    final id = freshId(e.slotId, taken);
    taken.add(id);
    return e.copy()..slotId = id;
  }

  final BlockDraft out;
  if (b.superset) {
    out =
        BlockDraft.superset(
            id: '',
            exercises: [for (final e in b.exercises) copy(e)],
            effortIds: [],
            sequenceId: null,
            rounds: b.rounds,
            restBetween: b.restBetween,
          )
          ..restBetweenMax = b.restBetweenMax
          ..restBetweenHard = b.restBetweenHard
          ..restBetweenFailed = b.restBetweenFailed;
  } else {
    out = BlockDraft.straight(
      id: '',
      exercise: copy(b.exercises.single),
      groups: [for (final g in b.groups) g.duplicate()],
      wrapped: b.wrapped,
    );
  }
  return out
    ..restAfter = b.restAfter
    ..restAfterMax = b.restAfterMax
    ..restAfterHard = b.restAfterHard
    ..restAfterFailed = b.restAfterFailed
    ..restAfterManual = b.restAfterManual
    ..restAfterFollows = b.restAfterFollows;
}

// ------------------------------------------------------------------ grid

/// A rest after a set: seconds (0 = none), range end, until ready, and the
/// lengths after a hard or failed set.
typedef RowRest = ({
  int seconds,
  int? max,
  bool manual,
  int? hard,
  int? failed,
});

const RowRest noRowRest = (
  seconds: 0,
  max: null,
  manual: false,
  hard: null,
  failed: null,
);

/// One row of the set grid: one set (or, for generated warm-ups, the whole
/// ramp) with the rest after it.
final class SetRow {
  SetRow({
    required this.role,
    Map<String, QuantityJson>? targets,
    Map<String, Object?>? objectives,
    Map<String, Object?>? relative,
    this.rpe,
    this.eachSide = false,
    this.rightFirst = false,
    this.rest = noRowRest,
    this.ramp,
    this.source,
  }) : targets = targets ?? {},
       objectives = objectives ?? {},
       relative = relative ?? {};

  String role;
  Map<String, QuantityJson> targets;
  Map<String, Object?> objectives;
  Map<String, Object?> relative;
  String? rpe;
  bool eachSide, rightFirst;
  RowRest rest;

  /// Generated warm-ups (the ramp's fields), shown as one row.
  Map<String, Object?>? ramp;

  /// The set group the row came from, whose identifiers it keeps.
  SetGroup? source;

  SetRow copy() => SetRow(
    role: role,
    targets: {
      for (final e in targets.entries) e.key: {...e.value},
    },
    objectives: {...objectives},
    relative: {...relative},
    rpe: rpe,
    eachSide: eachSide,
    rightFirst: rightFirst,
    rest: rest,
    ramp: ramp == null ? null : {...ramp!},
    source: source,
  );

  /// Rows with the same content can share one set group.
  String get content => _canonical({
    'role': role,
    'targets': targets,
    'objectives': objectives,
    'relative': relative,
    'rpe': rpe,
    'eachSide': eachSide,
    'rightFirst': rightFirst,
  });
}

String _canonical(Object? v) => switch (v) {
  Map m =>
    '{${(m.keys.map((k) => '$k').toList()..sort()).map((k) => '$k:${_canonical(m[k])}').join(',')}}',
  List l => '[${l.map(_canonical).join(',')}]',
  _ => '$v',
};

/// The grid rows of a straight block: one per set, one per generated
/// warm-up ramp.
List<SetRow> rowsOf(BlockDraft b) => [
  for (final g in b.groups)
    if (g.ramp != null)
      SetRow(
        role: 'warmup',
        ramp: {...g.ramp!, 'restSeconds': g.restBetween},
        rest: (
          seconds: g.restAfter,
          max: g.restAfterMax,
          manual: g.restAfterManual,
          hard: null,
          failed: null,
        ),
        source: g,
      )
    else
      for (var k = 0; k < g.count; k++)
        SetRow(
          role: g.role,
          targets: {
            for (final e in g.targets.entries) e.key: {...e.value},
          },
          objectives: {...g.objectives},
          relative: {...g.relative},
          rpe: g.rpe,
          eachSide: g.eachSide,
          rightFirst: g.rightFirst,
          rest: k < g.count - 1
              ? (
                  seconds: g.restBetween,
                  max: g.restBetweenMax,
                  manual: false,
                  hard: g.restBetweenHard,
                  failed: g.restBetweenFailed,
                )
              : (
                  seconds: g.restAfter,
                  max: g.restAfterMax,
                  manual: g.restAfterManual,
                  hard: g.restAfterHard,
                  failed: g.restAfterFailed,
                ),
          source: g,
        ),
];

/// Writes grid rows back into [b]'s set groups: consecutive rows from the
/// same group with the same content and rests stay one group (keeping its
/// identifiers); anything else becomes its own group.
void setRows(BlockDraft b, List<SetRow> rows) {
  final groups = <SetGroup>[];
  final used = <SetGroup>{};
  var i = 0;
  while (i < rows.length) {
    final first = rows[i];
    var end = i + 1;
    if (first.ramp == null) {
      while (end < rows.length &&
          rows[end].ramp == null &&
          // Published groups keep their shape; groups made while editing
          // merge freely.
          (rows[end].source == first.source ||
              (rows[end].source?.id ?? '') == '') &&
          rows[end].content == first.content &&
          !rows[end - 1].rest.manual &&
          rows[end - 1].rest == first.rest) {
        end++;
      }
    }
    final run = rows.sublist(i, end);
    final last = run.last;
    final source = first.source;
    final g = source != null && used.add(source)
        ? source
        : SetGroup(id: '', effortId: '');
    if (!identical(g, source)) g.sideEffortIds.clear();
    if (first.ramp case final ramp?) {
      g
        ..role = 'warmup'
        ..count = 1
        ..ramp = ({...ramp}..remove('restSeconds'))
        ..restBetween = (ramp['restSeconds'] as int?) ?? 0;
    } else {
      final between = run.length > 1 ? first.rest : null;
      g
        ..ramp = null
        ..role = first.role
        ..count = run.length
        ..targets = {
          for (final e in first.targets.entries) e.key: {...e.value},
        }
        ..objectives = {...first.objectives}
        ..relative = {...first.relative}
        ..rpe = first.rpe
        ..eachSide = first.eachSide
        ..rightFirst = first.rightFirst;
      if (between != null) {
        g
          ..restBetween = between.seconds
          ..restBetweenMax = between.max
          ..restBetweenHard = between.hard
          ..restBetweenFailed = between.failed;
      }
    }
    g
      ..restAfter = last.rest.seconds
      ..restAfterMax = last.rest.max
      ..restAfterManual = last.rest.manual
      ..restAfterHard = last.rest.hard
      ..restAfterFailed = last.rest.failed;
    groups.add(g);
    i = end;
  }
  b.groups
    ..clear()
    ..addAll(groups);
  if (b.groups.length > 1) b.wrapped = true;
}
