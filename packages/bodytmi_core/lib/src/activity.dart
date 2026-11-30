import 'categorical.dart';
import 'errors.dart';
import 'quantity.dart';
import 'set_observations.dart';
import 'objective.dart';

/// Explicit effort roles. Stored progression defaults to `work` and can select another role.
const effortRoles = {'work', 'warmup', 'backoff', 'drop'};

/// Authored unilateral sides. An effort without one is not side-specific.
const effortSides = {'left', 'right'};

Set<String> maxEffortObjectivesFromJson(Object? input) {
  final json = jsonObject(input, 'objectives');
  if (json.isEmpty || json.length > 100)
    invalid('Objectives need 1 to 100 metrics.');
  final metrics = <String>{};
  for (final entry in json.entries) {
    identifier({'metric': entry.key}, 'metric');
    final objective = jsonObject(entry.value, 'objective');
    checkKeys(objective, {'mode', 'unit'});
    if (objective['mode'] != 'maxEffort' || objective['unit'] != 'rep')
      invalid('This objective requires mode maxEffort and unit rep.');
    metrics.add(entry.key);
  }
  return Set.unmodifiable(metrics);
}

Map<String, Object?> maxEffortObjectivesToJson(
  Set<String> metrics, [
  Map<String, Quantity> minimums = const {},
]) => {
  for (final key in (metrics.toList()..sort()))
    key: {
      'mode': 'maxEffort',
      'unit': 'rep',
      if (minimums[key] case final m?) 'minimum': m.toJson(),
    },
};

/// A finite activity plan. Window boundaries are retained, not treated as success.
sealed class Activity {
  const Activity(this.id);
  final String id;

  static Activity fromJson(Object? input, [int depth = 0]) {
    if (depth > 64)
      invalid('Activity nesting exceeds the current resource limit (64).');
    final json = jsonObject(input, 'activity');
    final id = identifier(json, 'id');
    switch (requiredString(json, 'type')) {
      case 'effort':
        checkKeys(json, {
          'id',
          'type',
          'slot',
          'role',
          'targets',
          'objectives',
          'side',
          'settings',
          'rpe',
          'relative',
        });
        if (json.containsKey('relative')) {
          final base = fromJson({...json}..remove('relative'), depth);
          return (base as Effort).withRelative(
            relativeTargetsFromJson(json['relative']),
          );
        }
        if (json.containsKey('rpe')) {
          final base = fromJson({...json}..remove('rpe'), depth);
          return (base as Effort).withTargetRpe(targetRpeFromJson(json['rpe']));
        }
        if (json.containsKey('settings')) {
          final settings = categoricalSettingsFromJson(
            json['settings'],
            'Effort settings',
          );
          final base = fromJson({...json}..remove('settings'), depth);
          return (base as Effort).withSettings(settings);
        }
        final role = json['role'] ?? 'work';
        if (!effortRoles.contains(role)) invalid('Unknown effort role.');
        final side = json['side'];
        if (side != null && !effortSides.contains(side))
          invalid('Effort side must be left or right.');
        if (json.containsKey('objectives')) {
          if (json.containsKey('targets') &&
              metricsFromJson(json['targets']).isEmpty)
            invalid('Effort target overrides cannot be empty.');
          final objectives = numericObjectivesFromJson(json['objectives']);
          return Effort.withCriteria(
            id,
            identifier(json, 'slot'),
            role as String,
            objectives,
            targets: json.containsKey('targets')
                ? metricsFromJson(json['targets'])
                : const {},
            side: side as String?,
          );
        }
        return json.containsKey('targets')
            ? Effort.withTargets(
                id,
                identifier(json, 'slot'),
                role as String,
                metricsFromJson(json['targets']),
                side as String?,
              )
            : Effort(
                id,
                identifier(json, 'slot'),
                role as String,
                side as String?,
              );
      case 'rest':
        checkKeys(json, {
          'id',
          'type',
          'durationSeconds',
          'maxDurationSeconds',
          'manual',
          'hardSeconds',
          'failedSeconds',
        });
        if (json.containsKey('manual')) {
          if (json['manual'] != true ||
              json.containsKey('durationSeconds') ||
              json.containsKey('maxDurationSeconds') ||
              json.containsKey('hardSeconds') ||
              json.containsKey('failedSeconds')) {
            invalid('Manual rest requires manual:true and no duration.');
          }
          return Rest.manual(id);
        }
        final minimum = _positiveInt(json, 'durationSeconds');
        return Rest.withOutcomes(
          id,
          minimum,
          _restMaximum(json, 'maxDurationSeconds', minimum),
          hardSeconds: _optionalPositive(json, 'hardSeconds'),
          failedSeconds: _optionalPositive(json, 'failedSeconds'),
        );
      case 'sequence':
        checkKeys(json, {'id', 'type', 'children', 'bout'});
        final children = jsonList(json, 'children');
        if (children.isEmpty) invalid('Sequence must have children.');
        return Sequence(id, [
          for (final child in children) fromJson(child, depth + 1),
        ], bout: _bout(json));
      case 'repeat':
        checkKeys(json, {
          'id',
          'type',
          'count',
          'child',
          'restBetweenSeconds',
          'restBetweenMaxSeconds',
          'restBetweenHardSeconds',
          'restBetweenFailedSeconds',
          'bout',
        });
        final rest = json['restBetweenSeconds'] ?? 0;
        if (rest is! int || rest < 0)
          invalid('Rest between rounds must be nonnegative.');
        if (rest == 0 && json.containsKey('restBetweenMaxSeconds'))
          invalid('A rest range needs a positive restBetweenSeconds minimum.');
        if (rest == 0 &&
            (json.containsKey('restBetweenHardSeconds') ||
                json.containsKey('restBetweenFailedSeconds')))
          invalid('Hard or failed rests need a positive restBetweenSeconds.');
        return Repeat.withBout(
          id,
          _positiveInt(json, 'count'),
          fromJson(json['child'], depth + 1),
          rest,
          bout: _bout(json),
          restBetweenMaxSeconds: _restMaximum(
            json,
            'restBetweenMaxSeconds',
            rest,
          ),
          restBetweenHardSeconds: _optionalPositive(
            json,
            'restBetweenHardSeconds',
          ),
          restBetweenFailedSeconds: _optionalPositive(
            json,
            'restBetweenFailedSeconds',
          ),
        );
      case 'window':
        checkKeys(json, {'id', 'type', 'durationSeconds', 'child'});
        return TimeWindow(
          id,
          _positiveInt(json, 'durationSeconds'),
          fromJson(json['child'], depth + 1),
        );
      case 'warmup':
        return WarmupRamp.fromJson(json);
      case 'amrap':
        checkKeys(json, {'id', 'type', 'amrapId'});
        return AmrapPlacement(id, identifier(json, 'amrapId'));
      case 'variant':
        checkKeys(json, {'id', 'type', 'slot', 'lever', 'branches'});
        final branches = jsonObject(json['branches'], 'variant branches');
        if (branches.length < 2 || branches.length > 64)
          invalid('Variant $id needs 2–64 branches.');
        return Variant(
          id,
          identifier(json, 'slot'),
          identifier(json, 'lever'),
          {
            for (final key in (branches.keys.toList()..sort()))
              identifier({'value': key}, 'value'): fromJson(
                branches[key],
                depth + 1,
              ),
          },
        );
      default:
        invalid('Unsupported activity type: ${json['type']}.');
    }
  }

