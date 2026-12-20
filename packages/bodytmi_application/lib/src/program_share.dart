import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:crypto/crypto.dart';

import 'blueprint_service.dart';
import 'canonical_json.dart';
import 'catalog_import_service.dart';
import 'derived_target_graph_service.dart';
import 'deload_service.dart';
import 'preset_service.dart';
import 'program_service.dart';
import 'training_repository.dart';

final class _Rollback implements Exception {
  const _Rollback();
}

/// Policy bodytmi-program-share/1: a program revision and everything it
/// needs, as a `bodytmi-catalog-import/1` document someone else can import.
///
/// * The program, the workout revisions its days pin, the progression
///   presets their slots pin and the derived-target graphs its days use
///   travel as one blueprint without open choices, so the receiver
///   publishes them under identities of their own (`<name>-<key>`, the key
///   being the record's ID without a leading `<program ID>-`).
/// * An exercise copied from the exercise library is named by its library
///   ID and becomes the receiver's own copy of that exercise. Other
///   exercises, their published implementations and the published
///   equipment definitions the slots name are included as catalog entries.
/// * The blueprint's identity ends in the first 8 hex digits of the SHA-256
///   of its canonical JSON, so sharing the same program twice imports one
///   blueprint and different programs never collide.
/// * Only authored content is included: no runs, sessions, results,
///   accepted progression, gyms or equipment instances.
final class ProgramShareService {
  const ProgramShareService(this.repository);
  final TrainingRepository repository;

