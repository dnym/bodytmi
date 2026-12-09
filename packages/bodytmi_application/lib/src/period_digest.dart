import 'package:bodytmi_core/bodytmi_core.dart';

import 'diary_service.dart' show diaryDayKind;
import 'series_registry.dart';
import 'training_repository.dart';

const periodDigestPolicy = 'bodytmi-period-digest/1';
const dayDigestPolicy = 'bodytmi-day-digest/1';
const changeDigestPolicy = 'bodytmi-change-digest/1';

const _maxDigestDays = 366;
const _foodHeadlines = ['energy', 'protein', 'carbohydrate', 'fat', 'fibre'];
const _sleepHeadlines = [
  'asleepMinutes',
  'sleepPeriodMinutes',
  'onsetClock',
  'wakeClock',
  'midpointClock',
  'quality',
];
const _healthMass = 'measure:body-mass;context=health';

/// A compact, cross-domain overview of one period (policy
/// bodytmi-period-digest/1), meant as the usual first call before asking
/// about details. It is built from registry series only:
///
/// * every measure series, every activity kind, practice minutes and the
///   training sessions, minutes, sets and load totals that have data in
///   the period or its baseline;
/// * the primary food nutrients and the last intake time, plan deviations
///   for energy and protein, protein per kg of body mass (with the last
///   weigh-in of the past 7 days), and the main sleep fields.
///
/// Each series gets its known days, mean, SD, min, max, a sum where daily
/// values add up, a weekly trend from 7 known days, and the change from
/// the baseline (by default the equal-length period just before).
/// `changes` lists the largest relative mean changes; clock times and
/// plan deviations are not ranked by percentage. Descriptive only.
/// The series the period and day digests report, from the [catalog]:
/// every measure series, activity kind, practice minutes, training
/// sessions/minutes/sets/load, the primary food nutrients and last intake
/// time, plan energy/protein, protein per kg and the main sleep fields.
List<String> digestHeadlines(List<(SeriesSpec, SeriesCoverage)> catalog) {
  final listed = {for (final (spec, _) in catalog) spec.name};
  return [
    for (final (spec, _) in catalog)
      if (spec.source == 'measure' ||
          spec.source == 'activity' && spec.name.startsWith('activity:kind:') ||
          spec.name == 'practice:minutes' ||
          const {
            'training:sessions',
            'training:minutes',
            'training:sets',
            'training:load',
          }.contains(spec.name))
        spec.name,
    for (final n in _foodHeadlines)
      if (listed.contains('food:$n')) 'food:$n',
    if (listed.contains('food:last-intake-clock')) 'food:last-intake-clock',
    for (final g in ['energy', 'protein'])
      if (listed.contains('plan:$g')) 'plan:$g',
    if (listed.contains('food:protein') && listed.contains(_healthMass))
      'ratio(food:protein,latest($_healthMass,7))',
    for (final f in _sleepHeadlines)
      if (listed.contains('sleep:$f')) 'sleep:$f',
  ];
}

final class PeriodDigest {
  const PeriodDigest(this.repository);
  final TrainingRepository repository;

