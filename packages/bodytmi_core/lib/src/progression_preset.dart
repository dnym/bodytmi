import 'double_progression.dart';
import 'errors.dart';
import 'ordinal_progression.dart';
import 'progression.dart';
import 'quantity.dart';

/// Validate one stored progression rule payload for its declared type.
/// This is the single shared payload gate used by presets and stored rules.
void validateProgressionRulePayload(
  String ruleType,
  Map<String, Object?> rule,
) {
  if (ruleType == 'double') {
    DoubleProgressionRule.fromJson(rule);
  } else if (ruleType == 'threshold') {
    ThresholdRule.fromJson(rule);
  } else if (ruleType == 'ordinal') {
    OrdinalRule.fromJson(rule);
  } else {
    invalid('Unknown stored progression rule type.');
  }
}

/// Validate what a preset of [ruleType] stores. A double progression is its
/// count range only, and a threshold progression its rule without steps,
/// bounds and scales; those and any deload belong to the exercise using it.
/// An ordinal progression stores its complete rule.
void validatePresetRulePayload(String ruleType, Map<String, Object?> rule) {
  if (ruleType == 'double') {
    DoubleRange.fromJson(rule);
  } else if (ruleType == 'threshold') {
    validateThresholdPreset(rule);
  } else if (ruleType == 'ordinal') {
    validateOrdinalPreset(rule);
  } else {
    invalid('Unknown stored progression rule type.');
  }
}

/// An ordinal preset is its ladder: the levels, what moves between them
/// and, with `deloadLevel`, where a deload lands. Whether there is a deload
/// and after how many failed workouts is the exercise's.
void validateOrdinalPreset(Map<String, Object?> rule) {
  if (jsonObject(rule, 'rule').containsKey('deloadAfter'))
    invalid(
      'An ordinal preset holds no deloadAfter: the deload belongs to the '
      'exercise.',
    );
  OrdinalRule.fromJson(rule);
}

/// The complete ordinal rule an exercise progresses with: the ladder, and
/// with [deload] a return to its `deloadLevel` after that many failed
/// workouts (the percentage of the deload has no meaning on a ladder).
/// Without one, failures are counted and nothing is ever reduced.
Map<String, Object?> composeOrdinalRule(
  Map<String, Object?> preset, {
  DeloadRule? deload,
}) {
  validateOrdinalPreset(preset);
  if (deload != null && !preset.containsKey('deloadLevel'))
    invalid(
      'This ordinal progression names no level to return to; the exercise '
      'names no deload.',
    );
  final rule = <String, Object?>{
    for (final e in preset.entries)
      if (deload != null || e.key != 'deloadLevel') e.key: e.value,
    if (deload != null) 'deloadAfter': deload.after,
  };
  OrdinalRule.fromJson(rule);
  return rule;
}

/// What makes two ordinal rules the same track: the ladder, whatever the
/// exercise's deload.
Map<String, Object?> ordinalIdentity(Map<String, Object?> rule) => {
  for (final e in rule.entries)
    if (e.key != 'deloadAfter' && e.key != 'deloadLevel') e.key: e.value,
};

/// Whether [rule] is a complete rule as presets held before they were
/// reduced to their scheme (the step, bounds and deload inside the rule).
/// Such a preset is used as it stands and takes no settings from the
/// exercise; new presets are never saved this way.
bool isCompletePresetRule(String ruleType, Map<String, Object?> rule) =>
    switch (ruleType) {
      'double' => rule.containsKey('leverStep'),
      'threshold' => rule.containsKey('increments'),
      'ordinal' => rule.containsKey('deloadAfter'),
      _ => false,
    };

/// What the exercise, not the rule, gives a threshold progression: how far
/// each lever moves, what bounds it and whether the equipment used decides.
const thresholdRuleSettings = {
  'increments',
  'maximums',
  'minimums',
  'scales',
  'equipmentStep',
  'equipmentMaximum',
};

/// The deload of a threshold rule. Without stages it is the exercise's own
/// deload; a staged rule keeps these, because what happens when a stage
/// fails out (how many failures, what restarts lighter) is the scheme.
const thresholdDeloadSettings = {
  'deloadAfter',
  'deloadPercent',
  'deloadMetrics',
};

