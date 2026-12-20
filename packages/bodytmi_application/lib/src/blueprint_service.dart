import 'deload_service.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'catalog_removal_service.dart';
import 'catalog_service.dart';
import 'canonical_json.dart';
import 'derived_target_graph_service.dart';
import 'equipment_service.dart';
import 'family_service.dart';
import 'gym_binding.dart';
import 'preset_service.dart';
import 'program_service.dart';
import 'training_repository.dart';
import 'workout_archive_service.dart';

/// Every revision a blueprint instance receipt names must be published.
void validateBlueprintLineage(
  List<BlueprintInstance> instances, {
  required List<WorkoutRevision> workouts,
  required List<ProgramRevision> programs,
  required List<ProgressionPresetRevision> presets,
  required List<EquipmentInstanceRevision> equipmentInstances,
  List<DerivedTargetGraphRevision> graphs = const [],
}) {
  final g = {for (final r in graphs) '${r.graph.id}/${r.number}'};
  final w = {for (final r in workouts) '${r.definition.id}/${r.number}'};
  final p = {for (final r in programs) '${r.definition.id}/${r.number}'};
  final s = {for (final r in presets) '${r.preset.id}/${r.number}'};
  final e = {
    for (final r in equipmentInstances) '${r.instance.id}/${r.number}',
  };
  for (final i in instances) {
    if (i.workouts.entries.any(
          (e) => !w.contains('${i.workoutId(e.key)}/${e.value}'),
        ) ||
        (i.programRevision != null &&
            !p.contains('${i.id}/${i.programRevision}')) ||
        i.presets.entries.any(
          (p) => !s.contains('${i.presetId(p.key)}/${p.value}'),
        ) ||
        i.instances.entries.any(
          (x) => !e.contains('${i.instanceId(x.key)}/${x.value}'),
        ) ||
        i.graphs.entries.any(
          (x) => !g.contains('${i.graphId(x.key)}/${x.value}'),
        ))
      invalid('Blueprint instance ${i.id} names an unpublished revision.');
  }
}

/// The documents a filled-in blueprint publishes, parsed by the ordinary
/// validators.
typedef FilledBlueprint = ({
  Map<String, Object> choices,
  Map<String, WorkoutDefinition> workouts,
  Map<String, ProgressionPreset> presets,
  Map<String, EquipmentInstance> instances,
  Map<String, DerivedTargetGraph> graphs,
  Map<String, DeloadRule> deloads,
  ProgramDefinition? program,
});

/// Blueprint authoring and filling-in. A blueprint itself is never started;
/// instantiation turns it into ordinary published workouts, an optional
/// programme and presets, and records a lineage receipt.
final class BlueprintService {
  const BlueprintService(this.repository);
  final TrainingRepository repository;

  Future<BlueprintRevision> revision(String id, [int? number]) async {
    final all =
        (await repository.blueprintRevisions())
            .where(
              (r) =>
                  r.blueprint.id == id &&
                  (number == null || r.number == number),
            )
            .toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    return all.firstOrNull ??
        (throw const BodyTmiException(
          'not_found',
          'Blueprint revision not found.',
        ));
  }

  Future<BlueprintRevision> publish(
    Blueprint blueprint,
    int expectedRevision,
  ) => repository.transaction(() async {
    final all = await repository.blueprintRevisions();
    final before =
        (all.where((r) => r.blueprint.id == blueprint.id).toList()
              ..sort((a, b) => b.number.compareTo(a.number)))
            .firstOrNull;
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Blueprint revision changed.');
    if (before != null &&
        canonicalJson(before.blueprint.toJson()) ==
            canonicalJson(blueprint.toJson()))
      return before;
    final next = BlueprintRevision.publish(blueprint, previous: before);
    await repository.insertBlueprintRevision(next);
    return next;
  });