  Future<Map<String, Object?>> share(
    String programId, [
    int? revision,
  ]) => repository.transaction(() async {
    final root = await ProgramService(repository).revision(programId, revision);
    final training = StoredTrainingService(repository);
    final exercises = _latest(
      await repository.exerciseRevisions(),
      (r) => r.exercise.id,
      (r) => r.number,
    );
    final implementations = _latest(
      await repository.implementationRevisions(),
      (r) => r.implementation.id,
      (r) => r.number,
    );
    final equipment = _latest(
      await repository.equipmentRevisions(),
      (r) => r.equipment.id,
      (r) => r.number,
    );

    // (id, revision) → local key, in the order first met.
    final workoutKeys = <(String, int), String>{};
    final presetKeys = <(String, int), String>{};
    final deloadKeys = <String, String>{}; // id → local key
    final graphKeys = <(String, int), String>{};
    // A record named after the program (`<program>-<key>`, as a filled
    // blueprint names them) keeps only its own part, so the receiver's
    // copy is `<name>-<key>` again.
    String key(Map<(String, int), String> keys, String id, int number) =>
        keys.putIfAbsent((id, number), () {
          final own =
              id.startsWith('$programId-') && id.length > programId.length + 1
              ? id.substring(programId.length + 1)
              : id;
          return keys.values.contains(own) ? '$own-r$number' : own;
        });

    Future<String> workoutKey(String id, int? number) async {
      if (number != null) return key(workoutKeys, id, number);
      // A reference without a revision (graph history): the revision
      // already shared, else the latest.
      final known = workoutKeys.keys.where((k) => k.$1 == id).firstOrNull;
      if (known != null) return workoutKeys[known]!;
      return key(workoutKeys, id, (await training.revision(id)).number);
    }

    // Workout references anywhere in a program or graph document.
    Future<Object?> references(Object? value) async {
      if (value is List)
        return [for (final item in value) await references(item)];
      if (value is! Map) return value;
      final out = <String, Object?>{};
      String? workout;
      if (value['templateId'] case final String id) {
        final number = value['revision'];
        workout = await workoutKey(id, number is int ? number : null);
      }
      for (final e in value.entries) {
        final k = e.key as String;
        if (workout != null && k == 'templateId') {
          out[k] = {r'$workoutId': workout};
        } else if (workout != null && k == 'revision' && e.value is int) {
          out[k] = {r'$workoutRevision': workout};
        } else if (k == 'derivedPlan' && e.value is Map) {
          final ref = DerivedPlanRef.fromJson(e.value);
          final graph = key(graphKeys, ref.graphId, ref.graphRevision);
          out[k] = {
            'graphId': {r'$graphId': graph},
            'graphRevision': {r'$graphRevision': graph},
            'planId': ref.planId,
          };
        } else {
          out[k] = await references(e.value);
        }
      }
      return out;
    }

    final program =
        (await references(root.definition.toJson()))! as Map<String, Object?>
          ..remove('id');

    final graphs = <String, Map<String, Object?>>{};
    final graphService = DerivedTargetGraphService(repository);
    for (var i = 0; i < graphKeys.length; i++) {
      final (id, number) = graphKeys.keys.elementAt(i);
      final graph = (await graphService.revision(id, number)).graph;
      graphs[graphKeys.values.elementAt(i)] =
          (await references(graph.toJson()))! as Map<String, Object?>
            ..remove('id');
    }

    final workouts = <String, Map<String, Object?>>{};
    final sharedExercises = <String, ExerciseDefinition>{};
    final sharedImplementations = <String, ExerciseImplementation>{};
    final sharedEquipment = <String, EquipmentDefinition>{};
    final library = <String, String>{}; // profile exercise → library ID
    for (var i = 0; i < workoutKeys.length; i++) {
      final (id, number) = workoutKeys.keys.elementAt(i);
      final json = Map<String, Object?>.of(
        (await training.revision(id, number)).definition.toJson(),
      )..remove('id');
      json['slots'] = [
        for (final slot
            in (json['slots']! as List).cast<Map<String, Object?>>())
          () {
            final out = Map<String, Object?>.of(slot);
            final exerciseId = out['exercise']! as String;
            final exercise = exercises[exerciseId]?.exercise;
            if (exercise?.source case final source?) {
              library[exerciseId] = source.id;
              out['exercise'] = {r'$library': source.id};
            } else if (exercise != null) {
              sharedExercises[exerciseId] = exercise;
              final implementation =
                  implementations[out['implementation']]?.implementation;
              if (implementation?.exerciseId == exerciseId)
                sharedImplementations[implementation!.id] = implementation;
            }
            final item = equipment[out['equipment']]?.equipment;
            if (item != null) sharedEquipment[item.id] = item;
            if (out['progression'] case final Map<String, Object?> own) {
              final pinned = own['preset']! as Map<String, Object?>;
              final id = pinned['id']! as String;
              final n = pinned['revision']! as int;
              final preset = key(presetKeys, id, n);
              out['progression'] = {
                ...own,
                'preset': {
                  'id': {r'$presetId': preset},
                  'revision': {r'$presetRevision': preset},
                },
                if (own['deload'] case final String deload)
                  'deload': {
                    r'$deloadId': deloadKeys.putIfAbsent(
                      deload,
                      () =>
                          deload.startsWith('$programId-') &&
                              deload.length > programId.length + 1
                          ? deload.substring(programId.length + 1)
                          : deload,
                    ),
                  },
              };
            }
            return out;
          }(),
      ];
      workouts[workoutKeys.values.elementAt(i)] = json;
    }
    // Graph history may name an exercise the receiver gets from the
    // library under another identity.
    for (final graph in graphs.values) {
      final bindings = graph['bindings'];
      if (bindings is! Map) continue;
      for (final binding in bindings.values.whereType<Map<String, Object?>>()) {
        if (library[binding['exerciseId']] case final id?)
          binding['exerciseId'] = {r'$library': id};
      }
    }

    final presets = <String, Map<String, Object?>>{};
    final presetService = PresetService(repository);
    for (final MapEntry(key: (id, number), value: k) in presetKeys.entries) {
      presets[k] = Map<String, Object?>.of(
        (await presetService.revision(id, number)).preset.toJson(),
      )..remove('id');
    }

    final deloads = <String, Map<String, Object?>>{
      for (final e in deloadKeys.entries)
        e.value: Map<String, Object?>.of(
          (await DeloadService(repository).deload(e.key)).toJson(),
        )..remove('id'),
    };
    if (workouts.length > 32 || presets.length > 64 || graphs.length > 32)
      invalid(
        'A shared program has at most 32 workouts, 64 progression '
        'presets and 32 graphs.',
      );
    final content = <String, Object?>{
      'name': root.definition.name,
      'workouts': workouts,
      'program': program,
      if (presets.isNotEmpty) 'presets': presets,
      if (graphs.isNotEmpty) 'graphs': graphs,
      if (deloads.isNotEmpty) 'deloads': deloads,
    };
    final digest = sha256
        .convert(utf8.encode(canonicalJson(content)))
        .toString()
        .substring(0, 8);
    final stem = programId.length > 60 ? programId.substring(0, 60) : programId;
    final document = <String, Object?>{
      'format': CatalogImportDocument.format,
      'source': {'name': root.definition.name, 'notes': 'Shared program'},
      if (sharedExercises.isNotEmpty)
        'exercises': [for (final e in sharedExercises.values) e.toJson()],
      if (sharedImplementations.isNotEmpty)
        'implementations': [
          for (final i in sharedImplementations.values) i.toJson(),
        ],
      if (sharedEquipment.isNotEmpty)
        'equipment': [for (final e in sharedEquipment.values) e.toJson()],
      'blueprints': [
        {'id': '$stem-$digest', ...content},
      ],
    };
    // What leaves must be what import accepts.
    _program(CatalogImportDocument.fromJson(document));
    return document;
  });