Decimal _multiplier(Object? value) {
  if (value is! String) invalid('A band multiplier is a decimal string.');
  final parsed = Decimal.parse(value);
  if (parsed.compareTo(Decimal.zero) <= 0)
    invalid('A band multiplier is positive.');
  return parsed;
}

/// Checks the shape of a threshold preset: no exercise settings, and bands
/// that multiply the exercise's steps instead of naming steps of their own.
/// What depends on the steps is checked when an exercise pins the preset.
void validateThresholdPreset(Map<String, Object?> rule) {
  final json = jsonObject(rule, 'rule');
  identifier(json, 'metric');
  final own = json.keys.where(thresholdRuleSettings.contains).toList()..sort();
  if (own.isNotEmpty)
    invalid(
      'A threshold preset holds no ${own.join(', ')}: steps, bounds and '
      'equipment use belong to the exercise.',
    );
  if (!json.containsKey('stages')) {
    final deload = json.keys.where(thresholdDeloadSettings.contains).toList()
      ..sort();
    if (deload.isNotEmpty)
      invalid(
        'A threshold preset without stages holds no ${deload.join(', ')}: '
        'the deload belongs to the exercise.',
      );
  }
  if (json['incrementBands'] case final Object bands) {
    final rows = jsonObject(bands, 'incrementBands')['bands'];
    if (rows is! List<Object?>) invalid('incrementBands.bands is a list.');
    for (final row in rows) {
      final band = jsonObject(row, 'band');
      if (band.containsKey('increments') || !band.containsKey('multiplier'))
        invalid(
          'A preset band names a multiplier of the exercise steps, not '
          'increments.',
        );
      _multiplier(band['multiplier']);
    }
  }
}

/// The complete threshold rule an exercise progresses with: [preset] plus
/// its [steps] per lever, equipment use and [deload] (on every stepped
/// lever). Bands become the steps times their multiplier, in the unit each
/// step was entered in.
Map<String, Object?> composeThresholdRule(
  Map<String, Object?> preset, {
  required Metrics steps,
  bool equipmentStep = false,
  bool equipmentMaximum = false,
  DeloadRule? deload,
}) {
  validateThresholdPreset(preset);
  if (steps.isEmpty) invalid('A threshold progression needs a step.');
  if (deload != null && preset.containsKey('stages'))
    invalid(
      'A staged threshold progression decides itself what follows its last '
      'stage; the exercise names no deload.',
    );
  final rule = <String, Object?>{
    ...preset,
    'increments': {for (final e in steps.entries) e.key: e.value.toJson()},
    if (equipmentStep) 'equipmentStep': true,
    if (equipmentMaximum) 'equipmentMaximum': true,
    if (deload != null) ...{
      'deloadAfter': deload.after,
      'deloadPercent': deload.percent,
      'deloadMetrics': steps.keys.toList()..sort(),
    },
  };
  if (preset['incrementBands'] case final Map<String, Object?> bands) {
    rule['incrementBands'] = {
      ...bands,
      'bands': [
        for (final row in bands['bands']! as List<Object?>)
          {
            for (final e in (row! as Map<String, Object?>).entries)
              if (e.key != 'multiplier') e.key: e.value,
            'increments': {
              for (final e in steps.entries)
                e.key: Quantity(
                  (Decimal.parse(e.value.enteredValue) *
                          _multiplier((row as Map)['multiplier']))
                      .toString(),
                  e.value.enteredUnit.name,
                ).toJson(),
            },
          },
      ],
    };
  }
  ThresholdRule.fromJson(rule);
  return rule;
}

