import 'errors.dart';
import 'numeric_scale.dart';
import 'quantity.dart';

/// Vector double progression: change every prescribed set together, not just the
/// last set. This is a proposal; approval/application still belongs to storage.
final class DoubleProgressionProposal {
  DoubleProgressionProposal(
    this.outcome,
    this.reason,
    List<Metrics> nextSets,
    this.failedSessions,
  ) : nextSets = List.unmodifiable([
        for (final set in nextSets) Map<String, Quantity>.unmodifiable(set),
      ]);
  final String outcome;
  final String reason;
  final List<Metrics> nextSets;
  final int failedSessions;
  Map<String, Object?> toJson() => {
    'outcome': outcome,
    'reason': reason,
    'nextSets': [for (final set in nextSets) metricsToJson(set)],
    'nextState': {'failedSessions': failedSessions},
    'requiresAcceptance': true,
  };
}

final class DoubleProgressionRule {
  DoubleProgressionRule._(
    this.objective,
    this.lever,
    this.lower,
    this.upper,
    this.objectiveStep,
    this.leverStep,
    this.maximumLever,
    this.deloadAfter,
    this.deloadFactor,
    this.deloads,
    this.equipmentStep,
    this.equipmentMaximum,
  );

  factory DoubleProgressionRule.fromJson(Object? input) {
    final json = jsonObject(input, 'double-progression rule');
    checkKeys(json, {
      'objective',
      'lever',
      'lower',
      'upper',
      'objectiveStep',
      'leverStep',
      'maximumLever',
      'deloadAfter',
      'deloadPercent',
      'deload',
      'equipmentStep',
      'equipmentMaximum',
    });
    bool marker(String key) {
      final v = json[key] ?? false;
      if (v is! bool) invalid('$key must be a boolean.');
      return v;
    }

    final equipmentStep = marker('equipmentStep');
    final equipmentMaximum = marker('equipmentMaximum');
    if (equipmentMaximum && json['maximumLever'] != null)
      invalid('equipmentMaximum replaces maximumLever; supply only one.');
    // deload:false never proposes a deload; failures are still counted.
    final deload = json['deload'] ?? true;
    if (deload is! bool) invalid('deload must be a boolean.');
    if (!deload &&
        (json.containsKey('deloadAfter') || json.containsKey('deloadPercent')))
      invalid('A rule without deload takes no deloadAfter or deloadPercent.');
    final objective = identifier(json, 'objective');
    final lever = identifier(json, 'lever');
    if (objective == lever)
      invalid('Objective and lever must be distinct metrics.');
    final lower = Quantity.fromJson(json['lower']);
    final upper = Quantity.fromJson(json['upper']);
    final objectiveStep = Quantity.fromJson(json['objectiveStep']);
    final leverStep = Quantity.fromJson(json['leverStep']);
    if (lower.compareTo(upper) > 0 ||
        objectiveStep.dimension != lower.dimension ||
        lower.value.compareTo(Decimal.zero) <= 0 ||
        objectiveStep.value.compareTo(Decimal.zero) < 0 ||
        leverStep.value.compareTo(Decimal.zero) <= 0 ||
        leverStep.dimension == Dimension.count) {
      invalid('Invalid double-progression range or increments.');
    }
    final maximum = json['maximumLever'] == null
        ? null
        : Quantity.fromJson(json['maximumLever']);
    if (maximum != null && maximum.dimension != leverStep.dimension)
      invalid('Lever bound dimension mismatch.');
    final after = json['deloadAfter'] ?? 3;
    if (after is! int || after < 1) invalid('deloadAfter must be positive.');
    final percentText = json['deloadPercent'] ?? '10';
    if (percentText is! String)
      invalid('deloadPercent must be a decimal string.');
    final percent = Decimal.parse(percentText);
    if (percent.compareTo(Decimal.zero) <= 0 ||
        percent.compareTo(Decimal.parse('100')) >= 0)
      invalid('deloadPercent must be between 0 and 100.');
    return DoubleProgressionRule._(
      objective,
      lever,
      lower,
      upper,
      objectiveStep,
      leverStep,
      maximum,
      after,
      Decimal.parse('1') - percent * Decimal.parse('0.01'),
      deload,
      equipmentStep,
      equipmentMaximum,
    );
  }

  final String objective;
  final String lever;
  final Quantity lower;
  final Quantity upper;
  final Quantity objectiveStep;
  final Quantity leverStep;
  final Quantity? maximumLever;
  final int deloadAfter;
  final Decimal deloadFactor;

  /// False: failed sessions are counted but a deload is never proposed.
  final bool deloads;

  /// True: where the equipment used has known positions (plate totals or
  /// selector markings), a lever increase moves to its next position and a
  /// deload to a position at or under the reduced value; [leverStep] is the
  /// step wherever no such equipment is known.
  final bool equipmentStep;

