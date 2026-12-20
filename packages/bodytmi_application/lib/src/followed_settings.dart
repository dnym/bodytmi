import 'package:bodytmi_core/bodytmi_core.dart';

/// Evidence that a set's controlled actual followed its target on the
/// equipment instance it was performed on: the actual differs from the
/// target only because that instance's nearest setting does (40 lb done as
/// 17.5 kg on a kilogram stack). Derived from frozen session data, so it is
/// recomputed, never stored.
final class FollowedSetting {
  const FollowedSetting(
    this.setId,
    this.metric,
    this.target,
    this.actual,
    this.instance,
  );
  final String setId, metric;
  final Quantity target, actual;
  final LoadInstanceReference instance;

  Map<String, Object?> toJson() => {
    'setId': setId,
    'metric': metric,
    'target': target.toJson(),
    'actual': actual.toJson(),
    'instanceId': instance.instanceId,
    'instanceRevision': instance.revision,
  };
}

/// The completed [sets] whose [levers] actual is not the target but is the
/// nearest setting to it on the instance the set was performed on (its own
/// `performedOn`, else the session's binding for its slot).
List<FollowedSetting> followedSettings(
  TrainingSession session,
  Iterable<TrainingSet> sets,
  Set<String> levers,
) => [
  for (final set in sets)
    if (set.status == SetStatus.completed)
      if (session.instanceOf(set) case final instance?)
        for (final metric in levers)
          if ((set.suggested[metric], set.actuals[metric])
              case (final target?, final actual?)
              when actual.compareTo(target) != 0 &&
                  followsOn(
                    instance.snapshot,
                    target,
                    actual,
                    loading: set.availableLoading,
                  ))
            FollowedSetting(set.id, metric, target, actual, instance),
];

/// Evaluation-only copies of [sets] in which each followed actual reads as
/// its target, so every progression rule treats it as following the plan
/// and keeps progressing in the track's own unit.
List<TrainingSet> asFollowed(
  List<TrainingSet> sets,
  List<FollowedSetting> followed,
) {
  if (followed.isEmpty) return sets;
  return [
    for (final set in sets)
      if (followed.where((f) => f.setId == set.id).toList() case final mine
          when mine.isNotEmpty)
        TrainingSet(
          id: set.id,
          slotId: set.slotId,
          role: set.role,
          ordinal: set.ordinal,
          suggested: set.suggested,
          sources: set.sources,
          manualTargets: set.manualTargets,
          carriedTargets: set.carriedTargets,
          status: set.status,
          actuals: {...set.actuals, for (final f in mine) f.metric: f.target},
          contentVersion: set.contentVersion,
          timing: set.timing,
          observations: set.observations,
          loadArrangement: set.loadArrangement,
          performedOn: set.performedOn,
          unavailablePlates: set.unavailablePlates,
          maxEffortMetrics: set.maxEffortMetrics,
          maxEffortMinimums: set.maxEffortMinimums,
          criteria: set.criteria,
          substitution: set.substitution,
          settings: set.settings,
          actualSettings: set.actualSettings,
        )
      else
        set,
  ];
}

/// [rule] with its instance-bound scales (`instance: true`) replaced by the
/// positions of the instance next targets will be loaded on: the session's
/// binding for the slot (a machine borrowed for one day via performedOn does
/// not move the track), else the one instance all [sets] were performed on.
/// The declared full stock counts, since missing plates are back next time.
ThresholdRule boundToInstance(
  ThresholdRule rule,
  TrainingSession session,
  List<TrainingSet> sets,
) {
  final metrics = rule.instanceScaleMetrics;
  if (metrics.isEmpty) return rule;
  var instance = session.loadInputs[sets.first.slotId]?.instance;
  if (instance == null) {
    final used = {for (final set in sets) set.performedOn?.instanceId};
    if (used.length != 1 || used.single == null)
      invalid(
        'This rule rounds to the equipment instance used; bind one for the '
        'slot at session start, or record one instance for every working '
        'set with store perform-on.',
      );
    instance = sets.first.performedOn!;
  }
  final positions = instancePositions(instance.snapshot);
  return rule.bindInstanceScales({for (final m in metrics) m: positions});
}

/// The positions a double progression that follows the equipment steps and
/// stops on: those of the instance next targets will be loaded on (chosen
/// as for [boundToInstance]). Null, so that the rule's own step applies,
/// when no one instance is known, when it declares no single set of
/// positions measured like the lever, or when the mass is entered in
/// another way than as the total those positions are.
NumericScale? leverPositions(
  DoubleProgressionRule rule,
  TrainingSession session,
  List<TrainingSet> sets,
) {
  if (!rule.usesEquipment) return null;
  final positions = equipmentPositions(session, sets);
  return positions?.unit.dimension == rule.leverStep.dimension
      ? positions
      : null;
}

