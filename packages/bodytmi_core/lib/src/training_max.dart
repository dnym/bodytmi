import 'errors.dart';
import 'instant.dart';
import 'quantity.dart';

/// A training max a programme declares: a reference value per run (for
/// example 90% of a lift's one-rep max) that sets are a share of, through
/// relative targets `{of: trainingMax, trainingMax: id, factor}`.
///
/// Each run starts at [initial]; later values are explicit entries of the
/// run's chain ([TrainingMaxEntry]). An optional [rule] says how one
/// finalized session moves it: by rep bands of one set.
final class TrainingMaxDeclaration {
  TrainingMaxDeclaration({this.name, required this.initial, this.rule}) {
    if (name != null && (name!.trim().isEmpty || name!.length > 200))
      invalid('A training max name is nonempty, at most 200 characters.');
    if (initial.value.compareTo(Decimal.zero) <= 0)
      invalid('A training max starts above zero.');
    if (rule case final r?
        when r.increments.any((i) => i.dimension != initial.dimension))
      invalid('Training max increments are in its dimension.');
  }

  factory TrainingMaxDeclaration.fromJson(Object? input) {
    final j = jsonObject(input, 'training max');
    checkKeys(j, {'name', 'initial', 'rule'});
    return TrainingMaxDeclaration(
      name: j['name'] == null ? null : requiredString(j, 'name'),
      initial: Quantity.fromJson(j['initial']),
      rule: j['rule'] == null ? null : TrainingMaxRule.fromJson(j['rule']),
    );
  }

  final String? name;
  final Quantity initial;
  final TrainingMaxRule? rule;

  Map<String, Object?> toJson() => {
    'name': ?name,
    'initial': enteredJson(initial),
    if (rule != null) 'rule': rule!.toJson(),
  };
}

/// How a session of programme day [day] moves a training max: work set
/// [workSet] (1-based; default the last) of [slot], typically an
/// as-many-as-possible set, is read in
/// [metric], and the band with the highest minimum it reaches gives the
/// increment (zero allowed). Bands start at zero, so every result has one.
final class TrainingMaxRule {
  TrainingMaxRule({
    required this.day,
    required this.slot,
    required this.metric,
    required List<TrainingMaxBand> bands,
    this.workSet,
  }) : bands = List.unmodifiable(bands) {
    if (workSet != null && (workSet! < 1 || workSet! > 10000))
      invalid('A training max rule reads work set 1 to 10000.');
    identifier({'day': day}, 'day');
    identifier({'slot': slot}, 'slot');
    identifier({'metric': metric}, 'metric');
    if (bands.isEmpty || bands.length > 100)
      invalid('A training max rule has 1 to 100 bands.');
    if (bands.first.minimum.value.compareTo(Decimal.zero) != 0)
      invalid('The first training max band starts at zero.');
    for (var i = 1; i < bands.length; i++) {
      if (bands[i].minimum.dimension != bands.first.minimum.dimension ||
          bands[i].minimum.compareTo(bands[i - 1].minimum) <= 0)
        invalid('Training max band minimums rise in one dimension.');
    }
    if (bands.any(
      (b) => b.increment.dimension != bands.first.increment.dimension,
    ))
      invalid('Training max band increments share one dimension.');
  }

  factory TrainingMaxRule.fromJson(Object? input) {
    final j = jsonObject(input, 'training max rule');
    checkKeys(j, {'day', 'slot', 'metric', 'bands', 'workSet'});
    final workSet = j['workSet'];
    if (workSet != null && workSet is! int)
      invalid('workSet must be an integer.');
    return TrainingMaxRule(
      workSet: workSet as int?,
      day: identifier(j, 'day'),
      slot: identifier(j, 'slot'),
      metric: identifier(j, 'metric'),
      bands: [
        for (final b in jsonList(j, 'bands')) TrainingMaxBand.fromJson(b),
      ],
    );
  }

  final String day, slot, metric;
  final List<TrainingMaxBand> bands;
  final int? workSet;

  Iterable<Quantity> get increments => bands.map((b) => b.increment);

  /// The band [observed] reaches (the highest minimum at or below it).
  TrainingMaxBand bandFor(Quantity observed) {
    if (observed.dimension != bands.first.minimum.dimension)
      invalid('The observed result is not in the band dimension.');
    return bands.lastWhere((b) => b.minimum.compareTo(observed) <= 0);
  }

  Map<String, Object?> toJson() => {
    'day': day,
    'slot': slot,
    'metric': metric,
    'workSet': ?workSet,
    'bands': [for (final b in bands) b.toJson()],
  };
}

final class TrainingMaxBand {
  TrainingMaxBand(this.minimum, this.increment);
  factory TrainingMaxBand.fromJson(Object? input) {
    final j = jsonObject(input, 'training max band');
    checkKeys(j, {'minimum', 'increment'});
    return TrainingMaxBand(
      Quantity.fromJson(j['minimum']),
      Quantity.fromJson(j['increment']),
    );
  }
  final Quantity minimum, increment;
  Map<String, Object?> toJson() => {
    'minimum': enteredJson(minimum),
    'increment': enteredJson(increment),
  };
}

