import 'errors.dart';

/// A packaged exercise reference dataset (`bodytmi-exercise-dataset/1`),
/// built from an external catalog such as OpenExerciseDB. It is read-only
/// reference data: picking an exercise copies it into the profile catalog
/// (with its source and muscles), so nothing in a profile depends on the
/// file being present.
final class ExerciseDataset {
  ExerciseDataset._(
    this.id,
    this.source,
    this.muscles,
    this.equipment,
    this.exercises,
    this.aliases,
  );

  static const format = 'bodytmi-exercise-dataset/1';

  factory ExerciseDataset.fromJson(Object? input) {
    final j = jsonObject(input, 'exercise dataset');
    checkKeys(j, {
      'format',
      'id',
      'source',
      'muscles',
      'equipment',
      'exercises',
      'aliases',
    });
    if (j['format'] != format) invalid('Unsupported exercise dataset format.');
    final source = jsonObject(j['source'], 'source');
    for (final key in ['name', 'version', 'license', 'url'])
      requiredString(source, key);
    final muscles = <String, DatasetMuscle>{};
    for (final m in jsonList(j, 'muscles')) {
      final muscle = DatasetMuscle.fromJson(m);
      if (muscles.containsKey(muscle.id))
        invalid('Duplicate muscle ${muscle.id}.');
      muscles[muscle.id] = muscle;
    }
    for (final m in muscles.values) {
      if (!muscles.containsKey(m.group) ||
          (m.parent != null && !muscles.containsKey(m.parent)))
        invalid('Muscle ${m.id} names an unknown parent or group.');
    }
    final equipment = <String, DatasetEquipment>{};
    for (final e in jsonList(j, 'equipment')) {
      final item = DatasetEquipment.fromJson(e);
      equipment[item.id] = item;
    }
    final exercises = <String, DatasetExercise>{};
    for (final e in jsonList(j, 'exercises')) {
      final exercise = DatasetExercise.fromJson(e);
      if (exercises.containsKey(exercise.id))
        invalid('Duplicate dataset exercise ${exercise.id}.');
      for (final m in [...exercise.primary, ...exercise.secondary]) {
        if (!muscles.containsKey(m))
          invalid('Exercise ${exercise.id} names an unknown muscle $m.');
      }
      for (final q in [...exercise.equipment, ...exercise.setup]) {
        if (!equipment.containsKey(q))
          invalid('Exercise ${exercise.id} names unknown equipment $q.');
      }
      exercises[exercise.id] = exercise;
    }
    final aliases = <String, String>{};
    for (final e in jsonObject(j['aliases'], 'aliases').entries) {
      if (e.value is! String || !exercises.containsKey(e.value))
        invalid('Alias ${e.key} names an unknown exercise.');
      aliases[e.key] = e.value as String;
    }
    return ExerciseDataset._(
      requiredString(j, 'id'),
      Map.unmodifiable(source),
      Map.unmodifiable(muscles),
      Map.unmodifiable(equipment),
      Map.unmodifiable(exercises),
      Map.unmodifiable(aliases),
    );
  }

  /// Short identifier of the dataset (`openexercisedb`).
  final String id;

  /// name, url, version, license, attribution and similar.
  final Map<String, Object?> source;
  final Map<String, DatasetMuscle> muscles;
  final Map<String, DatasetEquipment> equipment;
  final Map<String, DatasetExercise> exercises;

  /// Retired exercise IDs (merged into another) → the current ID.
  final Map<String, String> aliases;

  String get version => '${source['version']}';

  /// An exercise by ID, following merges of retired IDs.
  DatasetExercise? exercise(String id) =>
      exercises[id] ?? exercises[aliases[id]];

  /// Muscle groups (top level), in dataset order.
  List<DatasetMuscle> get groups => [
    for (final m in muscles.values)
      if (m.level == 'group') m,
  ];

  /// The group of a muscle (itself for a group).
  String groupOf(String muscle) => muscles[muscle]?.group ?? muscle;

  Map<String, Object?> describe() => {
    'id': id,
    'source': source,
    'exercises': exercises.length,
    'groups': [
      for (final g in groups)
        {
          'id': g.id,
          'name': g.name,
          'exercises': exercises.values
              .where((e) => e.primary.any((m) => groupOf(m) == g.id))
              .length,
        },
    ],
    'equipment': [
      for (final e in equipment.values)
        {'id': e.id, 'kind': e.kind, 'name': e.name},
    ],
  };