  static bool _bout(Map<String, Object?> json) {
    if (!json.containsKey('bout')) return false;
    if (json['bout'] != true) invalid('bout must be true when specified.');
    return true;
  }

  /// The optional end of a rest range: strictly longer than its minimum.
  static int? _restMaximum(Map<String, Object?> json, String key, int minimum) {
    if (!json.containsKey(key)) return null;
    final value = _positiveInt(json, key);
    if (value <= minimum) invalid('$key must be longer than the minimum rest.');
    return value;
  }

  /// An optional positive whole number of seconds (null when absent).
  static int? _optionalPositive(Map<String, Object?> json, String key) =>
      json.containsKey(key) ? _positiveInt(json, key) : null;

  static int _positiveInt(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! int || value <= 0 || value > 1000000) {
      invalid('$key must be an integer from 1 through 1000000.');
    }
    return value;
  }

  Map<String, Object?> toJson();
  Iterable<Activity> get children => const [];

  Iterable<Activity> get nodes sync* {
    yield this;
    for (final child in children) {
      yield* child.nodes;
    }
  }

  /// Expands structural occurrences only; does not run timers or confirm efforts.
  Iterable<ActivityOccurrence> occurrences([String prefix = '']) sync* {
    final path = prefix.isEmpty ? id : '$prefix/$id';
    switch (this) {
      case Effort() || Rest() || AmrapPlacement():
        yield ActivityOccurrence(path, this);
      case WarmupRamp():
        break; // generated at session start
      case Sequence(:final items):
        for (final child in items) {
          yield* child.occurrences(path);
        }
      case Repeat(:final count, :final child, :final restBetweenSeconds):
        for (var i = 0; i < count; i++) {
          yield* child.occurrences('$path[$i]');
          if (i + 1 < count && restBetweenSeconds > 0) {
            yield ActivityOccurrence(
              '$path[$i]/between',
              (this as Repeat).betweenRest,
            );
          }
        }
      case TimeWindow(:final child):
        yield* child.occurrences(path);
      case Variant():
        throw unresolvedVariant();
    }
  }

  /// Every occurrence any variant resolution can produce, with the same paths
  /// a resolved plan yields (a variant contributes no path segment).
  Iterable<ActivityOccurrence> structuralOccurrences() =>
      imposedOccurrences(this).map((e) => e.$1);
}

/// Structural occurrences with the slot settings imposed by enclosing
/// variant branches (slot → lever → value).
Iterable<(ActivityOccurrence, Map<String, Map<String, String>>)>
imposedOccurrences(
  Activity node, [
  String prefix = '',
  Map<String, Map<String, String>> imposed = const {},
]) sync* {
  if (node case Variant(:final slotId, :final lever, :final branches)) {
    for (final e in branches.entries)
      yield* imposedOccurrences(e.value, prefix, {
        ...imposed,
        slotId: {...?imposed[slotId], lever: e.key},
      });
    return;
  }
  final path = prefix.isEmpty ? node.id : '$prefix/${node.id}';
  switch (node) {
    case Effort() || Rest() || AmrapPlacement():
      yield (ActivityOccurrence(path, node), imposed);
    case WarmupRamp():
      break;
    case Sequence(:final items):
      for (final child in items)
        yield* imposedOccurrences(child, path, imposed);
    case Repeat(:final count, :final child, :final restBetweenSeconds):
      for (var i = 0; i < count; i++) {
        yield* imposedOccurrences(child, '$path[$i]', imposed);
        if (i + 1 < count && restBetweenSeconds > 0)
          yield (
            ActivityOccurrence('$path[$i]/between', node.betweenRest),
            imposed,
          );
      }
    case TimeWindow(:final child):
      yield* imposedOccurrences(child, path, imposed);
    case Variant():
      break;
  }
}

