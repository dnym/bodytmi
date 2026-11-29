import 'package:bodytmi_core/bodytmi_core.dart';
import 'training_repository.dart';

/// Authoring for the shared exercise/implementation catalog. Catalog entries
/// are descriptive only; they decide nothing and change no prescription.
final class CatalogService {
  const CatalogService(this.repository);
  final TrainingRepository repository;

  Future<ExerciseRevision> exerciseRevision(String id, [int? number]) async {
    final all =
        (await repository.exerciseRevisions())
            .where(
              (r) =>
                  r.exercise.id == id && (number == null || r.number == number),
            )
            .toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    return all.firstOrNull ??
        (throw const BodyTmiException(
          'not_found',
          'Exercise revision not found.',
        ));
  }

  Future<ImplementationRevision> implementationRevision(
    String id, [
    int? number,
  ]) async {
    final all =
        (await repository.implementationRevisions())
            .where(
              (r) =>
                  r.implementation.id == id &&
                  (number == null || r.number == number),
            )
            .toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    return all.firstOrNull ??
        (throw const BodyTmiException(
          'not_found',
          'Implementation revision not found.',
        ));
  }

  Future<ExerciseRevision> publishExercise(
    ExerciseDefinition exercise,
    int expectedRevision,
  ) => repository.transaction(() async {
    final all = await repository.exerciseRevisions();
    validateExerciseRevisions(all);
    final matches = all.where((r) => r.exercise.id == exercise.id).toList()
      ..sort((a, b) => b.number.compareTo(a.number));
    final before = matches.firstOrNull;
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Exercise revision changed.');
    final next = ExerciseRevision.publish(exercise, previous: before);
    await repository.insertExerciseRevision(next);
    return next;
  });

  Future<ImplementationRevision> publishImplementation(
    ExerciseImplementation implementation,
    int expectedRevision,
  ) => repository.transaction(() async {
    final exercises = await repository.exerciseRevisions();
    validateExerciseRevisions(exercises);
    if (!exercises.any((r) => r.exercise.id == implementation.exerciseId))
      throw const BodyTmiException(
        'not_found',
        'Implementation references an exercise that is not published.',
      );
    final all = await repository.implementationRevisions();
    validateImplementationRevisions(all, exercises);
    final matches =
        all.where((r) => r.implementation.id == implementation.id).toList()
          ..sort((a, b) => b.number.compareTo(a.number));
    final before = matches.firstOrNull;
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException(
        'conflict',
        'Implementation revision changed.',
      );
    final next = ImplementationRevision.publish(
      implementation,
      previous: before,
    );
    await repository.insertImplementationRevision(next);
    return next;
  });

  /// Copies a reference-dataset exercise into the profile catalog, with its
  /// source (dataset, ID, version) and muscles. Picking it again returns the
  /// same exercise. An existing exercise of the same name and ID without a
  /// source (from the starter catalog, say) is linked instead of copied
  /// twice; another one under that ID gets a fresh ID. [exerciseId] links
  /// an explicit exercise.
  Future<({ExerciseRevision revision, bool published})> adoptFromDataset(
    ExerciseDataset dataset,
    String datasetId, {
    String? exerciseId,
  }) => repository.transaction(() async {
    final e =
        dataset.exercise(datasetId) ??
        (throw BodyTmiException(
          'not_found',
          'No exercise $datasetId in ${dataset.id}.',
        ));
    final latest = <String, ExerciseRevision>{};
    for (final r in await repository.exerciseRevisions()) {
      final had = latest[r.exercise.id];
      if (had == null || r.number > had.number) latest[r.exercise.id] = r;
    }
    bool fromHere(ExerciseRevision r) =>
        r.exercise.source?.dataset == dataset.id &&
        dataset.exercise(r.exercise.source!.id)?.id == e.id;
    if (exerciseId == null) {
      for (final r in latest.values) {
        if (fromHere(r)) return (revision: r, published: false);
      }
    }
    var id = exerciseId ?? e.slug;
    final existing = latest[id];
    final link =
        existing != null &&
        (exerciseId != null ||
            (existing.exercise.source == null &&
                existing.exercise.name?.toLowerCase().trim() ==
                    e.name.toLowerCase().trim()));
    if (existing != null && !link) {
      var n = 2;
      while (latest.containsKey('${e.slug}-$n')) {
        n++;
      }
      id = '${e.slug}-$n';
    }
    final before = link ? existing.exercise.toJson() : <String, Object?>{};
    final definition = ExerciseDefinition.fromJson({
      ...before,
      'id': id,
      'name': before['name'] ?? e.name,
      'source': {'dataset': dataset.id, 'id': e.id, 'version': dataset.version},
      'muscles': {
        'primary': e.primary,
        if (e.secondary.isNotEmpty) 'secondary': e.secondary,
      },
    });
    final revision = await publishExercise(
      definition,
      link ? existing.number : 0,
    );
    return (revision: revision, published: true);
  });
}