  /// Deletes the receipts of blueprint instance [id]. What it published
  /// stays as ordinary records (no longer pinned by the instance) unless
  /// [withContent], which also deletes its program, workouts, graphs,
  /// presets and equipment instances; that is refused while any of them
  /// has history (runs, sessions) or other users, so nothing is lost.
  Future<Map<String, Object?>> deleteInstance(
    String id, {
    required bool confirm,
    bool withContent = false,
  }) => repository.transaction(() async {
    if (!confirm)
      invalid('Deleting a blueprint instance requires confirm:true.');
    final head =
        await instance(id) ??
        (throw BodyTmiException('not_found', 'No blueprint instance $id.'));
    await repository.deleteCatalogRecord('blueprint-instance', id);
    final deleted = <String>[];
    if (withContent) {
      if (head.programRevision != null) {
        await ProgramArchiveService(repository).delete(id, confirm: true);
        deleted.add('program $id');
      }
      for (final key in head.workouts.keys) {
        await WorkoutArchiveService(
          repository,
        ).delete(head.workoutId(key), confirm: true);
        deleted.add('workout ${head.workoutId(key)}');
      }
      final removal = CatalogRemovalService(repository);
      for (final (kind, keys, name) in [
        ('graph', head.graphs.keys, head.graphId),
        ('preset', head.presets.keys, head.presetId),
        ('instance', head.instances.keys, head.instanceId),
      ]) {
        for (final key in keys) {
          await removal.delete(kind, name(key), confirm: true);
          deleted.add('$kind ${name(key)}');
        }
      }
      // Its deloads are not in the receipt: the blueprint names them.
      final blueprint = (await revision(
        head.blueprintId,
        head.blueprintRevision,
      )).blueprint;
      final saved = {
        for (final d in await DeloadService(repository).deloads()) d.id,
      };
      for (final key in blueprint.deloads.keys) {
        if (!saved.contains('$id-$key')) continue;
        await removal.delete('deload', '$id-$key', confirm: true);
        deleted.add('deload $id-$key');
      }
    }
    try {
      await StoredTrainingService(repository).exportArchive();
    } on BodyTmiException catch (e) {
      throw BodyTmiException(
        'conflict',
        'Other records depend on blueprint instance $id: ${e.message}',
      );
    }
    return {'deleted': id, 'content': deleted};
  });

  /// Latest receipt of instance [id], or null.
  Future<BlueprintInstance?> instance(String id, [int? number]) async {
    final all =
        (await repository.blueprintInstances())
            .where((i) => i.id == id && (number == null || i.number == number))
            .toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    return all.firstOrNull;
  }

  /// Fills [blueprint] in for instance [name] and parses every document,
  /// without writing. [workoutRevisions] are the revisions the workouts
  /// would be published as (1 for a new instance).
  Future<FilledBlueprint> fill(
    Blueprint blueprint,
    String name,
    Map<String, Object?> supplied,
    Map<String, int> workoutRevisions, [
    Map<String, int> presetRevisions = const {},
    Map<String, String> library = const {},
    Map<String, int> graphRevisions = const {},
  ]) async {
    final choices = blueprint.resolveChoices(supplied);
    for (final choice in blueprint.choices) {
      if (choice.family case final family?) {
        final members = (await FamilyService(
          repository,
        ).revision(family)).family.exercises;
        if (!members.contains(choices[choice.id]))
          invalid('Choice ${choice.id} must be an exercise of family $family.');
      }
    }
    final docs = blueprint.fill(
      name,
      choices,
      workoutRevisions,
      presetRevisions,
      library,
      graphRevisions,
    );
    return (
      choices: choices,
      workouts: {
        for (final e in docs.workouts.entries)
          e.key: WorkoutDefinition.fromJson(e.value),
      },
      presets: {
        for (final e in docs.presets.entries)
          e.key: ProgressionPreset.fromJson(e.value),
      },
      instances: {
        for (final e in docs.instances.entries)
          e.key: EquipmentInstance.fromJson(e.value),
      },
      graphs: {
        for (final e in docs.graphs.entries)
          e.key: DerivedTargetGraph.fromJson(e.value),
      },
      deloads: {
        for (final e in docs.deloads.entries)
          e.key: DeloadRule.fromJson(e.value),
      },
      program: docs.program == null
          ? null
          : ProgramDefinition.fromJson(docs.program),
    );
  }