  /// The one program a shared file holds.
  static Blueprint _program(CatalogImportDocument document) {
    final blueprint = document.blueprints.length == 1
        ? document.blueprints.single
        : invalid('A shared program file holds exactly one program.');
    if (blueprint.program == null ||
        blueprint.choices.isNotEmpty ||
        blueprint.instances.isNotEmpty)
      invalid('A shared program file holds one program without choices.');
    return blueprint;
  }

  Future<Map<String, Object?>> _import(
    CatalogImportDocument document,
    String name,
    ExerciseDataset? library,
  ) async {
    final blueprint = _program(document);
    final blueprints = BlueprintService(repository);
    // Catalog entries you already have under the same identity stay yours.
    final catalog = await CatalogImportService(
      repository,
    ).apply(document, onChanged: 'keep', confirm: true);
    final receipt = await blueprints.instantiate(
      blueprint.id,
      (await blueprints.revision(blueprint.id)).number,
      name,
      const {},
      expectedInstance: 0,
      library: library,
    );
    return {
      'policy': 'bodytmi-program-import/1',
      'program': {
        'id': name,
        'revision': receipt.programRevision,
        'name': blueprint.name,
      },
      'workouts': {
        for (final e in receipt.workouts.entries)
          receipt.workoutId(e.key): e.value,
      },
      'libraryExercises': blueprint.libraryReferences.length,
      'catalog': catalog,
      'instance': receipt.toJson(),
    };
  }

  /// Read-only: what [import] would publish (`applied` false), found by
  /// importing and rolling back, so every check of the import has run.
  Future<Map<String, Object?>> preview(
    CatalogImportDocument document,
    String name, {
    ExerciseDataset? library,
  }) async {
    late Map<String, Object?> report;
    try {
      await repository.transaction(() async {
        report = await _import(document, name, library);
        throw const _Rollback();
      });
    } on _Rollback {
      // Nothing is kept.
    }
    return {...report, 'applied': false};
  }

  /// Publishes the shared program as program [name] with workouts, presets
  /// and graphs `<name>-<key>`, all or nothing. Importing the same file
  /// again under the same name changes nothing; under another name it
  /// makes a second, independent program. A name already used by other
  /// records is a conflict.
  Future<Map<String, Object?>> import(
    CatalogImportDocument document,
    String name, {
    required bool confirm,
    ExerciseDataset? library,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Importing a program requires confirm:true.');
    return {...await _import(document, name, library), 'applied': true};
  });
}

Map<String, R> _latest<R>(
  List<R> rows,
  String Function(R) id,
  int Function(R) number,
) {
  final out = <String, R>{};
  for (final r in rows) {
    final prior = out[id(r)];
    if (prior == null || number(r) > number(prior)) out[id(r)] = r;
  }
  return out;
}