  Future<Map<String, Object?>> digest(
    String from,
    String until, {
    String? baselineFrom,
    String? baselineUntil,
  }) async {
    checkDate(from, 'from');
    checkDate(until, 'until');
    final days = rangeDays(from, until);
    if (days < 1 || days > _maxDigestDays)
      invalid('A digest spans 1–$_maxDigestDays days.');
    if ((baselineFrom == null) != (baselineUntil == null))
      invalid('A baseline has from and until.');
    final (bFrom, bUntil) = baselineFrom == null
        ? shiftRange(from, until, -days)
        : (
            checkDate(baselineFrom, 'baseline from'),
            checkDate(baselineUntil, 'baseline until'),
          );
    final bDays = rangeDays(bFrom, bUntil);
    if (bDays < 1 || bDays > _maxDigestDays)
      invalid('A baseline spans 1–$_maxDigestDays days.');

    final registry = SeriesRegistry(repository);
    final names = digestHeadlines(await registry.catalog());

    final series = <Map<String, Object?>>[];
    final noData = <String>[];
    final ranked = <(String, double)>[];
    for (final name in names) {
      final spec = await registry.spec(name);
      final now = await registry.values(name, from, until);
      final before = await registry.values(name, bFrom, bUntil);
      final known = now.where((d) => d.value != null).length;
      final baseKnown = before.where((d) => d.value != null).length;
      if (known == 0 && baseKnown == 0) {
        noData.add(name);
        continue;
      }
      final summary = statsSummary(now);
      final additive = spec.aggregation == 'sum' || spec.aggregation == 'count';
      final entry = <String, Object?>{
        'name': spec.name,
        'unit': spec.unit,
        'aggregation': spec.aggregation,
        'known': known,
        if (known > 0) ...{
          'mean': summary['mean'],
          'sd': summary['sd'],
          'min': summary['min'],
          'max': summary['max'],
          if (additive) 'sum': summary['sum'],
        },
      };
      if (known >= 7) {
        final t = statsTrend(now);
        entry['trendPerWeek'] = {
          'slope': t['slope'],
          'low': t['low'],
          'high': t['high'],
        };
      }
      final c = statsCompare(now, before);
      entry['baseline'] = {
        'known': baseKnown,
        if (baseKnown > 0) 'mean': (c['baseline']! as Map)['mean'],
        if (c['status'] == 'compared') ...{
          'meanDifference': c['meanDifference'],
          'meanPercentChange': c['meanPercentChange'],
        },
      };
      final percent = c['meanPercentChange'];
      if (percent is double &&
          !spec.unit.contains('after midnight') &&
          spec.source != 'plan') {
        ranked.add((spec.name, percent));
      }
      series.add(entry);
    }
    ranked.sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));

    return {
      'policy': periodDigestPolicy,
      'from': from,
      'until': until,
      'days': days,
      'baseline': {'from': bFrom, 'until': bUntil, 'days': bDays},
      'series': series,
      'changes': [
        for (final (name, percent) in ranked.take(5))
          {'name': name, 'meanPercentChange': percent},
      ],
      'noData': noData,
      'notes': [
        'Means are over known days only; days without data are not zero.',
        'Food and plan series only have values on diary days marked '
            'complete.',
        'Changes describe the data; they do not show causes.',
      ],
    };
  }

  /// One date (policy bodytmi-day-digest/1): each headline series' value
  /// that day beside its usual level, the known days, mean and SD of the
  /// [usualDays] days before, and how far the day is from that mean (also
  /// in SDs when there are at least 3 usual values). Headline series
  /// without a value that day are named under noValue. The diary day's
  /// mark (complete or not) says whether food values can exist.
  Future<Map<String, Object?>> day(String date, {int usualDays = 28}) async {
    checkDate(date, 'date');
    if (usualDays < 7 || usualDays > 366) invalid('usualDays is 7–366.');
    final registry = SeriesRegistry(repository);
    final names = digestHeadlines(await registry.catalog());
    final usualFrom = addDays(date, -usualDays);
    final series = <Map<String, Object?>>[];
    final noValue = <String>[];
    for (final name in names) {
      final spec = await registry.spec(name);
      final all = await registry.values(name, usualFrom, addDays(date, 1));
      final today = all.last.value;
      if (today == null) {
        noValue.add(spec.name);
        continue;
      }
      final usual = all.sublist(0, all.length - 1);
      final v = [
        for (final d in usual)
          if (d.value != null) d.value!,
      ];
      final summary = statsSummary(usual);
      final mean = summary['mean'] as double?;
      final sd = summary['sd'] as double?;
      series.add({
        'name': spec.name,
        'unit': spec.unit,
        'aggregation': spec.aggregation,
        'value': round3(today),
        'usual': {
          'from': usualFrom,
          'until': date,
          'known': v.length,
          'mean': ?mean,
          'sd': ?sd,
        },
        if (mean != null) 'difference': round3(today - mean),
        if (sd != null && sd > 0 && v.length >= 3)
          'differenceInSd': round3((today - mean!) / sd),
      });
    }
    String? mark;
    for (final r in await repository.dietRecords(kind: diaryDayKind)) {
      if (r.snapshot['date'] == date) mark = r.snapshot['status'] as String?;
    }
    return {
      'policy': dayDigestPolicy,
      'date': date,
      'diaryDay': mark,
      'series': series,
      'noValue': noValue,
      'notes': [
        'Usual values are the $usualDays days before, known days only.',
        'Food values exist only when the diary day is marked complete.',
        'Routines and goals for the day: today show.',
      ],
    };
  }

  /// Every catalog series compared between a period and a baseline
  /// (policy bodytmi-change-digest/1), ranked by the size of the mean
  /// change in baseline SDs. A series needs [minKnown] known days in both
  /// periods and some spread in the baseline to be ranked; the rest are
  /// counted. Up to [limit] changes are returned, each with both means,
  /// the difference, the difference in SDs and, when the baseline mean is
  /// not zero and the unit is not a clock time, the percent change.
  Future<Map<String, Object?>> changes(
    String from,
    String until, {
    String? baselineFrom,
    String? baselineUntil,
    int minKnown = 3,
    int limit = 10,
  }) async {
    if (minKnown < 2 || minKnown > 366) invalid('minKnown is 2–366.');
    if (limit < 1 || limit > 100) invalid('limit is 1–100.');
    final (bFrom, bUntil, days, bDays) = _ranges(
      from,
      until,
      baselineFrom,
      baselineUntil,
    );
    final registry = SeriesRegistry(repository);
    final catalog = await registry.catalog();
    final ranked = <(double, Map<String, Object?>)>[];
    var tooFew = 0, noSpread = 0;
    for (final (spec, _) in catalog) {
      final now = await registry.values(spec.name, from, until);
      final before = await registry.values(spec.name, bFrom, bUntil);
      final a = [
        for (final d in now)
          if (d.value != null) d.value!,
      ];
      final b = [
        for (final d in before)
          if (d.value != null) d.value!,
      ];
      if (a.length < minKnown || b.length < minKnown) {
        tooFew++;
        continue;
      }
      final c = statsCompare(now, before);
      final sd = (c['baseline']! as Map)['sd'] as double?;
      if (sd == null || sd == 0) {
        noSpread++;
        continue;
      }
      final diff = c['meanDifference']! as double;
      final clock = spec.unit.contains('after midnight');
      ranked.add((
        (diff / sd).abs(),
        {
          'name': spec.name,
          'unit': spec.unit,
          'aggregation': spec.aggregation,
          'mean': (c['range']! as Map)['mean'],
          'known': a.length,
          'baselineMean': (c['baseline']! as Map)['mean'],
          'baselineKnown': b.length,
          'baselineSd': sd,
          'difference': diff,
          'differenceInSd': round3(diff / sd),
          if (!clock && c['meanPercentChange'] != null)
            'percentChange': c['meanPercentChange'],
        },
      ));
    }
    ranked.sort((x, y) => y.$1.compareTo(x.$1));
    return {
      'policy': changeDigestPolicy,
      'from': from,
      'until': until,
      'days': days,
      'baseline': {'from': bFrom, 'until': bUntil, 'days': bDays},
      'compared': ranked.length,
      'tooFewDays': tooFew,
      'noBaselineSpread': noSpread,
      'changes': [for (final (_, c) in ranked.take(limit)) c],
      'notes': [
        'Ranked by |mean difference| / baseline SD over known days.',
        'Many series are compared, so some large changes are chance.',
        'Changes describe the data; they do not show causes.',
      ],
    };
  }

  (String, String, int, int) _ranges(
    String from,
    String until,
    String? baselineFrom,
    String? baselineUntil,
  ) {
    checkDate(from, 'from');
    checkDate(until, 'until');
    final days = rangeDays(from, until);
    if (days < 1 || days > _maxDigestDays)
      invalid('A digest spans 1–$_maxDigestDays days.');
    if ((baselineFrom == null) != (baselineUntil == null))
      invalid('A baseline has from and until.');
    final (bFrom, bUntil) = baselineFrom == null
        ? shiftRange(from, until, -days)
        : (
            checkDate(baselineFrom, 'baseline from'),
            checkDate(baselineUntil, 'baseline until'),
          );
    final bDays = rangeDays(bFrom, bUntil);
    if (bDays < 1 || bDays > _maxDigestDays)
      invalid('A baseline spans 1–$_maxDigestDays days.');
    return (bFrom, bUntil, days, bDays);
  }
}