Map<String, TrainingMaxDeclaration> trainingMaxesFromJson(Object? input) {
  final j = jsonObject(input, 'trainingMaxes');
  if (j.isEmpty || j.length > 64)
    invalid('A programme declares 1 to 64 training maxes when it has any.');
  final keys = j.keys.toList()..sort();
  return {
    for (final k in keys)
      identifier({'trainingMax': k}, 'trainingMax'):
          TrainingMaxDeclaration.fromJson(j[k]),
  };
}

/// One value of a run's training max chain. [sequence] counts from 1 (0 is
/// the programme's declared initial value). A `session` entry applies the
/// declaration's rule to the named set of a finalized session, once; a
/// `manual` entry sets a value explicitly (lowering it after a stall, say).
final class TrainingMaxEntry {
  TrainingMaxEntry({
    required this.runId,
    required this.track,
    required this.sequence,
    required this.value,
    required this.at,
    required this.origin,
    this.sessionId,
    this.setId,
    this.observed,
    this.increment,
    this.reason,
  }) {
    identifier({'runId': runId}, 'runId');
    identifier({'trainingMax': track}, 'trainingMax');
    if (sequence < 1) invalid('Training max entries count from one.');
    if (value.value.compareTo(Decimal.zero) <= 0)
      invalid('A training max stays above zero.');
    if (origin == 'session') {
      if (sessionId == null ||
          setId == null ||
          observed == null ||
          increment == null)
        invalid('A session entry names its session, set, result and step.');
      identifier({'sessionId': sessionId}, 'sessionId');
    } else if (origin == 'manual') {
      if (sessionId != null ||
          setId != null ||
          observed != null ||
          increment != null)
        invalid('A manual training max entry names no session.');
    } else {
      invalid('A training max entry is from a session or manual.');
    }
    if (reason != null && (reason!.trim().isEmpty || reason!.length > 4000))
      invalid('A training max reason is nonempty, at most 4000 characters.');
  }

  factory TrainingMaxEntry.fromJson(Object? input) {
    final j = jsonObject(input, 'training max entry');
    checkKeys(j, {
      'schemaVersion',
      'runId',
      'trainingMax',
      'sequence',
      'value',
      'at',
      'origin',
      'sessionId',
      'setId',
      'observed',
      'increment',
      'reason',
    });
    if (j['schemaVersion'] != 1)
      invalid('Unsupported training max entry version.');
    final sequence = j['sequence'];
    if (sequence is! int) invalid('sequence must be an integer.');
    return TrainingMaxEntry(
      runId: identifier(j, 'runId'),
      track: identifier(j, 'trainingMax'),
      sequence: sequence,
      value: Quantity.fromJson(j['value']),
      at: parseInstant(j['at'], 'at'),
      origin: requiredString(j, 'origin'),
      sessionId: j['sessionId'] == null ? null : identifier(j, 'sessionId'),
      setId: j['setId'] == null ? null : requiredString(j, 'setId'),
      observed: j['observed'] == null ? null : Quantity.fromJson(j['observed']),
      increment: j['increment'] == null
          ? null
          : Quantity.fromJson(j['increment']),
      reason: j['reason'] == null ? null : requiredString(j, 'reason'),
    );
  }

  final String runId, track, origin;
  final int sequence;
  final Quantity value;
  final DateTime at;
  final String? sessionId, setId, reason;
  final Quantity? observed, increment;

  /// Diet-record identity of the chain this entry belongs to.
  String get chainId => trainingMaxChainId(runId, track);

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'runId': runId,
    'trainingMax': track,
    'sequence': sequence,
    'value': enteredJson(value),
    'at': formatInstant(at, 0),
    'origin': origin,
    'sessionId': ?sessionId,
    'setId': ?setId,
    if (observed != null) 'observed': enteredJson(observed!),
    if (increment != null) 'increment': enteredJson(increment!),
    'reason': ?reason,
  };
}

String trainingMaxChainId(String runId, String track) {
  final id = '${runId}__$track';
  return identifier({'trainingMax': id}, 'trainingMax');
}

/// The training max value a session's targets were computed from:
/// [sequence] 0 is the programme's initial value.
final class TrainingMaxInput {
  TrainingMaxInput(this.value, this.sequence) {
    if (sequence < 0) invalid('A training max input sequence is not negative.');
  }
  factory TrainingMaxInput.fromJson(Object? input) {
    final j = jsonObject(input, 'training max input');
    checkKeys(j, {'value', 'sequence'});
    final sequence = j['sequence'];
    if (sequence is! int) invalid('sequence must be an integer.');
    return TrainingMaxInput(Quantity.fromJson(j['value']), sequence);
  }
  final Quantity value;
  final int sequence;
  Map<String, Object?> toJson() => {
    'value': enteredJson(value),
    'sequence': sequence,
  };
}

/// A quantity as entered: {value, unit}.
Map<String, Object?> enteredJson(Quantity q) => {
  'value': q.enteredValue,
  'unit': q.enteredUnit.name,
};
