import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

/// Diet-record kind marking a food as archived: hidden from food lists and
/// pickers while diary entries and recipes that pin it keep it.
const foodArchiveKind = 'food-archive';

(String, int) decodeFoodArchive(Map<String, Object?> s) {
  checkKeys(s, {'foodId', 'archivedAt'});
  parseInstant(s['archivedAt'], 'archivedAt');
  return (identifier(s, 'foodId'), 1);
}

/// Archive, unarchive, usage and deletion of a food (APP-PLAN: delete for
/// good or keep history).
final class FoodArchiveService {
  const FoodArchiveService(this.repository);
  final TrainingRepository repository;

  /// Revisions, diary entries logging any revision, and other foods
  /// (recipes, any revision) using it as a component.
  Future<Map<String, Object?>> usage(String foodId) async {
    final revisions = await repository.foodRevisions(foodId: foodId);
    if (revisions.isEmpty)
      throw BodyTmiException('not_found', 'Food $foodId is not published.');
    final entries = [
      for (final e in await repository.diaryEntries())
        if (e.food?.id == foodId) e.id,
    ];
    final recipes = <String>{
      for (final r in await repository.foodRevisions())
        if (r.food.id != foodId &&
            r.food.components.any((c) => c.food.id == foodId))
          r.food.id,
    }.toList()..sort();
    final archived = (await repository.dietRecords(
      kind: foodArchiveKind,
    )).any((r) => r.id == foodId);
    return {
      'foodId': foodId,
      'name': revisions.last.food.name,
      'revisions': revisions.length,
      'diaryEntries': entries.length,
      'recipes': recipes,
      'archived': archived,
      'canDelete': entries.isEmpty && recipes.isEmpty,
      'canDeleteWithHistory': recipes.isEmpty,
    };
  }

  Future<List<String>> archivedIds() async => [
    for (final r in await repository.dietRecords(kind: foodArchiveKind)) r.id,
  ];

  Future<Map<String, Object?>> archive(String foodId, DateTime at) =>
      repository.transaction(() async {
        await usage(foodId); // must exist
        if (!(await archivedIds()).contains(foodId)) {
          await repository.saveDietRecord(
            DietRecord(foodArchiveKind, foodId, 1, {
              'foodId': foodId,
              'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
            }),
          );
        }
        return usage(foodId);
      });

  Future<Map<String, Object?>> unarchive(String foodId) =>
      repository.transaction(() async {
        await repository.deleteDietRecord(foodArchiveKind, foodId);
        return usage(foodId);
      });

  /// Deletes every revision of the food. Diary entries logging it need
  /// [withHistory], which deletes those entries too. A food that a recipe
  /// uses cannot be deleted; archive it, or change the recipe first.
  Future<Map<String, Object?>> delete(
    String foodId, {
    required bool confirm,
    bool withHistory = false,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a food requires confirm:true.');
    final u = await usage(foodId);
    final recipes = u['recipes']! as List;
    if (recipes.isNotEmpty)
      throw BodyTmiException(
        'conflict',
        'Food $foodId is used by ${recipes.join(', ')}; archive it instead.',
      );
    final entries = u['diaryEntries']! as int;
    if (entries > 0 && !withHistory)
      throw BodyTmiException(
        'conflict',
        'Food $foodId is logged in $entries diary entries; archive it, or '
            'delete it with those entries (withHistory:true).',
      );
    for (final e in await repository.diaryEntries()) {
      if (e.food?.id == foodId) await repository.deleteDiaryEntry(e.id);
    }
    await repository.deleteFood(foodId);
    await repository.deleteDietRecord(foodArchiveKind, foodId);
    try {
      await StoredTrainingService(repository).exportArchive();
    } on BodyTmiException catch (e) {
      throw BodyTmiException(
        'conflict',
        'Other records depend on food $foodId: ${e.message}',
      );
    }
    return u;
  });
}