  /// Exercises matching [query] (name, then search terms; ranked exact,
  /// prefix, word prefix, substring), optionally only those whose primary
  /// muscles are in [group] or that use [equipmentId] as main equipment.
  /// An empty query lists by name.
  List<({DatasetExercise exercise, String match})> search(
    String query, {
    String? group,
    String? equipmentId,
    int limit = 50,
  }) {
    final q = _fold(query);
    final hits = <({DatasetExercise exercise, String match, int rank})>[];
    for (final e in exercises.values) {
      if (group != null && !e.primary.any((m) => groupOf(m) == group)) continue;
      if (equipmentId != null && e.primaryEquipment != equipmentId) continue;
      if (q.isEmpty) {
        hits.add((exercise: e, match: 'all', rank: 0));
        continue;
      }
      int? best;
      for (final (i, text) in [e.name, ...e.searchTerms].indexed) {
        final t = _fold(text);
        final rank = t == q
            ? 0
            : t.startsWith(q)
            ? 1
            : t.split(' ').any((w) => w.startsWith(q))
            ? 2
            : t.contains(q)
            ? 3
            : null;
        if (rank == null) continue;
        final r = rank * 2 + (i == 0 ? 0 : 1);
        if (best == null || r < best) best = r;
      }
      if (best != null) {
        hits.add((
          exercise: e,
          match: const ['exact', 'prefix', 'word', 'substring'][best ~/ 2],
          rank: best,
        ));
      }
    }
    hits.sort((a, b) {
      final c = a.rank.compareTo(b.rank);
      return c != 0
          ? c
          : _fold(a.exercise.name).compareTo(_fold(b.exercise.name));
    });
    return [
      for (final h in hits.take(limit)) (exercise: h.exercise, match: h.match),
    ];
  }

  static String _fold(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final class DatasetMuscle {
  const DatasetMuscle(
    this.id,
    this.name,
    this.level,
    this.group,
    this.parent,
    this.regions,
  );
  factory DatasetMuscle.fromJson(Object? input) {
    final j = jsonObject(input, 'muscle');
    checkKeys(j, {'id', 'name', 'level', 'group', 'parent', 'regions'});
    final level = requiredString(j, 'level');
    if (!{'group', 'muscle', 'head'}.contains(level))
      invalid('Muscle level is group, muscle or head.');
    return DatasetMuscle(
      requiredString(j, 'id'),
      requiredString(j, 'name'),
      level,
      requiredString(j, 'group'),
      j['parent'] as String?,
      [for (final r in (j['regions'] as List?) ?? const []) '$r'],
    );
  }
  final String id, name, level, group;
  final String? parent;

  /// Body-map regions this muscle shows on (for a future heat map).
  final List<String> regions;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'level': level,
    'group': group,
    'parent': ?parent,
    if (regions.isNotEmpty) 'regions': regions,
  };
}

final class DatasetEquipment {
  const DatasetEquipment(this.id, this.kind, this.name);
  factory DatasetEquipment.fromJson(Object? input) {
    final j = jsonObject(input, 'equipment');
    checkKeys(j, {'id', 'kind', 'name'});
    return DatasetEquipment(
      requiredString(j, 'id'),
      requiredString(j, 'kind'),
      requiredString(j, 'name'),
    );
  }
  final String id, kind, name;
}

/// One dataset exercise: language-neutral facts plus its (English) text,
/// with how the text was written (`textStatus`: human, ai_reviewed,
/// ai_authored, ai_raw or upstream_unreviewed) and its licences.
final class DatasetExercise {
  DatasetExercise._(this.json);
  factory DatasetExercise.fromJson(Object? input) {
    final j = jsonObject(input, 'dataset exercise');
    checkKeys(j, {
      'id',
      'slug',
      'name',
      'searchTerms',
      'description',
      'textStatus',
      'modality',
      'mechanic',
      'movementPattern',
      'laterality',
      'difficulty',
      'trackingType',
      'loadMode',
      'supportsAddedWeight',
      'bodyRegion',
      'primaryEquipment',
      'equipment',
      'setup',
      'primary',
      'secondary',
      'tags',
      'license',
      'licenseAuthor',
      'textLicense',
      'textLicenseAuthor',
    });
    for (final key in ['id', 'slug', 'name', 'textStatus', 'license'])
      requiredString(j, key);
    identifier({'slug': j['slug']}, 'slug');
    for (final key in [
      'searchTerms',
      'equipment',
      'setup',
      'primary',
      'secondary',
      'tags',
    ]) {
      final v = j[key];
      if (v != null && (v is! List || v.any((x) => x is! String)))
        invalid('Dataset exercise $key is a list of strings.');
    }
    return DatasetExercise._(Map.unmodifiable(j));
  }

  final Map<String, Object?> json;
  String get id => json['id']! as String;
  String get slug => json['slug']! as String;
  String get name => json['name']! as String;
  String? get description => json['description'] as String?;
  String get textStatus => json['textStatus']! as String;
  String? get primaryEquipment => json['primaryEquipment'] as String?;
  List<String> _list(String key) => [
    for (final x in (json[key] as List?) ?? const []) x as String,
  ];
  List<String> get searchTerms => _list('searchTerms');
  List<String> get equipment => _list('equipment');
  List<String> get setup => _list('setup');
  List<String> get primary => _list('primary');
  List<String> get secondary => _list('secondary');

  String get license => json['license']! as String;

  /// The text was written (at least in part) by a language model.
  bool get aiWritten => textStatus.startsWith('ai_');

  Map<String, Object?> toJson() => json;
}