  /// The profile exercise each library reference of [blueprint] is (or
  /// would be) copied as. With [adopt] the exercises are copied now.
  Future<Map<String, String>> _library(
    Blueprint blueprint,
    ExerciseDataset? dataset, {
    required bool adopt,
  }) async {
    final refs = blueprint.libraryReferences;
    if (refs.isEmpty) return const {};
    if (dataset == null)
      invalid(
        'Blueprint ${blueprint.id} uses exercises from the exercise library; '
        'name the exercise dataset.',
      );
    final catalog = CatalogService(repository);
    final out = <String, String>{};
    final existing = await repository.exerciseRevisions();
    for (final id in refs) {
      final e =
          dataset.exercise(id) ??
          (throw BodyTmiException(
            'not_found',
            'No exercise $id in ${dataset.id}.',
          ));
      if (adopt) {
        out[id] = (await catalog.adoptFromDataset(
          dataset,
          id,
        )).revision.exercise.id;
      } else {
        out[id] =
            existing
                .where(
                  (r) =>
                      r.exercise.source?.dataset == dataset.id &&
                      dataset.exercise(r.exercise.source!.id)?.id == e.id,
                )
                .map((r) => r.exercise.id)
                .firstOrNull ??
            e.slug;
      }
    }
    return out;
  }

  /// Read-only: what [instantiate] would publish.
  Future<Map<String, Object?>> preview(
    String blueprintId,
    int number,
    String name,
    Map<String, Object?> supplied, {
    ExerciseDataset? library,
  }) => repository.transaction(() async {
    final blueprint = (await revision(blueprintId, number)).blueprint;
    final head = await instance(name);
    final filled = await fill(
      blueprint,
      name,
      supplied,
      {
        for (final key in blueprint.workouts.keys)
          key: head == null ? 1 : (await _head(head.workoutId(key))) + 1,
      },
      {
        for (final key in blueprint.presets.keys)
          key: head == null ? 1 : (await _presetHead(head.presetId(key))) + 1,
      },
      await _library(blueprint, library, adopt: false),
      {
        for (final key in blueprint.graphs.keys)
          key: head == null ? 1 : (await _graphHead(head.graphId(key))) + 1,
      },
    );
    return {
      'policy': 'bodytmi-blueprint-fill/1',
      'blueprint': blueprintId,
      'blueprintRevision': number,
      'instance': name,
      'choices': filled.choices,
      'workouts': {
        for (final e in filled.workouts.entries) e.key: e.value.toJson(),
      },
      if (filled.program != null) 'program': filled.program!.toJson(),
      if (filled.presets.isNotEmpty)
        'presets': {
          for (final e in filled.presets.entries) e.key: e.value.toJson(),
        },
      if (filled.deloads.isNotEmpty)
        'deloads': {
          for (final e in filled.deloads.entries) e.key: e.value.toJson(),
        },
      if (filled.instances.isNotEmpty)
        'instances': {
          for (final e in filled.instances.entries) e.key: e.value.toJson(),
        },
      if (filled.graphs.isNotEmpty)
        'graphs': {
          for (final e in filled.graphs.entries) e.key: e.value.toJson(),
        },
    };
  });

  Future<int> _head(String templateId) async =>
      (await repository.revision(templateId))?.number ?? 0;

  Future<int> _graphHead(String id) async =>
      (await repository.derivedTargetGraphRevisions())
          .where((r) => r.graph.id == id)
          .fold<int>(0, (n, r) => r.number > n ? r.number : n);

  Future<int> _presetHead(String id) async {
    try {
      return (await PresetService(repository).revision(id)).number;
    } on BodyTmiException catch (e) {
      if (e.code == 'not_found') return 0;
      rethrow;
    }
  }

