import 'package:bodytmi_core/bodytmi_core.dart';

import 'food_service.dart';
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
  /// [withHistory], which deletes those entries too, or [keepEaten], which
  /// turns each into a quick entry with the nutrients it gave (those known
  /// for all of it), so past intake stays; named after the food unless
  /// [keepName] is false.
  /// A food that a recipe uses cannot be deleted; archive it, or change
  /// the recipe first.
  Future<Map<String, Object?>> delete(
    String foodId, {
    required bool confirm,
    bool withHistory = false,
    bool keepEaten = false,
    bool keepName = true,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a food requires confirm:true.');
    if (withHistory && keepEaten)
      invalid('Choose one of withHistory and keepEaten.');
    final u = await usage(foodId);
    final recipes = u['recipes']! as List;
    if (recipes.isNotEmpty)
      throw BodyTmiException(
        'conflict',
        'Food $foodId is used by ${recipes.join(', ')}; archive it instead.',
      );
    final entries = u['diaryEntries']! as int;
    if (entries > 0 && !withHistory && !keepEaten)
      throw BodyTmiException(
        'conflict',
        'Food $foodId is logged in $entries diary entries; archive it, '
            'delete it with those entries (withHistory:true), or keep what '
            'was eaten as quick entries (keepEaten:true).',
      );
    final math = FoodMath(await FoodService(repository).lookup());
    for (final e in await repository.diaryEntries()) {
      if (e.food?.id != foodId) continue;
      if (withHistory) {
        await repository.deleteDiaryEntry(e.id);
      } else {
        await repository.saveDiaryEntry(
          eatenEntry(e, math, keepName: keepName),
        );
      }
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
    return {...u, if (keepEaten) 'keptAsQuickEntries': entries};
  });
}

/// [entry] (logging a food) as a quick entry of what it gave: named after
/// the food (and amount, when a mass or volume) unless [keepName] is
/// false, declaring each nutrient
/// known for all of it in its display unit to three decimals; salt or
/// sodium derived from the other is left to be derived again (estimated
/// water is kept, since a quick entry has no mass to estimate it from). The id,
/// time, date, meal, notes and import origin stay; the version goes up.
DiaryEntry eatenEntry(DiaryEntry entry, FoodMath math, {bool keepName = true}) {
  final food = math.lookup(entry.food!).food;
  final n = entry.nutrition(math);
  final quick = <String, Object?>{
    for (final id in n.values.keys)
      if (n.status(id) == 'known' &&
          !(const {'salt', 'sodium'}.contains(id) &&
              (n.derived[id] ?? 0) == n.items))
        id: {
          'value': n.display(id)!.round(fractionDigits: 3).toString(),
          'unit': nutrient(id).unit.name,
        },
  };
  if (quick.isEmpty)
    throw BodyTmiException(
      'conflict',
      'Diary entry ${entry.id} has no nutrient known for all of it; '
          'delete it, or the food with its entries.',
    );
  final name = switch (entry.amount!) {
    QuantityAmount(:final quantity) =>
      '${food.name}, ${quantity.enteredValue} ${quantity.enteredUnit.name}',
    _ => food.name,
  };
  final json = {...entry.toJson()}
    ..remove('food')
    ..remove('amount');
  return DiaryEntry.fromJson({
    ...json,
    'version': entry.version + 1,
    'quick': quick,
    if (keepName) 'name': name.length > 200 ? name.substring(0, 200) : name,
  });
}
