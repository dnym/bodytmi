import 'dart:math' as math;

import 'package:bodytmi_core/bodytmi_core.dart';

import 'food_archive_service.dart';
import 'food_service.dart';
import 'training_repository.dart';

const diarySuggestionPolicy = 'bodytmi-diary-suggestions/1';

/// Days after which a logged day counts half as much.
const suggestionHalfLifeDays = 14;

/// Days of diary read; counted back from the newest entry when the diary
/// has been left alone for longer than this.
const suggestionWindowDays = 180;

/// What a person is likely to log next, read from their own diary.
///
/// Each food (and each named quick entry) scores the sum over the days it was
/// logged of 0.5^(age / 14 days). Ageing multiplies every score alike, so a
/// break from logging does not reorder anything. `atMeal` ranks what was logged
/// at the asked meal by that meal's days alone; `other` is the rest. Every
/// item carries the amount logged last (at this meal when there is one) that
/// the food's latest revision still accepts.
final class DiarySuggestionService {
  const DiarySuggestionService(this.repository);
  final TrainingRepository repository;

  Future<Map<String, Object?>> suggest(
    String date, {
    String? meal,
    int limit = 12,
  }) => repository.transaction(() async {
    checkDate(date, 'date');
    if (limit < 1 || limit > 200) invalid('limit is from 1 to 200.');
    var entries = await repository.diaryEntries(
      fromDate: addDays(date, -suggestionWindowDays),
    );
    if (entries.isEmpty) {
      entries = await repository.diaryEntries();
      if (entries.isNotEmpty) {
        final newest = entries
            .map((e) => e.date)
            .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
        final from = addDays(newest, -suggestionWindowDays);
        entries = [
          for (final e in entries)
            if (e.date.compareTo(from) >= 0) e,
        ];
      }
    }

    final latest = {
      for (final r in await FoodService(repository).latest()) r.food.id: r,
    };
    final archived = (await FoodArchiveService(
      repository,
    ).archivedIds()).toSet();
    final food = FoodMath(await FoodService(repository).lookup());

    // Entries come oldest first, so the last of a list is the newest.
    final groups = <String, List<DiaryEntry>>{};
    for (final e in entries) {
      final key = switch (e) {
        DiaryEntry(:final food?) =>
          archived.contains(food.id) || !latest.containsKey(food.id)
              ? null
              : 'food:${food.id}',
        DiaryEntry(:final name?) => 'quick:${name.trim().toLowerCase()}',
        _ => null,
      };
      if (key != null) groups.putIfAbsent(key, () => []).add(e);
    }

    double score(Iterable<DiaryEntry> of) => {for (final e in of) e.date}.fold(
      0,
      (sum, d) =>
          sum +
          math.pow(0.5, daysBetween(d, date).abs() / suggestionHalfLifeDays),
    );

    Map<String, Object?> item(List<DiaryEntry> all, List<DiaryEntry> here) {
      final newest = all.last;
      final base = {
        'days': {for (final e in all) e.date}.length,
        'mealDays': {for (final e in here) e.date}.length,
        'lastDate': newest.date,
      };
      if (newest.food == null) {
        final e = here.isEmpty ? newest : here.last;
        return {
          'name': e.name,
          'quick': e.toJson()['quick'],
          'nutrition': e.nutrition(food).toJson(ids: const ['energy']),
          ...base,
        };
      }
      final revision = latest[newest.food!.id]!;
      FoodAmount? amount;
      Nutrition? nutrition;
      for (final e in [...here.reversed, ...all.reversed]) {
        try {
          nutrition = food.of(revision, e.amount!);
          amount = e.amount;
          break;
        } on BodyTmiException {
          // A portion the food no longer has; try an earlier amount.
        }
      }
      return {
        'food': foodRefToJson(revision.ref),
        'name': revision.food.name,
        if (amount != null) ...{
          'amount': amount.toJson(),
          'portionName': ?portionName(revision.food, amount),
          'nutrition': nutrition!.toJson(ids: const ['energy']),
        },
        ...base,
      };
    }

    final ranked = [
      for (final all in groups.values)
        (
          all: all,
          here: [
            for (final e in all)
              if (meal != null && e.meal == meal) e,
          ],
        ),
    ];
    List<Map<String, Object?>> top(
      Iterable<({List<DiaryEntry> all, List<DiaryEntry> here})> of,
      bool byMeal,
    ) {
      final scored =
          [
            for (final g in of)
              (
                score: score(byMeal ? g.here : g.all),
                value: item(g.all, g.here),
              ),
          ]..sort((a, b) {
            final c = b.score.compareTo(a.score);
            return c != 0
                ? c
                : '${a.value['name']}'.compareTo('${b.value['name']}');
          });
      return [for (final s in scored.take(limit)) s.value];
    }

    return {
      'policy': diarySuggestionPolicy,
      'date': date,
      'meal': ?meal,
      'atMeal': top(ranked.where((g) => g.here.isNotEmpty), true),
      'other': top(ranked.where((g) => g.here.isEmpty), false),
      'lastMeal': meal == null ? null : _lastMeal(entries, date, meal, food),
    };
  });

  /// The newest earlier day with at least two entries at [meal]: what
  /// `diary repeat` would copy.
  static Map<String, Object?>? _lastMeal(
    List<DiaryEntry> entries,
    String date,
    String meal,
    FoodMath food,
  ) {
    final days = <String, List<DiaryEntry>>{};
    for (final e in entries) {
      if (e.meal == meal && e.date.compareTo(date) < 0) {
        days.putIfAbsent(e.date, () => []).add(e);
      }
    }
    days.removeWhere((_, of) => of.length < 2);
    if (days.isEmpty) return null;
    final day = days.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    var total = Nutrition.empty;
    for (final e in days[day]!) {
      total += e.nutrition(food);
    }
    return {
      'date': day,
      'entries': days[day]!.length,
      'names': [
        for (final e in days[day]!)
          ?(e.food == null ? e.name : food.lookup(e.food!).food.name),
      ],
      'nutrition': total.toJson(ids: const ['energy']),
    };
  }
}

/// The display name of a declared portion, or null for other amounts.
String? portionName(Food food, FoodAmount amount) => switch (amount) {
  PortionAmount(:final portion) => food.portion(portion)?.name,
  _ => null,
};