/// One authored parent bout of a resolved plan and the effort occurrences it
/// contains, in plan order.
typedef BoutGroup = ({String path, List<String> efforts});

/// Parent bouts (sequence/repeat nodes marked bout:true) of a resolved plan.
/// A repeated bout yields one group per enclosing iteration.
List<BoutGroup> boutGroups(Activity root) {
  final groups = <BoutGroup>[];
  void walk(Activity node, String prefix, List<String>? open) {
    final path = prefix.isEmpty ? node.id : '$prefix/${node.id}';
    final starts = switch (node) {
      Sequence(:final bout) || Repeat(:final bout) => bout,
      _ => false,
    };
    final efforts = starts ? <String>[] : open;
    switch (node) {
      case Effort():
        efforts?.add(path);
      case Rest() || AmrapPlacement() || WarmupRamp():
        break;
      case Sequence(:final items):
        for (final child in items) walk(child, path, efforts);
      case Repeat(:final count, :final child):
        for (var i = 0; i < count; i++) walk(child, '$path[$i]', efforts);
      case TimeWindow(:final child):
        walk(child, path, efforts);
      case Variant():
        throw unresolvedVariant();
    }
    if (starts) groups.add((path: path, efforts: List.unmodifiable(efforts!)));
  }

  walk(root, '', null);
  return List.unmodifiable(groups);
}

BodyTmiException unresolvedVariant() => BodyTmiException(
  'validation',
  'Resolve workout variants before expanding plan occurrences.',
);

/// An authored structural choice selected by one categorical lever of a slot,
/// such as a set scheme (5x3, 6x2, 10x1). Each branch is a complete activity
/// subtree; a session freezes one selection and expands only that branch.
/// Branch values have no implied difficulty order.
final class Variant extends Activity {
  Variant(super.id, this.slotId, this.lever, Map<String, Activity> branches)
    : branches = Map.unmodifiable(branches);
  final String slotId;
  final String lever;
  final Map<String, Activity> branches;
  @override
  Iterable<Activity> get children => branches.values;
  @override
  Map<String, Object?> toJson() => {
    'type': 'variant',
    'id': id,
    'slot': slotId,
    'lever': lever,
    'branches': {for (final e in branches.entries) e.key: e.value.toJson()},
  };
}

/// Replaces every reached variant with its selected branch, baking the branch
/// value into that slot's efforts as an authored categorical setting.
/// [reached] collects the selected variant IDs.
Activity resolveVariantActivity(
  Activity node,
  Map<String, String> selections,
  Set<String> reached, [
  Map<String, Map<String, String>> imposed = const {},
]) {
  Activity walk(Activity n) =>
      resolveVariantActivity(n, selections, reached, imposed);
  switch (node) {
    case Variant(:final slotId, :final lever, :final branches):
      final value = selections[node.id];
      if (value == null)
        invalid('Variant ${node.id} needs an explicit selection.');
      final branch = branches[value];
      if (branch == null) invalid('Variant ${node.id} has no branch $value.');
      reached.add(node.id);
      return resolveVariantActivity(branch, selections, reached, {
        ...imposed,
        slotId: {...?imposed[slotId], lever: value},
      });
    case WarmupRamp():
      return node;
    case Effort():
      final extra = imposed[node.slotId];
      if (extra == null) return node;
      return node.withSettings({...node.settings, ...extra});
    case Rest() || AmrapPlacement():
      return node;
    case Sequence(:final items):
      return Sequence(node.id, [
        for (final c in items) walk(c),
      ], bout: node.bout);
    case Repeat(:final count, :final child, :final restBetweenSeconds):
      return Repeat.withBout(
        node.id,
        count,
        walk(child),
        restBetweenSeconds,
        bout: node.bout,
        restBetweenMaxSeconds: node.restBetweenMaxSeconds,
        restBetweenHardSeconds: node.restBetweenHardSeconds,
        restBetweenFailedSeconds: node.restBetweenFailedSeconds,
      );
    case TimeWindow(:final durationSeconds, :final child):
      return TimeWindow(node.id, durationSeconds, walk(child));
  }
}

/// A target worked out at session start: a share ([factor]) of the first
/// work set or of the set just before (same slot), or of a training max the
/// session's programme run keeps ([trainingMax]). Rounded down to the bound
/// instance's settings, else to [roundTo]; with [rounding] `nearest` to the
/// nearest multiple of [roundTo] (half up).
final class RelativeTarget {
  RelativeTarget(
    this.of,
    this.factor,
    this.roundTo, {
    this.trainingMax,
    this.rounding = 'down',
  }) {
    if (of != 'firstWork' && of != 'previous' && of != 'trainingMax')
      invalid('A relative target is of firstWork, previous or trainingMax.');
    if ((of == 'trainingMax') != (trainingMax != null))
      invalid('A relative target of trainingMax names one (and only then).');
    if (trainingMax != null)
      identifier({'trainingMax': trainingMax}, 'trainingMax');
    if (rounding != 'down' && rounding != 'nearest')
      invalid('Relative rounding is down or nearest.');
    if (factor.compareTo(Decimal.zero) <= 0 ||
        factor.compareTo(Decimal.parse('2')) > 0)
      invalid('A relative factor is above 0 and at most 2.');
    if (roundTo.value.compareTo(Decimal.zero) <= 0)
      invalid('A relative target rounds to a positive step.');
  }
  factory RelativeTarget.fromJson(Object? input) {
    final j = jsonObject(input, 'relative target');
    checkKeys(j, {'of', 'factor', 'roundTo', 'trainingMax', 'rounding'});
    return RelativeTarget(
      requiredString(j, 'of'),
      Decimal.parse(requiredString(j, 'factor')),
      Quantity.fromJson(j['roundTo']),
      trainingMax: j['trainingMax'] == null
          ? null
          : identifier(j, 'trainingMax'),
      rounding: j['rounding'] == null ? 'down' : requiredString(j, 'rounding'),
    );
  }