  /// True: the highest position of the equipment used bounds the lever.
  final bool equipmentMaximum;

  bool get usesEquipment => equipmentStep || equipmentMaximum;

  DoubleProgressionProposal evaluate({
    required List<Metrics> currentSets,
    required List<Metrics?> results,
    int failedSessions = 0,
    NumericScale? positions,
  }) {
    if (positions != null && positions.unit.dimension != leverStep.dimension)
      invalid('The equipment positions do not measure the lever.');
    final scale = equipmentStep ? positions : null;
    final maximum = equipmentMaximum && positions != null
        ? positions.ticks.last.quantity
        : maximumLever;
    if (currentSets.isEmpty ||
        results.length != currentSets.length ||
        failedSessions < 0) {
      invalid(
        'Provide one result (or null) per prescribed set and valid state.',
      );
    }
    for (final set in currentSets) {
      final target = set[objective];
      final difficulty = set[lever];
      if (target == null ||
          difficulty == null ||
          target.dimension != lower.dimension ||
          difficulty.dimension != leverStep.dimension ||
          target.compareTo(lower) < 0 ||
          target.compareTo(upper) > 0) {
        invalid(
          'Current sets need a compatible lever and objective inside the range.',
        );
      }
    }
    DoubleProgressionProposal proposal(
      String outcome,
      String reason,
      List<Metrics> sets,
      int failures,
    ) => DoubleProgressionProposal(outcome, reason, sets, failures);
    var missing = false;
    var changedSetup = false;
    for (var i = 0; i < results.length; i++) {
      final result = results[i];
      if (result == null ||
          result[objective] == null ||
          result[lever] == null) {
        missing = true;
        continue;
      }
      if (result[objective]!.dimension != lower.dimension ||
          result[lever]!.dimension != leverStep.dimension) {
        invalid('Result dimensions do not match the prescription.');
      }
      if (result[lever]!.compareTo(currentSets[i][lever]!) != 0)
        changedSetup = true;
    }
    if (missing)
      return proposal(
        'unknown',
        'Required confirmed work is missing; no penalty.',
        currentSets,
        failedSessions,
      );
    if (changedSetup)
      return proposal(
        'review',
        'Actual lever differs from prescription; reconcile before progression.',
        currentSets,
        failedSessions,
      );

    final failed = [
      for (var i = 0; i < results.length; i++)
        results[i]![objective]!.compareTo(currentSets[i][objective]!) < 0,
    ].any((v) => v);
    if (failed) {
      final failures = failedSessions + 1;
      if (deloads && failures >= deloadAfter) {
        final next = [
          for (final set in currentSets)
            <String, Quantity>{
              ...set,
              lever: _eased(set[lever]!, scale),
              objective: lower,
            },
        ];
        return proposal(
          'deload',
          'Failed exposure limit reached; reduce lever and reset targets.',
          next,
          0,
        );
      }
      return proposal(
        'failed',
        'One failed exercise exposure; retain all targets.',
        currentSets,
        failures,
      );
    }

    if (results.every((result) => result![objective]!.compareTo(upper) >= 0)) {
      final next = <Metrics>[];
      for (final set in currentSets) {
        final harder = scale == null
            ? set[lever]!.add(leverStep)
            : scale
                  .resolve(
                    set[lever]!,
                    'atLeast',
                    beyond: set[lever]!,
                    direction: 'increase',
                  )
                  .tick
                  ?.quantity;
        if (harder == null ||
            (maximum != null && harder.compareTo(maximum) > 0)) {
          return proposal(
            'blocked',
            'Lever bound blocks the entire transition.',
            currentSets,
            0,
          );
        }
        next.add({...set, lever: harder, objective: lower});
      }
      return proposal(
        'increaseLever',
        'Every set reached the inclusive upper bound; reset objectives.',
        next,
        0,
      );
    }
    if (objectiveStep.value.compareTo(Decimal.zero) == 0)
      return proposal(
        'hold',
        'All prescribed targets met; they stay until every set reaches the '
            'upper bound.',
        currentSets,
        0,
      );
    final next = [
      for (final set in currentSets)
        <String, Quantity>{
          ...set,
          objective: set[objective]!.add(objectiveStep).compareTo(upper) > 0
              ? upper
              : set[objective]!.add(objectiveStep),
        },
    ];
    return proposal(
      'increaseObjective',
      'All prescribed targets met; increment every set objective.',
      next,
      0,
    );
  }

  /// The deloaded lever: reduced by the deload percentage, and on equipment
  /// with known positions moved to the highest one at or under that (the
  /// lowest position when none is, as long as it is easier).
  Quantity _eased(Quantity current, NumericScale? scale) {
    final reduced = Quantity(
      (current.value * deloadFactor).toString(),
      current.unit.name,
    );
    if (scale == null) return reduced;
    return scale
            .resolve(reduced, 'atMost', beyond: current, direction: 'decrease')
            .tick
            ?.quantity ??
        scale
            .resolve(reduced, 'atLeast', beyond: current, direction: 'decrease')
            .tick
            ?.quantity ??
        current;
  }
}

