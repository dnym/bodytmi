import 'package:bodytmi_core/bodytmi_core.dart';

import 'body_service.dart';
import 'diary_service.dart';
import 'diet_service.dart';
import 'food_service.dart';
import 'training_repository.dart';

/// Nordic reference values (NNR 2023) against mean intake over complete
/// diary days. Reference values describe intake averaged over time, so they
/// are kept apart from your own plan targets and never change them.
final class ReferenceService {
  const ReferenceService(this.repository);
  final TrainingRepository repository;

  /// With [by] `week` (Monday-based) or `month`, the same comparison is
  /// repeated for each calendar week or month inside the range (clipped to
  /// it), each with the body mass in force at its end, so a shortfall that
  /// persists can be told from one odd period.
  Future<Map<String, Object?>> assess(
    String from,
    String until, {
    String context = 'health',
    String? by,
  }) => repository.transaction(() async {
    checkDate(from, 'from');
    checkDate(until, 'until');
    final count = daysBetween(from, until);
    if (count < 1 || count > 366) invalid('A reference period is 1–366 days.');
    if (by != null && by != 'week' && by != 'month')
      invalid('by is week or month.');
    final last = addDays(until, -1);
    final profile = (await BodyService(repository).profile())?.profile;
    final sex = profile?.sex;
    final age = profile?.ageOn(last);
    if (sex == null || age == null)
      invalid('Reference values need sex and birth date in the profile.');
    final references = nnr2023References(sex, age);

    final math = FoodMath(await FoodService(repository).lookup());
    final entries = await repository.diaryEntries(
      fromDate: from,
      untilDate: until,
    );
    final marks = {
      for (final r in await repository.dietRecords(kind: diaryDayKind))
        (r.snapshot['date']! as String): DiaryDayMark.fromJson(r.snapshot),
    };
    final complete = <String, Nutrition>{};
    for (var i = 0; i < count; i++) {
      final date = addDays(from, i);
      var total = Nutrition.empty;
      var n = 0;
      for (final e in entries) {
        if (e.date != date) continue;
        total += e.nutrition(math);
        n++;
      }
      if (diaryDayStatus(marks[date], n) == 'complete') complete[date] = total;
    }
    // An empty complete day declares every nutrient as zero.
    bool known(Nutrition d, String id) =>
        d.items == 0 || d.status(id) == 'known';
    Fraction value(Nutrition d, String id) =>
        d.items == 0 ? Fraction.zero : d.display(id)!;

    Future<
      ({List<Map<String, Object?>> rows, int days, Map<String, Object?>? mass})
    >
    compare(String from, String until) async {
      final days = [
        for (final e in complete.entries)
          if (e.key.compareTo(from) >= 0 && e.key.compareTo(until) < 0) e.value,
      ];
      MeanIntake mean(String id) {
        var sum = Fraction.zero;
        var n = 0, partial = 0;
        for (final d in days) {
          if (known(d, id)) {
            sum += value(d, id);
            n++;
          } else {
            partial++;
          }
        }
        return (
          value: n == 0 ? null : sum / Fraction.integer(n),
          days: n,
          partialDays: partial,
        );
      }

      JointMean joint(List<String> parts) {
        final ids = ['energy', ...parts];
        final sums = {for (final id in ids) id: Fraction.zero};
        var n = 0;
        for (final d in days) {
          if (!ids.every((id) => known(d, id))) continue;
          for (final id in ids) {
            sums[id] = sums[id]! + value(d, id);
          }
          n++;
        }
        if (n == 0) return (energyKcal: null, parts: const {}, days: 0);
        final div = Fraction.integer(n);
        return (
          energyKcal: sums['energy']! / div,
          parts: {for (final p in parts) p: sums[p]! / div},
          days: n,
        );
      }

      final inputs = await DietService(
        repository,
      ).currentInputs('${until}T00:00:00Z', context: context);
      final mass = inputs.frozen['mass'] as Map<String, Object?>?;
      return (
        rows: assessReferences(
          references,
          mean: mean,
          joint: joint,
          bodyMassKg: mass == null
              ? null
              : Fraction.parse(mass['value']! as String),
        ),
        days: days.length,
        mass: mass,
      );
    }

    String key(Map<String, Object?> row) => '${row['nutrient']}:${row['kind']}';
    Map<String, List<String>> grouped(List<Map<String, Object?>> rows) {
      final out = <String, List<String>>{};
      for (final r in rows) {
        final relation = r['relation']! as String;
        if (relation != 'information')
          out.putIfAbsent(relation, () => []).add(key(r));
      }
      return out;
    }

    final whole = await compare(from, until);
    final rows = whole.rows;
    final mass = whole.mass;
    List<Map<String, Object?>>? periods;
    if (by != null) {
      periods = [];
      final counts = <String, Map<String, int>>{};
      var start = from;
      while (start.compareTo(until) < 0) {
        final d = DateTime.parse('${start}T00:00:00Z');
        var end = by == 'week'
            ? addDays(start, 8 - d.weekday)
            : DateTime.utc(
                d.year,
                d.month + 1,
              ).toIso8601String().substring(0, 10);
        if (end.compareTo(until) > 0) end = until;
        final part = await compare(start, end);
        for (final r in part.rows) {
          final c = counts.putIfAbsent(key(r), () => {});
          final relation = r['relation']! as String;
          c[relation] = (c[relation] ?? 0) + 1;
        }
        periods.add({
          'from': start,
          'until': end,
          'completeDays': part.days,
          'relations': grouped(part.rows),
        });
        start = end;
      }
      for (final r in rows) {
        if (r['relation'] != 'information') r['byPeriod'] = counts[key(r)];
      }
    }
    return {
      'policy': nnr2023Policy,
      'source':
          'Nordic Nutrition Recommendations 2023 (Nordic Council of '
          'Ministers), adult tables.',
      'from': from,
      'until': until,
      'sex': sex,
      'age': age,
      'completeDays': whole.days,
      'days': count,
      'bodyMass': mass,
      if (whole.days < 7)
        'warning':
            'Reference values describe intake averaged over time; fewer '
            'than 7 complete days say little about adequacy.',
      'notModelled':
          'Pregnancy, lactation and children; vitamin K, pantothenic acid, '
          'biotin, choline, copper, fluoride, manganese and molybdenum are '
          'not in the food vocabulary.',
      'summary': grouped(rows),
      'by': ?by,
      'periods': ?periods,
      'references': rows,
      'notCompared': nnr2023NotCompared,
    };
  });
}