  /// Publishes the filled-in workouts, presets and programme of instance
  /// [name] in one transaction and records receipt number
  /// [expectedInstance] + 1. A new instance (expectedInstance 0) needs every
  /// identity unused; filling an instance in again publishes the next
  /// revision of each, and conflicts if any was edited since the last
  /// receipt. An identical retry returns the existing receipt.
  Future<BlueprintInstance> instantiate(
    String blueprintId,
    int number,
    String name,
    Map<String, Object?> supplied, {
    required int expectedInstance,
    bool requireCatalog = false,
    ExerciseDataset? library,
  }) => repository.transaction(() async {
    final blueprint = (await revision(blueprintId, number)).blueprint;
    final head = await instance(name);
    final choices = blueprint.resolveChoices(supplied);
    if (head != null &&
        head.number == expectedInstance + 1 &&
        head.blueprintId == blueprintId &&
        head.blueprintRevision == number &&
        canonicalJson(head.choices) == canonicalJson(choices))
      return head;
    if ((head?.number ?? 0) != expectedInstance)
      throw const BodyTmiException(
        'conflict',
        'Blueprint instance changed; read its latest receipt.',
      );
    final programs = ProgramService(repository);
    final presetService = PresetService(repository);
    Future<int> presetHead(String id) async {
      try {
        return (await presetService.revision(id)).number;
      } on BodyTmiException catch (e) {
        if (e.code == 'not_found') return 0;
        rethrow;
      }
    }

    Future<int> programHead(String id) async {
      try {
        return (await programs.revision(id)).number;
      } on BodyTmiException catch (e) {
        if (e.code == 'not_found') return 0;
        rethrow;
      }
    }

    // Each identity is either unused (new instance) or exactly what the
    // last receipt published (filling in again).
    void owned(String what, int current, int? recorded) {
      if (current != (recorded ?? 0))
        throw BodyTmiException(
          'conflict',
          head == null
              ? '$what already exists; choose another instance name.'
              : '$what changed since this blueprint was last filled in.',
        );
    }

    final workoutHeads = <String, int>{};
    for (final key in blueprint.workouts.keys) {
      final id = '$name-$key';
      workoutHeads[key] = await _head(id);
      owned('Workout $id', workoutHeads[key]!, head?.workouts[key]);
    }
    final presetHeads = <String, int>{};
    for (final key in blueprint.presets.keys) {
      final id = '$name-$key';
      presetHeads[key] = await presetHead(id);
      owned('Preset $id', presetHeads[key]!, head?.presets[key]);
    }
    final equipment = EquipmentService(repository);
    final instanceHeads = <String, int>{};
    for (final key in blueprint.instances.keys) {
      final id = '$name-$key';
      instanceHeads[key] =
          latestInstances(
            await repository.equipmentInstanceRevisions(),
          )[id]?.number ??
          0;
      owned(
        'Equipment instance $id',
        instanceHeads[key]!,
        head?.instances[key],
      );
    }
    final graphHeads = <String, int>{};
    for (final key in blueprint.graphs.keys) {
      final id = '$name-$key';
      graphHeads[key] = await _graphHead(id);
      owned('Graph $id', graphHeads[key]!, head?.graphs[key]);
    }
    final programCurrent = blueprint.program == null
        ? 0
        : await programHead(name);
    if (blueprint.program != null)
      owned('Programme $name', programCurrent, head?.programRevision);
    final filled = await fill(
      blueprint,
      name,
      choices,
      {for (final e in workoutHeads.entries) e.key: e.value + 1},
      {for (final e in presetHeads.entries) e.key: e.value + 1},
      await _library(blueprint, library, adopt: true),
      {for (final e in graphHeads.entries) e.key: e.value + 1},
    );
    // Presets first: workout slots may pin their revisions.
    final presets = <String, int>{};
    for (final e in filled.presets.entries) {
      presets[e.key] = (await presetService.publish(
        e.value,
        presetHeads[e.key]!,
      )).number;
    }
    // Deloads too: slots name them. One already saved must be the same.
    for (final deload in filled.deloads.values) {
      await DeloadService(repository).save(deload);
    }
    final training = StoredTrainingService(repository);
    final workouts = <String, int>{};
    for (final e in filled.workouts.entries) {
      workouts[e.key] = (await training.publish(
        e.value,
        workoutHeads[e.key]!,
        requireCatalog: requireCatalog,
      )).number;
    }
    final instances = <String, int>{};
    for (final e in filled.instances.entries) {
      instances[e.key] = (await equipment.publishInstance(
        e.value,
        instanceHeads[e.key]!,
      )).number;
    }
    // Graphs after the workouts their plans pin, before the programme
    // days that pin them.
    final graphs = <String, int>{};
    final graphService = DerivedTargetGraphService(repository);
    for (final e in filled.graphs.entries) {
      graphs[e.key] = (await graphService.publish(
        e.value,
        graphHeads[e.key]!,
      )).number;
    }
    final program = filled.program == null
        ? null
        : (await programs.publish(filled.program!, programCurrent)).number;
    final receipt = BlueprintInstance(
      id: name,
      number: (head?.number ?? 0) + 1,
      blueprintId: blueprintId,
      blueprintRevision: number,
      choices: choices,
      workouts: workouts,
      programRevision: program,
      presets: presets,
      instances: instances,
      graphs: graphs,
    );
    await repository.insertBlueprintInstance(receipt);
    return receipt;
  });
}