/// The positions of the one instance [sets] are loaded on, when it declares
/// a single set of them and the mass is entered as the total they are.
NumericScale? equipmentPositions(
  TrainingSession session,
  List<TrainingSet> sets,
) {
  if (sets.isEmpty) return null;
  final input = session.loadInputs[sets.first.slotId];
  var instance = input?.instance;
  if (instance == null) {
    final used = {for (final set in sets) set.performedOn?.instanceId};
    if (used.length != 1 || used.single == null) return null;
    instance = sets.first.performedOn!;
  }
  final basis = input?.convention?.massBasis;
  if (basis != null && basis != 'assembly-total' && basis != 'nominal-setting')
    return null;
  final snapshot = instance.snapshot;
  if ((snapshot.scale == null) == (snapshot.loading == null)) return null;
  return instancePositions(snapshot);
}

/// [rule] (a threshold rule as frozen) as it is evaluated for this
/// exposure: when it follows the equipment and the positions of the
/// instance used are known, each stepped lever measured like them moves to
/// the next position (the step becomes the smallest gap, rounded up to a
/// position; a deload rounds down) and stops at the highest. Otherwise the
/// rule as it stands, so that its own steps apply.
Map<String, Object?> equippedThresholdRule(
  Map<String, Object?> rule,
  TrainingSession session,
  List<TrainingSet> sets,
) {
  final step = rule['equipmentStep'] == true;
  final stop = rule['equipmentMaximum'] == true;
  if (!step && !stop) return rule;
  final positions = equipmentPositions(session, sets);
  if (positions == null) return rule;
  final parsed = ThresholdRule.fromJson(rule);
  final ticks = positions.ticks;
  Decimal? gap;
  for (var i = 1; i < ticks.length; i++) {
    final d = ticks[i].quantity.value - ticks[i - 1].quantity.value;
    if (gap == null || d.compareTo(gap) < 0) gap = d;
  }
  final increments = {...rule['increments']! as Map<String, Object?>};
  final scales = {...?rule['scales'] as Map<String, Object?>?};
  final maximums = {...?rule['maximums'] as Map<String, Object?>?};
  for (final lever in parsed.increments.entries) {
    if (lever.value.dimension != positions.unit.dimension) continue;
    if (step && gap != null && !scales.containsKey(lever.key)) {
      scales[lever.key] = {
        'scale': positions.toJson(),
        'rounding': 'atLeast',
        'deloadRounding': 'atMost',
      };
      increments[lever.key] = Quantity(
        '$gap',
        ticks.first.quantity.unit.name,
      ).toJson();
    }
    if (stop) {
      final highest = ticks.last.quantity;
      final own = parsed.maximums[lever.key];
      if (own == null || highest.compareTo(own) < 0)
        maximums[lever.key] = highest.toJson();
    }
  }
  return {
    ...rule,
    'increments': increments,
    if (scales.isNotEmpty) 'scales': scales,
    if (maximums.isNotEmpty) 'maximums': maximums,
  };
}

/// Evaluation-only copies in which each substituted set reads as the slot's
/// original prescription: its frozen original targets, and each controlled
/// [levers] actual as that original target (the lever counted as done as
/// planned), while every other actual, such as repetitions, stays as
/// performed. Used only when the person explicitly counts substitutes.
List<TrainingSet> asOriginalSlot(
  List<TrainingSet> sets,
  Set<String> levers,
) => [
  for (final set in sets)
    if (set.substitution case final substitution?)
      TrainingSet(
        id: set.id,
        slotId: set.slotId,
        role: set.role,
        ordinal: set.ordinal,
        suggested: substitution.originalSuggested,
        sources: const {},
        status: set.status,
        actuals: set.status == SetStatus.completed
            ? {
                ...set.actuals,
                for (final metric in levers)
                  if (substitution.originalSuggested[metric] case final target?)
                    metric: target,
              }
            : set.actuals,
        contentVersion: set.contentVersion,
        observations: set.observations,
        maxEffortMetrics: set.maxEffortMetrics,
        maxEffortMinimums: set.maxEffortMinimums,
        criteria: set.criteria,
        settings: set.settings,
        actualSettings: set.actualSettings,
      )
    else
      set,
];
