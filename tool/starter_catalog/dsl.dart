/// Small builders for the JSON of starter-catalog blueprints. Every helper
/// returns plain JSON maps; the ordinary validators check the result when a
/// blueprint is published or filled in.
library;

typedef Json = Map<String, Object?>;

Json q(Object value, String unit) => {'value': '$value', 'unit': unit};
Json reps(int n) => q(n, 'rep');
Json seconds(int n) => q(n, 's');
Json minutes(Object n) => q(n, 'min');

Json choice(String id) => {r'$choice': id};
Json library(String id) => {r'$library': id};
Json workoutDay(String id, String workout, String label) => {
  'id': id,
  'type': 'day',
  'label': label,
  'templateId': {r'$workoutId': workout},
  'revision': {r'$workoutRevision': workout},
};
Json presetRef(String key) => {
  'preset': {
    'id': {r'$presetId': key},
    'revision': {r'$presetRevision': key},
  },
};

Json effort(
  String id,
  String slot, {
  Json? targets,
  Json? objectives,
  String? role,
  String? side,
}) => {
  'id': id,
  'type': 'effort',
  'slot': slot,
  'role': ?role,
  'side': ?side,
  'targets': ?targets,
  'objectives': ?objectives,
};

Json seq(String id, List<Json> children) => {
  'id': id,
  'type': 'sequence',
  'children': children,
};

Json repeat(String id, Object count, Json child, {int? rest, int? restMax}) => {
  'id': id,
  'type': 'repeat',
  'count': count,
  'restBetweenSeconds': ?rest,
  'restBetweenMaxSeconds': ?restMax,
  'child': child,
};

Json rest(String id, int seconds, {int? max}) => {
  'id': id,
  'type': 'rest',
  'durationSeconds': seconds,
  'maxDurationSeconds': ?max,
};

/// "n+": as many repetitions as possible, at least [minimum].
Json amrap(int minimum) => {
  'reps': {'mode': 'maxEffort', 'unit': 'rep', 'minimum': reps(minimum)},
};

Json quantityChoice(
  String id,
  String label, {
  String dimension = 'mass',
  Json? defaultValue,
  Json? minimum,
  Json? maximum,
  String? notes,
}) => {
  'id': id,
  'kind': 'quantity',
  'label': label,
  'notes': ?notes,
  'dimension': dimension,
  'minimum': ?minimum,
  'maximum': ?maximum,
  'default': ?defaultValue,
};

Json integerChoice(
  String id,
  String label, {
  required int minimum,
  required int maximum,
  int? defaultValue,
  String? notes,
}) => {
  'id': id,
  'kind': 'integer',
  'label': label,
  'notes': ?notes,
  'minimum': minimum,
  'maximum': maximum,
  'default': ?defaultValue,
};

/// A catalog-import exercise of our own (for movements the exercise library
/// does not have), with a Swedish name.
Json exercise(String id, String name, String sv, {String? notes}) => {
  'id': id,
  'name': name,
  'notes': ?notes,
  'labels': {
    'sv': {'name': sv},
  },
};

/// A set at [factor] of training max [tm], rounded to the nearest
/// `rounding` choice; [amrap] makes it "[reps]+".
Json tmSet(
  String id,
  String slot,
  String tm,
  String factor,
  int repCount, {
  bool amrap = false,
  String? role,
}) => {
  ...effort(
    id,
    slot,
    role: role,
    targets: amrap ? null : {'reps': reps(repCount)},
    objectives: amrap ? amrapObjective(repCount) : null,
  ),
  'relative': {
    'load': {
      'of': 'trainingMax',
      'trainingMax': tm,
      'factor': factor,
      'roundTo': choice('rounding'),
      'rounding': 'nearest',
    },
  },
};

Json amrapObjective(int minimum) => amrap(minimum);

/// A barbell lift whose loads all come from a training max.
Json tmLift(String id, String libraryId) => {
  'id': id,
  'exercise': library(libraryId),
  'implementation': 'barbell',
  'equipment': 'barbell',
  'targets': {'load': q(20, 'kg'), 'reps': reps(5)},
};

/// A training-max declaration whose initial value is 90% of an estimated
/// one-rep max choice, rounded up to the rounding step.
Json tmDeclaration(String name, String oneRepMax, Json rule) => {
  'name': name,
  'initial': {
    r'$scale': {
      'choice': oneRepMax,
      'factor': '0.9',
      'step': '2.5',
      'rounding': 'up',
    },
  },
  'rule': rule,
};