  /// `firstWork`, `previous` or `trainingMax`.
  final String of;
  final String? trainingMax;

  /// `down` (default) or `nearest`.
  final String rounding;
  final Decimal factor;
  final Quantity roundTo;

  /// [factor] × [reference], rounded down by [lower] when it gives a
  /// setting, else to [roundTo] in its unit.
  Quantity resolve(
    Quantity reference, {
    Quantity? Function(Quantity target)? lower,
  }) {
    if (reference.dimension != roundTo.dimension)
      invalid('A relative target rounds in the dimension of its reference.');
    final exact = reference.value * factor;
    final setting = rounding == 'nearest'
        ? null
        : lower?.call(Quantity(exact.toString(), reference.unit.name));
    if (setting != null) return setting;
    var n = exact.floorDivide(roundTo.value);
    if (rounding == 'nearest') {
      final rest = exact - roundTo.value * Decimal.parse('$n');
      if ((rest + rest).compareTo(roundTo.value) >= 0) n += 1;
    }
    return Quantity(
      (Decimal.parse(roundTo.enteredValue) * Decimal.parse('$n')).toString(),
      roundTo.enteredUnit.name,
    );
  }

  Map<String, Object?> toJson() => {
    'of': of,
    'trainingMax': ?trainingMax,
    'factor': factor.toString(),
    if (rounding != 'down') 'rounding': rounding,
    'roundTo': {
      'value': roundTo.enteredValue,
      'unit': roundTo.enteredUnit.name,
    },
  };
}

Map<String, RelativeTarget> relativeTargetsFromJson(Object? input) {
  final j = jsonObject(input, 'relative');
  return {
    for (final e in j.entries)
      identifier({'metric': e.key}, 'metric'): RelativeTarget.fromJson(e.value),
  };
}

/// A target effort: RPE from 1 to 10 in half points.
Decimal targetRpeFromJson(Object? value) {
  if (value is! String) invalid('Effort rpe is a decimal string.');
  final rpe = Decimal.parse(value);
  if (rpe.compareTo(Decimal.parse('1')) < 0 ||
      rpe.compareTo(Decimal.parse('10')) > 0 ||
      !(rpe * Decimal.parse('2')).isInteger)
    invalid('Effort rpe is 1 to 10 in half points.');
  return rpe;
}

final class Effort extends Activity {
  const Effort(super.id, this.slotId, [this.role = 'work', this.side])
    : targets = const {},
      maxEffortMetrics = const {},
      criteria = const {},
      settings = const {},
      targetRpe = null,
      relative = const {},
      maxEffortMinimums = const {};
  const Effort._all(
    super.id,
    this.slotId,
    this.role,
    this.side,
    this.targets,
    this.maxEffortMetrics,
    this.criteria,
    this.settings,
    this.targetRpe,
    this.relative,
    this.maxEffortMinimums,
  );

  /// The same effort with authored categorical settings overriding its
  /// slot's lever defaults.
  Effort withSettings(Map<String, String> settings) => Effort._all(
    id,
    slotId,
    role,
    side,
    targets,
    maxEffortMetrics,
    criteria,
    sortedSettings(settings),
    targetRpe,
    relative,
    maxEffortMinimums,
  );

  /// The same effort with a target effort (RPE on the 0–10 scale, where
  /// RPE 10 is 0 reps in reserve).
  Effort withTargetRpe(Decimal rpe) => Effort._all(
    id,
    slotId,
    role,
    side,
    targets,
    maxEffortMetrics,
    criteria,
    settings,
    rpe,
    relative,
    maxEffortMinimums,
  );

  /// The same effort with targets taken, at session start, from another set
  /// of its slot (metric → relation).
  Effort withRelative(Map<String, RelativeTarget> relative) {
    if (relative.isEmpty) invalid('Relative targets cannot be empty.');
    if (role == 'work' && relative.values.any((r) => r.of != 'trainingMax'))
      invalid(
        'Work sets are moved by progression; only warm-up, back-off and drop '
        'sets take relative targets (work sets may take a share of a '
        'training max).',
      );
    if (relative.keys.any(targets.containsKey))
      invalid('A metric cannot have both a target and a relative target.');
    return Effort._all(
      id,
      slotId,
      role,
      side,
      targets,
      maxEffortMetrics,
      criteria,
      settings,
      targetRpe,
      Map.unmodifiable(relative),
      maxEffortMinimums,
    );
  }

  /// Targets worked out at session start from another set (metric →
  /// relation), after progression and overrides.
  final Map<String, RelativeTarget> relative;

  /// The target effort as RPE 1–10 in half points, else null.
  final Decimal? targetRpe;

  /// The set's rating is at least one full point above [targetRpe]: harder
  /// than planned. Null without a target or a rating. A rating in reps in
  /// reserve reads as RPE 10 − RIR.
  bool? harderThanPlanned(SetObservations? o) {
    final target = targetRpe;
    if (target == null || o == null) return null;
    final rpe = o.rpe != null && o.rpeScale == '0-10'
        ? o.rpe
        : o.rir == null
        ? null
        : Decimal.parse('10') - o.rir!;
    if (rpe == null) return null;
    return rpe.compareTo(target + Decimal.parse('1')) >= 0;
  }