/// The inputs a double progression has of its own: the range worked through
/// before the lever moves, a count (repetitions) or a duration (a hold or a
/// carry), and for a duration how much is added per workout (a count goes
/// up by one unless [step] says otherwise). Which metrics it reads, the
/// lever step, any bound and any deload belong to the exercise that uses it.
final class DoubleRange {
  DoubleRange._(this.lower, this.upper, this.step, this._stated);

  factory DoubleRange.fromJson(Object? input) {
    final json = jsonObject(input, 'double-progression range');
    checkKeys(json, {'lower', 'upper', 'step'});
    final lower = Quantity.fromJson(json['lower']);
    final upper = Quantity.fromJson(json['upper']);
    if ((lower.dimension != Dimension.count &&
            lower.dimension != Dimension.duration) ||
        upper.unit != lower.unit ||
        lower.value.compareTo(Decimal.zero) <= 0 ||
        lower.compareTo(upper) > 0)
      invalid(
        'A double progression is a lower and an upper count or duration in '
        'one unit, the lower one positive and not above the upper.',
      );
    final stated = json['step'] != null;
    if (!stated && lower.dimension != Dimension.count)
      invalid('A double progression over a duration states its step.');
    final step = stated
        ? Quantity.fromJson(json['step'])
        : Quantity('1', lower.unit.name);
    if (step.unit != lower.unit || step.value.compareTo(Decimal.zero) < 0)
      invalid(
        'A double progression step is in the unit of its range and not '
        'negative.',
      );
    return DoubleRange._(lower, upper, step, stated);
  }

  final Quantity lower, upper;

  /// How much the objective goes up per successful workout. Zero keeps the
  /// target at the bottom of the range: any result from there up is good,
  /// and the lever moves once every set reaches the top.
  final Quantity step;
  final bool _stated;

  Map<String, Object?> toJson() => {
    'lower': lower.toJson(),
    'upper': upper.toJson(),
    if (_stated) 'step': step.toJson(),
  };

  /// The complete rule an exercise progresses with: this range over
  /// [objective], moving [lever] by [step].
  Map<String, Object?> compose({
    required String objective,
    required String lever,
    required Quantity step,
    bool equipmentStep = false,
    bool equipmentMaximum = false,
    DeloadRule? deload,
  }) {
    final rule = <String, Object?>{
      'objective': objective,
      'lever': lever,
      'lower': lower.toJson(),
      'upper': upper.toJson(),
      'objectiveStep': this.step.toJson(),
      'leverStep': step.toJson(),
      if (equipmentStep) 'equipmentStep': true,
      if (equipmentMaximum) 'equipmentMaximum': true,
      if (deload == null)
        'deload': false
      else ...{
        'deloadAfter': deload.after,
        'deloadPercent': deload.percent,
      },
    };
    DoubleProgressionRule.fromJson(rule);
    return rule;
  }
}

/// The parts of a double rule an exercise may change without starting a new
/// track: targets and the failure count keep their meaning across them.
const doubleRuleSettings = {
  'leverStep',
  'maximumLever',
  'equipmentStep',
  'equipmentMaximum',
  'deload',
  'deloadAfter',
  'deloadPercent',
};

/// A named deload: after [after] failed workouts in a row, ease the
/// progressed lever by [percent] per cent. Reusable across exercises and
/// never changed once saved; a different deload is another record.
final class DeloadRule {
  DeloadRule._(this.id, this.name, this.notes, this.after, this.percent);

  factory DeloadRule.fromJson(Object? input) {
    final json = jsonObject(input, 'deload');
    checkKeys(json, {'id', 'name', 'notes', 'after', 'percent'});
    String? text(String key, int max) {
      final v = json[key];
      if (v == null) return null;
      if (v is! String || v.trim().isEmpty || v.length > max)
        invalid('Deload $key is nonempty text of at most $max characters.');
      return v;
    }

    final after = json['after'];
    if (after is! int || after < 1 || after > 100)
      invalid('A deload comes after 1 to 100 failed workouts.');
    final percent = json['percent'];
    if (percent is! String) invalid('Deload percent is a decimal string.');
    final parsed = Decimal.parse(percent);
    if (parsed.compareTo(Decimal.zero) <= 0 ||
        parsed.compareTo(Decimal.parse('100')) >= 0)
      invalid('Deload percent is between 0 and 100.');
    return DeloadRule._(
      identifier(json, 'id'),
      text('name', 200),
      text('notes', 4000),
      after,
      percent,
    );
  }

  final String id;
  final String? name, notes;
  final int after;
  final String percent;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': ?name,
    'notes': ?notes,
    'after': after,
    'percent': percent,
  };
}