/// What makes two threshold rules the same track: everything but what an
/// exercise may change (step sizes, equipment use, its deload), with the
/// stepped levers by name: their sizes may change, which levers move may
/// not. Bounds and scales written into a complete rule stay part of it.
Map<String, Object?> thresholdIdentity(Map<String, Object?> rule) {
  final staged = rule.containsKey('stages');
  final out = <String, Object?>{
    for (final e in rule.entries)
      if (!const {
            'increments',
            'equipmentStep',
            'equipmentMaximum',
          }.contains(e.key) &&
          (staged || !thresholdDeloadSettings.contains(e.key)))
        e.key: e.value,
    'levers': ((rule['increments'] as Map?)?.keys.toList() ?? [])..sort(),
  };
  if (rule['incrementBands'] case final Map<String, Object?> bands) {
    out['incrementBands'] = {
      ...bands,
      'bands': [
        for (final row in (bands['bands'] as List<Object?>?) ?? const [])
          {
            for (final e in (row! as Map<String, Object?>).entries)
              if (e.key != 'increments' && e.key != 'multiplier')
                e.key: e.value,
          },
      ],
    };
  }
  return out;
}

/// Reusable named progression rule definition. A preset accelerates
/// consistent authoring; it prescribes nothing by itself and records no
/// application. Consumption always resolves an explicit revision.
final class ProgressionPreset {
  ProgressionPreset._(this.id, this.name, this.notes, this.ruleType, this.rule);

  factory ProgressionPreset.fromJson(Object? input) {
    final json = jsonObject(input, 'progression preset');
    checkKeys(json, {'id', 'name', 'notes', 'ruleType', 'rule'});
    final name = json['name'];
    if (name != null && (name is! String || name.trim().isEmpty))
      invalid('Progression preset name must be a nonempty string.');
    if (name is String && name.length > 200)
      invalid('Progression preset name exceeds 200 characters.');
    final notes = json['notes'];
    if (notes != null && (notes is! String || notes.trim().isEmpty))
      invalid('Progression preset notes must be a nonempty string.');
    if (notes is String && notes.length > 4000)
      invalid('Progression preset notes exceed 4000 characters.');
    final ruleType = requiredString(json, 'ruleType');
    final rule = jsonObject(json['rule'], 'progression preset rule');
    // Presets saved before rules were reduced to their scheme hold a
    // complete rule; they stay readable and work as they did.
    if (isCompletePresetRule(ruleType, rule)) {
      validateProgressionRulePayload(ruleType, rule);
    } else {
      validatePresetRulePayload(ruleType, rule);
    }
    return ProgressionPreset._(
      identifier(json, 'id'),
      name as String?,
      notes as String?,
      ruleType,
      rule,
    );
  }

  final String id;
  final String? name;
  final String? notes;
  final String ruleType;
  final Map<String, Object?> rule;

  Map<String, Object?> toJson() => {
    'id': id,
    if (name != null) 'name': name,
    if (notes != null) 'notes': notes,
    'ruleType': ruleType,
    'rule': rule,
  };
}

final class ProgressionPresetRevision {
  ProgressionPresetRevision._(this.number, this.preset);

  factory ProgressionPresetRevision.publish(
    ProgressionPreset preset, {
    ProgressionPresetRevision? previous,
  }) {
    if (previous != null && previous.preset.id != preset.id)
      invalid('Progression preset revision must retain identity.');
    return ProgressionPresetRevision._((previous?.number ?? 0) + 1, preset);
  }

  factory ProgressionPresetRevision.fromJson(Object? input) {
    final json = jsonObject(input, 'progression preset revision');
    checkKeys(json, {'schemaVersion', 'revision', 'preset'});
    final revision = json['revision'];
    if (json['schemaVersion'] != 1 || revision is! int || revision < 1)
      invalid('Invalid progression preset revision.');
    return ProgressionPresetRevision._(
      revision,
      ProgressionPreset.fromJson(json['preset']),
    );
  }

  final int number;
  final ProgressionPreset preset;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'preset': preset.toJson(),
  };
}

void validateProgressionPresetRevisions(
  List<ProgressionPresetRevision> revisions,
) {
  final numbers = <String, Set<int>>{};
  for (final revision in revisions)
    if (!numbers
        .putIfAbsent(revision.preset.id, () => <int>{})
        .add(revision.number))
      invalid('Duplicate progression preset revision.');
  for (final versions in numbers.values)
    if (versions.any((n) => n > versions.length))
      invalid('Progression preset revisions must start at one with no gaps.');
}
