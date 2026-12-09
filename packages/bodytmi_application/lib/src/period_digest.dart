import 'package:bodytmi_core/bodytmi_core.dart';

import 'series_registry.dart';
import 'training_repository.dart';

const periodDigestPolicy = 'bodytmi-period-digest/1';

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
    final catalog = await registry.catalog();
    final listed = {for (final (spec, _) in catalog) spec.name};
    final names = <String>[
      for (final (spec, _) in catalog)
        if (spec.source == 'measure' ||
            spec.source == 'activity' &&
                spec.name.startsWith('activity:kind:') ||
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
}