  /// Authored categorical settings (lever → value) over slot defaults.
  final Map<String, String> settings;
  Effort.withTargets(
    super.id,
    this.slotId,
    this.role,
    Metrics targets, [
    this.side,
  ]) : targets = Map.unmodifiable(targets),
       maxEffortMetrics = const {},
       criteria = const {},
       settings = const {},
       targetRpe = null,
       relative = const {},
       maxEffortMinimums = const {} {
    if (targets.isEmpty) invalid('Effort target overrides cannot be empty.');
  }
  Effort.withObjectives(
    super.id,
    this.slotId,
    this.role,
    Set<String> metrics, {
    Metrics targets = const {},
    this.side,
  }) : targets = Map.unmodifiable(targets),
       maxEffortMetrics = Set.unmodifiable(metrics),
       criteria = const {},
       settings = const {},
       targetRpe = null,
       relative = const {},
       maxEffortMinimums = const {} {
    if (metrics.isEmpty || metrics.length > 100)
      invalid('Objectives need 1 to 100 metrics.');
    for (final key in metrics) identifier({'metric': key}, 'metric');
    if (targets.keys.any(metrics.contains))
      invalid(
        'A max-effort metric cannot also have an effort target override.',
      );
  }
  Effort.withCriteria(
    super.id,
    this.slotId,
    this.role,
    Map<String, NumericObjective> objectives, {
    Metrics targets = const {},
    this.side,
  }) : targets = Map.unmodifiable(targets),
       maxEffortMetrics = Set.unmodifiable(
         objectives.entries
             .where((e) => e.value.mode == 'maxEffort')
             .map((e) => e.key),
       ),
       criteria = Map.unmodifiable(
         Map.fromEntries(
           objectives.entries.where((e) => e.value.mode != 'maxEffort'),
         ),
       ),
       settings = const {},
       targetRpe = null,
       relative = const {},
       maxEffortMinimums = Map.unmodifiable({
         for (final e in objectives.entries)
           if (e.value.mode == 'maxEffort' && e.value.lower != null)
             e.key: e.value.lower!,
       }) {
    if (objectives.isEmpty || objectives.length > 100)
      invalid('Objectives need 1 to 100 metrics.');
    for (final key in objectives.keys) identifier({'metric': key}, 'metric');
    if (targets.keys.any(maxEffortMetrics.contains))
      invalid(
        'A max-effort metric cannot also have an effort target override.',
      );
    if (targets.keys.any((key) => criteria[key]?.mode == 'observe'))
      invalid(
        'An observation metric cannot also have an effort target override.',
      );
  }
  final Metrics targets;
  final Set<String> maxEffortMetrics;
  final Map<String, NumericObjective> criteria;

  /// "6+": the least an as-many-as-possible set should reach (metric →
  /// repetitions); a set below it fell short.
  final Map<String, Quantity> maxEffortMinimums;
  Map<String, Object?> get objectivesJson => {
    ...maxEffortObjectivesToJson(maxEffortMetrics, maxEffortMinimums),
    ...numericObjectivesToJson(criteria),
  };

  /// Authored overrides retain metric ownership and the slot's dimensions.
  Metrics resolveTargets(Metrics defaults) {
    for (final entry in targets.entries) {
      if (defaults[entry.key]?.dimension != entry.value.dimension)
        invalid('Effort overrides must name compatible slot target metrics.');
    }
    for (final entry in criteria.entries) {
      final quantity = targets[entry.key] ?? defaults[entry.key];
      if (quantity != null && quantity.dimension != entry.value.unit.dimension)
        invalid('Objective and target dimensions must match.');
      if (entry.value.mode == 'observe' && targets.containsKey(entry.key))
        invalid(
          'An observation metric cannot also have an effort target override.',
        );
    }
    for (final key in maxEffortMetrics) {
      if (defaults[key] != null && defaults[key]!.dimension != Dimension.count)
        invalid('Max-effort repetitions require a compatible count metric.');
    }
    return Map.unmodifiable({
      for (final entry in {...defaults, ...targets}.entries)
        if (!maxEffortMetrics.contains(entry.key) &&
            criteria[entry.key]?.mode != 'observe')
          entry.key: entry.value,
    });
  }

  final String slotId;
  final String role;

  /// Optional unilateral side; absent means the effort is not side-specific.
  final String? side;
  @override
  Map<String, Object?> toJson() => {
    'type': 'effort',
    'id': id,
    'slot': slotId,
    'role': role,
    if (side != null) 'side': side,
    if (settings.isNotEmpty) 'settings': settings,
    if (targetRpe != null) 'rpe': targetRpe.toString(),
    if (relative.isNotEmpty)
      'relative': {for (final e in relative.entries) e.key: e.value.toJson()},
    if (targets.isNotEmpty) 'targets': metricsToJson(targets),
    if (maxEffortMetrics.isNotEmpty || criteria.isNotEmpty)
      'objectives': objectivesJson,
  };
}

final class Rest extends Activity {
  const Rest(super.id, int durationSeconds, [this.maxDurationSeconds])
    : durationSeconds = durationSeconds,
      hardSeconds = null,
      failedSeconds = null,
      isManual = false;
  const Rest.withOutcomes(
    super.id,
    int durationSeconds,
    this.maxDurationSeconds, {
    this.hardSeconds,
    this.failedSeconds,
  }) : durationSeconds = durationSeconds,
       isManual = false;
  const Rest.manual(super.id)
    : durationSeconds = null,
      maxDurationSeconds = null,
      hardSeconds = null,
      failedSeconds = null,
      isManual = true;

  /// The rest suggested after a hard set (rated a point or more above its
  /// target effort) and after a failed set (short of its target); null
  /// uses [durationSeconds].
  final int? hardSeconds, failedSeconds;

  /// The authored lengths in seconds: normal, hard, failed (when given).
  bool get hasOutcomes => hardSeconds != null || failedSeconds != null;

  /// The authored rest, or the minimum of a rest range.
  final int? durationSeconds;

  /// The end of an authored rest range ("2–3 minutes"), when declared.
  final int? maxDurationSeconds;
  final bool isManual;
  @override
  Map<String, Object?> toJson() => {
    'type': 'rest',
    'id': id,
    if (isManual) 'manual': true else 'durationSeconds': durationSeconds,
    if (maxDurationSeconds != null) 'maxDurationSeconds': maxDurationSeconds,
    'hardSeconds': ?hardSeconds,
    'failedSeconds': ?failedSeconds,
  };
}

final class Sequence extends Activity {
  Sequence(super.id, List<Activity> children, {this.bout = false})
    : items = List.unmodifiable(children);
  final List<Activity> items;

  /// Marks the group as one parent bout (drop set, cluster, rest-pause):
  /// reports count it once, separately from its child efforts.
  final bool bout;
  @override
  Iterable<Activity> get children => items;
  @override
  Map<String, Object?> toJson() => {
    'type': 'sequence',
    'id': id,
    if (bout) 'bout': true,
    'children': [for (final item in items) item.toJson()],
  };
}

final class Repeat extends Activity {
  const Repeat(super.id, this.count, this.child, [this.restBetweenSeconds = 0])
    : bout = false,
      restBetweenMaxSeconds = null,
      restBetweenHardSeconds = null,
      restBetweenFailedSeconds = null;
  const Repeat.withBout(
    super.id,
    this.count,
    this.child,
    this.restBetweenSeconds, {
    required this.bout,
    this.restBetweenMaxSeconds,
    this.restBetweenHardSeconds,
    this.restBetweenFailedSeconds,
  });

  /// Rest suggested between rounds after a hard or failed set.
  final int? restBetweenHardSeconds, restBetweenFailedSeconds;

  /// The rest between rounds as a rest of its own.
  Rest get betweenRest => Rest.withOutcomes(
    'between',
    restBetweenSeconds,
    restBetweenMaxSeconds,
    hardSeconds: restBetweenHardSeconds,
    failedSeconds: restBetweenFailedSeconds,
  );
  final int count;
  final Activity child;
  final int restBetweenSeconds;

  /// The end of a between-round rest range, when declared.
  final int? restBetweenMaxSeconds;

  /// The whole repeat (every iteration) is one parent bout, e.g. a cluster.
  final bool bout;
  @override
  Iterable<Activity> get children => [child];
  @override
  Map<String, Object?> toJson() => {
    'type': 'repeat',
    'id': id,
    if (bout) 'bout': true,
    'count': count,
    'child': child.toJson(),
    'restBetweenSeconds': restBetweenSeconds,
    if (restBetweenMaxSeconds != null)
      'restBetweenMaxSeconds': restBetweenMaxSeconds,
    'restBetweenHardSeconds': ?restBetweenHardSeconds,
    'restBetweenFailedSeconds': ?restBetweenFailedSeconds,
  };
}

final class TimeWindow extends Activity {
  const TimeWindow(super.id, this.durationSeconds, this.child);
  final int durationSeconds;
  final Activity child;
  @override
  Iterable<Activity> get children => [child];
  @override
  Map<String, Object?> toJson() => {
    'type': 'window',
    'id': id,
    'durationSeconds': durationSeconds,
    'child': child.toJson(),
  };
}

/// Places one authored AMRAP block of the workout in the finite plan. It is a
/// single traversal occurrence with no sets; the block runs in its own repeat
/// checkpoint, and traversal moves past it only once that block is finished.
final class AmrapPlacement extends Activity {
  const AmrapPlacement(super.id, this.amrapId);
  final String amrapId;
  @override
  Map<String, Object?> toJson() => {
    'type': 'amrap',
    'id': id,
    'amrapId': amrapId,
  };
}

/// Warm-up sets generated at session start from that day's first work set
/// of [slotId] (its suggested weight after progression, overrides and
/// derived plans): by percentages of it, from a start weight in fixed
/// steps up to it (the number of sets follows the weight), or from a start
/// weight in a fixed number of even steps. Weights round down to the bound
/// instance's settings, else to [roundTo]; reps never drop below one. The
/// generated sets are frozen in the session; until then the node expands
/// to nothing.
final class WarmupRamp extends Activity {
  WarmupRamp(
    super.id,
    this.slotId,
    this.scheme, {
    required this.roundTo,
    this.restSeconds,
  }) {
    if (roundTo.dimension != Dimension.mass ||
        roundTo.value.compareTo(Decimal.zero) <= 0)
      invalid('Warm-up roundTo is a positive mass.');
    if (restSeconds != null && (restSeconds! < 1 || restSeconds! > 86400))
      invalid('Warm-up restSeconds is 1 to 86400.');
  }

  factory WarmupRamp.fromJson(Map<String, Object?> json) {
    checkKeys(json, {'id', 'type', 'slot', 'scheme', 'roundTo', 'restSeconds'});
    final rest = json['restSeconds'];
    if (rest != null && rest is! int) invalid('restSeconds is an integer.');
    return WarmupRamp(
      identifier(json, 'id'),
      identifier(json, 'slot'),
      WarmupScheme.fromJson(json['scheme']),
      roundTo: Quantity.fromJson(json['roundTo']),
      restSeconds: rest as int?,
    );
  }

  final String slotId;
  final WarmupScheme scheme;
  final Quantity roundTo;
  final int? restSeconds;

  /// The warm-up sets for a first work set of [work], rounding each weight
  /// down with [lower] (the bound instance's nearest lower setting) when
  /// it gives one, else to [roundTo].
  List<WarmupStep> steps(
    Quantity work, {
    Quantity? Function(Quantity target)? lower,
  }) {
    if (work.dimension != Dimension.mass) invalid('Warm-ups need a mass.');
    final raw = scheme.weights(work.value);
    return [
      for (final (i, (mass, reps)) in raw.indexed)
        WarmupStep(_round(mass, lower), Quantity('$reps', 'rep'), i),
    ];
  }

  Quantity _round(Decimal kg, Quantity? Function(Quantity)? lower) {
    final exact = Quantity(kg.toString(), 'kg');
    final setting = lower?.call(exact);
    if (setting != null) return setting;
    final n = kg.floorDivide(roundTo.value);
    final entered = Decimal.parse(roundTo.enteredValue);
    return Quantity(
      (entered * Decimal.parse('$n')).toString(),
      roundTo.enteredUnit.name,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': 'warmup',
    'id': id,
    'slot': slotId,
    'scheme': scheme.toJson(),
    'roundTo': {
      'value': roundTo.enteredValue,
      'unit': roundTo.enteredUnit.name,
    },
    'restSeconds': ?restSeconds,
  };
}

/// One generated warm-up set.
final class WarmupStep {
  const WarmupStep(this.mass, this.reps, this.index);
  factory WarmupStep.fromJson(Object? input, int index) {
    final j = jsonObject(input, 'warm-up set');
    checkKeys(j, {'mass', 'reps'});
    final mass = Quantity.fromJson(j['mass']);
    final reps = Quantity.fromJson(j['reps']);
    if (mass.dimension != Dimension.mass || reps.dimension != Dimension.count)
      invalid('A warm-up set has a mass and repetitions.');
    if (reps.value.compareTo(Decimal.parse('1')) < 0)
      invalid('A warm-up set has at least one repetition.');
    return WarmupStep(mass, reps, index);
  }
  final Quantity mass, reps;
  final int index;
  Map<String, Object?> toJson() => {
    'mass': mass.toJson(),
    'reps': reps.toJson(),
  };
}

/// How warm-up weights follow from the first work set (canonical kg).
sealed class WarmupScheme {
  const WarmupScheme();
  factory WarmupScheme.fromJson(Object? input) {
    final j = jsonObject(input, 'warm-up scheme');
    int count(String key, {int min = 1, int max = 1000}) {
      final v = j[key];
      if (v is! int || v < min || v > max)
        invalid('Warm-up $key is an integer from $min to $max.');
      return v;
    }

    int? drop() => j.containsKey('repsDrop') ? count('repsDrop') : null;
    Quantity mass(String key) {
      final q = Quantity.fromJson(j[key]);
      if (q.dimension != Dimension.mass) invalid('Warm-up $key is a mass.');
      return q;
    }

    switch (j['mode']) {
      case 'percent':
        checkKeys(j, {'mode', 'steps'});
        final raw = j['steps'];
        if (raw is! List || raw.isEmpty || raw.length > 20)
          invalid('Percentage warm-ups have 1 to 20 sets.');
        return PercentWarmup([
          for (final s in raw)
            () {
              final m = jsonObject(s, 'warm-up step');
              checkKeys(m, {'reps', 'percent'});
              final reps = m['reps'];
              if (reps is! int || reps < 1 || reps > 1000)
                invalid('Warm-up reps are 1 to 1000.');
              final p = Decimal.parse(requiredString(m, 'percent'));
              if (p.compareTo(Decimal.zero) <= 0 ||
                  p.compareTo(Decimal.parse('100')) >= 0)
                invalid('Warm-up percentages are above 0 and below 100.');
              return (reps: reps, percent: p);
            }(),
        ]);
      case 'increment':
        checkKeys(j, {'mode', 'start', 'step', 'reps', 'repsDrop'});
        final step = mass('step');
        if (step.value.compareTo(Decimal.zero) <= 0)
          invalid('Warm-up step is positive.');
        return IncrementWarmup(mass('start'), step, count('reps'), drop());
      case 'count':
        checkKeys(j, {'mode', 'start', 'sets', 'reps', 'repsDrop'});
        return CountWarmup(
          mass('start'),
          count('sets', max: 20),
          count('reps'),
          drop(),
        );
      default:
        invalid('Warm-up mode is percent, increment or count.');
    }
  }

  /// (kg, reps) per set for a first work set of [work] kg.
  List<(Decimal, int)> weights(Decimal work);
  Map<String, Object?> toJson();

  static int reps(int first, int? drop, int i) {
    final r = first - (drop ?? 0) * i;
    return r < 1 ? 1 : r;
  }
}

/// Sets of reps at percentages of the first work set.
final class PercentWarmup extends WarmupScheme {
  const PercentWarmup(this.steps);
  final List<({int reps, Decimal percent})> steps;
  @override
  List<(Decimal, int)> weights(Decimal work) => [
    for (final s in steps) ((work * s.percent).dividedByInt(100), s.reps),
  ];
  @override
  Map<String, Object?> toJson() => {
    'mode': 'percent',
    'steps': [
      for (final s in steps) {'reps': s.reps, 'percent': s.percent.toString()},
    ],
  };
}

Map<String, Object?> _massJson(Quantity q) => {
  'value': q.enteredValue,
  'unit': q.enteredUnit.name,
};

/// From [start] in steps of [step], every weight below the work set: the
/// number of sets follows the working weight (at most 50).
final class IncrementWarmup extends WarmupScheme {
  const IncrementWarmup(this.start, this.step, this.reps, this.repsDrop);
  final Quantity start, step;
  final int reps;
  final int? repsDrop;
  @override
  List<(Decimal, int)> weights(Decimal work) {
    final out = <(Decimal, int)>[];
    var w = start.value;
    while (w.compareTo(work) < 0 && out.length < 50) {
      out.add((w, WarmupScheme.reps(reps, repsDrop, out.length)));
      w = w + step.value;
    }
    return out;
  }

  @override
  Map<String, Object?> toJson() => {
    'mode': 'increment',
    'start': _massJson(start),
    'step': _massJson(step),
    'reps': reps,
    'repsDrop': ?repsDrop,
  };
}

/// [sets] sets from [start] in even steps towards the work set: start +
/// i × (work − start) / sets. None when the work set is not above start.
final class CountWarmup extends WarmupScheme {
  const CountWarmup(this.start, this.sets, this.reps, this.repsDrop);
  final Quantity start;
  final int sets, reps;
  final int? repsDrop;
  @override
  List<(Decimal, int)> weights(Decimal work) {
    if (work.compareTo(start.value) <= 0) return const [];
    final gap = work - start.value;
    return [
      for (var i = 0; i < sets; i++)
        (
          start.value + (gap * Decimal.parse('$i')).dividedByInt(sets),
          WarmupScheme.reps(reps, repsDrop, i),
        ),
    ];
  }

  @override
  Map<String, Object?> toJson() => {
    'mode': 'count',
    'start': _massJson(start),
    'sets': sets,
    'reps': reps,
    'repsDrop': ?repsDrop,
  };
}

/// The plan with each warm-up ramp replaced by its generated sets: a
/// sequence of warm-up efforts `w1`, `w2`, ... (with rests `r1`, ...
/// between them when the ramp has a rest). Ramps without generated sets
/// expand to nothing.
Activity resolveWarmupActivity(
  Activity node,
  Map<String, List<WarmupStep>> ramps,
  String Function(String slotId) massMetric,
  String Function(String slotId) repsMetric,
) {
  Activity walk(Activity n) => switch (n) {
    WarmupRamp() => Sequence(n.id, [
      for (final s in ramps[n.id] ?? const <WarmupStep>[]) ...[
        if (s.index > 0 && n.restSeconds != null)
          Rest('r${s.index}', n.restSeconds!),
        Effort.withTargets('w${s.index + 1}', n.slotId, 'warmup', {
          massMetric(n.slotId): s.mass,
          repsMetric(n.slotId): s.reps,
        }),
      ],
    ]),
    Sequence(:final items) => Sequence(n.id, [
      for (final c in items) walk(c),
    ], bout: n.bout),
    _ => n,
  };
  return walk(node);
}

/// Traversal kind of one occurrence: effort, rest or amrap.
String occurrenceKind(Activity activity) => switch (activity) {
  Rest() => 'rest',
  AmrapPlacement() => 'amrap',
  _ => 'effort',
};

final class ActivityOccurrence {
  const ActivityOccurrence(this.id, this.activity);
  final String id;
  final Activity activity;
}

/// Structural group bounds in the finite occurrence stream. A repeat iteration
/// contains its child, while between-round rest belongs to the enclosing repeat.
final class ActivityGroupOccurrence {
  const ActivityGroupOccurrence(
    this.path,
    this.start,
    this.end, {
    this.windowDurationSeconds,
  });
  final String path;
  final int start, end;

  /// Authored duration for a window; this is not a running deadline.
  final int? windowDurationSeconds;
  bool contains(int cursor) => start <= cursor && cursor < end;
  Map<String, Object?> toJson() => {
    'path': path,
    'start': start,
    'end': end,
    if (windowDurationSeconds != null)
      'windowDurationSeconds': windowDurationSeconds,
  };
}

List<ActivityGroupOccurrence> activityGroups(
  Activity root, {
  int? containing,
  Set<String>? paths,
}) {
  final groups = <ActivityGroupOccurrence>[];
  var cursor = 0;
  void add(String path, int start, int end, {int? windowDurationSeconds}) {
    if ((containing == null || start <= containing && containing < end) &&
        (paths == null || paths.contains(path))) {
      if (groups.length >= 10000)
        invalid('Activity group selection exceeds 10000 groups.');
      groups.add(
        ActivityGroupOccurrence(
          path,
          start,
          end,
          windowDurationSeconds: windowDurationSeconds,
        ),
      );
    }
  }

  void walk(Activity node, String prefix) {
    final path = prefix.isEmpty ? node.id : '$prefix/${node.id}';
    final start = cursor;
    switch (node) {
      case Effort() || Rest() || AmrapPlacement():
        if (++cursor > 10000)
          invalid('Activity traversal exceeds 10000 occurrences.');
        return;
      case WarmupRamp():
        return;
      case Sequence(:final items):
        for (final child in items) walk(child, path);
      case Repeat(:final count, :final child, :final restBetweenSeconds):
        for (var i = 0; i < count; i++) {
          final round = cursor;
          walk(child, '$path[$i]');
          add('$path[$i]', round, cursor);
          if (i + 1 < count && restBetweenSeconds > 0 && ++cursor > 10000)
            invalid('Activity traversal exceeds 10000 occurrences.');
        }
      case TimeWindow(:final child, :final durationSeconds):
        walk(child, path);
        add(path, start, cursor, windowDurationSeconds: durationSeconds);
        return;
      case Variant():
        throw unresolvedVariant();
    }
    add(path, start, cursor);
  }

  walk(root, '');
  return List.unmodifiable(groups);
}
