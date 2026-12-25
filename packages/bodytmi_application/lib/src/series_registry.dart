import 'package:bodytmi_core/bodytmi_core.dart';

import 'daily_metrics.dart';
import 'diary_service.dart' show diaryDayKind;
import 'observation_service.dart';
import 'practice_service.dart';
import 'training_repository.dart';

const seriesCatalogPolicy = 'bodytmi-series-catalog/1';
const seriesDataPolicy = 'bodytmi-series-data/1';

/// Sources a series name can start with, in catalog order.
/// The derived-series forms, listed by `series list`.
const derivedSeriesForms = [
  'ratio(A,B)',
  'difference(A,B)',
  'sum(A,B)',
  'latest(A,days)',
];

const seriesSources = [
  'measure',
  'food',
  'plan',
  'sleep',
  'activity',
  'practice',
  'training',
];

const _sleepFields = {
  'asleepMinutes': ('min', 'Minutes asleep in the main sleep ending that day.'),
  'sleepPeriodMinutes': (
    'min',
    'Minutes from sleep onset to final waking, main sleep.',
  ),
  'inBedMinutes': ('min', 'Minutes in bed, main sleep.'),
  'quality': ('rating', 'Rated sleep quality of the main sleep.'),
  'awakenings': ('count', 'Awakenings during the main sleep.'),
  'onsetClock': (
    'min after midnight',
    'Sleep onset, minutes after local midnight of the wake date '
        '(before midnight is negative).',
  ),
  'wakeClock': ('min after midnight', 'Final waking time.'),
  'audio': (
    'yes=1 no=0',
    'Audio to fall asleep to was played in the app that night (logged '
        'nights, from the first time it was used).',
  ),
  'midpointClock': ('min after midnight', 'Midpoint of the sleep period.'),
};

const _planGoals = ['energy', 'protein', 'carbohydrate', 'fat', 'fibre'];

/// One named daily series: what it measures and how a day's value is made.
/// [metric] is the [DailyMetric] that evaluates it (policy
/// bodytmi-daily-metric/1), so goals, trials and reviews can use the same
/// definition.
final class SeriesSpec {
  const SeriesSpec({
    required this.name,
    required this.source,
    this.metric,
    this.formula,
    required this.unit,
    required this.aggregation,
    required this.description,
  });
  final String name, source, unit, aggregation, description;
  final Map<String, Object?>? metric;

  /// For a derived series: {op, of: [series names], days?}.
  final Map<String, Object?>? formula;

  Map<String, Object?> toJson() => {
    'name': name,
    'source': source,
    'unit': unit,
    'aggregation': aggregation,
    'description': description,
    'metric': ?metric,
    'formula': ?formula,
  };
}

/// Days that have data for a series, from its raw records. For food and
/// plan series the [basis] is `completeDiaryDays`: only days marked
/// complete can have a value, and a nutrient unknown for an item on such a
/// day still leaves that day without one.
final class SeriesCoverage {
  SeriesCoverage(this.dates, [this.basis = 'records']);
  final Set<String> dates;
  final String basis;

  Map<String, Object?> toJson() {
    final sorted = dates.toList()..sort();
    return {
      'firstDate': sorted.firstOrNull,
      'lastDate': sorted.lastOrNull,
      'days': sorted.length,
      'basis': basis,
    };
  }
}

String _measureName(String id, Map<String, String> attributes) {
  final keys = attributes.keys.toList()..sort();
  return ['measure:$id', for (final k in keys) '$k=${attributes[k]}'].join(';');
}

SeriesSpec _measureSpec(MeasureDefinition m, Map<String, String> attributes) {
  final numeric = const {'quantity', 'rating', 'boolean'}.contains(m.kind);
  final aggregation = numeric ? m.summaries.first : 'count';
  final unit = aggregation == 'count'
      ? 'count'
      : switch (m.kind) {
          'quantity' => m.unit?.name ?? 'value',
          'rating' => 'rating ${m.scale!.minimum}–${m.scale!.maximum}',
          _ => 'yes=1 no=0',
        };
  return SeriesSpec(
    name: _measureName(m.id, attributes),
    source: 'measure',
    metric: {
      'source': 'observation',
      'measure': m.id,
      if (attributes.isNotEmpty) 'attributes': attributes,
      'summary': aggregation,
    },
    unit: unit,
    aggregation: aggregation,
    description: aggregation == 'count'
        ? 'Number of ${m.name} entries per day.'
        : '${m.name}: $aggregation of the day\'s observations'
              '${m.kind == 'quantity' ? ' in $unit' : ''}.',
  );
}

SeriesSpec _foodSpec(NutrientDefinition n) => SeriesSpec(
  name: 'food:${n.id}',
  source: 'food',
  metric: {'source': 'diary', 'nutrient': n.id, 'field': 'total'},
  unit: n.unit.name,
  aggregation: 'sum',
  description:
      '${n.english} eaten per diary day, on days marked complete whose '
      'items all declare it.',
);

const _lastIntake = SeriesSpec(
  name: 'food:last-intake-clock',
  source: 'food',
  metric: {'source': 'diary', 'nutrient': 'energy', 'field': 'lastIntakeClock'},
  unit: 'min after midnight',
  aggregation: 'last',
  description:
      'Time of the last entry with energy on a complete diary day, minutes '
      'after local midnight.',
);

SeriesSpec _planSpec(String goal) => SeriesSpec(
  name: 'plan:$goal',
  source: 'plan',
  metric: {'source': 'budget', 'goal': goal},
  unit: nutrient(goal).unit.name,
  aggregation: 'deviation',
  description:
      '${nutrient(goal).english} eaten minus the diet plan target (0 inside '
      'a target range) on complete days with a plan.',
);

SeriesSpec _sleepSpec(String field) => SeriesSpec(
  name: 'sleep:$field',
  source: 'sleep',
  metric: {'source': 'sleep', 'field': field},
  unit: _sleepFields[field]!.$1,
  aggregation: 'main sleep',
  description: _sleepFields[field]!.$2,
);

SeriesSpec _activitySpec(String by, String id) => SeriesSpec(
  name: 'activity:$by:$id',
  source: 'activity',
  metric: {'source': 'activity', by: id, 'field': 'minutes'},
  unit: 'min',
  aggregation: 'sum',
  description: by == 'kind'
      ? 'Minutes of $id activity per day.'
      : 'Minutes of activity counting toward $id per day.',
);

SeriesSpec _practiceSpec(String? id) => SeriesSpec(
  name: id == null ? 'practice:minutes' : 'practice:$id',
  source: 'practice',
  metric: {'source': 'practice', 'practiceId': ?id, 'field': 'minutes'},
  unit: 'min',
  aggregation: 'sum',
  description: id == null
      ? 'Minutes of confirmed practice sessions per day.'
      : 'Minutes of confirmed $id sessions per day.',
);

const _trainingFields = {
  'sessions': ('count', 'count', 'Finished workouts started that local day.'),
  'minutes': (
    'min',
    'sum',
    'Minutes from start to the end of training of finished workouts.',
  ),
  'sets': (
    'count',
    'sum',
    'Completed sets that are not warm-ups (planned or extra) of finished '
        'workouts; a substitute counts as the exercise it was done as.',
  ),
  'reps': (
    'rep',
    'sum',
    'Repetitions of those sets that log exactly one count.',
  ),
  'load': (
    'kg·rep',
    'sum',
    'Entered mass times repetitions of those sets that log exactly one mass '
        'and one count; loads as entered (per-side or per-implement '
        'conventions are not applied).',
  ),
};

SeriesSpec _trainingSpec(String field, [String? exerciseId]) {
  final (unit, aggregation, description) = _trainingFields[field]!;
  return SeriesSpec(
    name: exerciseId == null
        ? 'training:$field'
        : 'training:$field;exercise=$exerciseId',
    source: 'training',
    metric: {'source': 'training', 'field': field, 'exerciseId': ?exerciseId},
    unit: unit,
    aggregation: aggregation,
    description: exerciseId == null
        ? description
        : '$description Only exercise $exerciseId.',
  );
}

/// Names every daily series the profile has data for, and evaluates one by
/// name. Series names are stable identifiers:
///
/// * `measure:<id>[;<attribute>=<value>...]` (attributes sorted)
/// * `food:<nutrient>`, `food:last-intake-clock`
/// * `plan:<energy|protein|carbohydrate|fat|fibre>`
/// * `sleep:<field>`
/// * `activity:kind:<kind>`, `activity:category:<category>`
/// * `practice:minutes`, `practice:<practiceId>`
/// * `training:<sessions|minutes|sets|reps|load>[;exercise=<id>]`
final class SeriesRegistry {
  const SeriesRegistry(this.repository);
  final TrainingRepository repository;

  /// Every series with data, plus food and plan series once the diary has
  /// entries and practice series for defined practices (their coverage may
  /// be zero days), sorted by source then name.
  Future<List<(SeriesSpec, SeriesCoverage)>> catalog({String? source}) async {
    if (source != null && !seriesSources.contains(source))
      invalid('source is one of ${seriesSources.join(', ')}.');
    bool wants(String s) => source == null || source == s;
    final out = <(SeriesSpec, SeriesCoverage)>[];

    if (wants('measure')) {
      final measures = {
        for (final m in await ObservationService(repository).measures())
          m.id: m,
      };
      final dates = <String, (MeasureDefinition, Map<String, String>)>{};
      final days = <String, Set<String>>{};
      for (final r in await repository.observationRecords()) {
        if (r.deleted) continue;
        final o = r.observation;
        final m = measures[o.measureId];
        if (m == null) continue;
        final name = _measureName(m.id, o.attributes);
        dates[name] = (m, o.attributes);
        days.putIfAbsent(name, () => {}).add(o.localDate);
      }
      for (final e in dates.entries) {
        out.add((
          _measureSpec(e.value.$1, e.value.$2),
          SeriesCoverage(days[e.key]!),
        ));
      }
    }

    if (wants('food') || wants('plan')) {
      final complete = {
        for (final r in await repository.dietRecords(kind: diaryDayKind))
          if (r.snapshot['status'] == 'complete') r.snapshot['date']! as String,
      };
      if (complete.isNotEmpty || (await repository.diaryEntries()).isNotEmpty) {
        if (wants('food')) {
          for (final n in nutrients) {
            out.add((
              _foodSpec(n),
              SeriesCoverage(complete, 'completeDiaryDays'),
            ));
          }
          out.add((_lastIntake, SeriesCoverage(complete, 'completeDiaryDays')));
        }
        if (wants('plan')) {
          for (final g in _planGoals) {
            out.add((
              _planSpec(g),
              SeriesCoverage(complete, 'completeDiaryDays'),
            ));
          }
        }
      }
    }

    if (wants('sleep')) {
      final days = {
        for (final r in await repository.sleepRecords())
          if (r.isMain) r.date,
      };
      if (days.isNotEmpty) {
        for (final f in _sleepFields.keys) {
          out.add((_sleepSpec(f), SeriesCoverage(days)));
        }
      }
    }

    if (wants('activity')) {
      final kinds = <String, Set<String>>{};
      final categories = <String, Set<String>>{};
      for (final r in await repository.activityRecords()) {
        kinds.putIfAbsent(r.kind, () => {}).add(r.date);
        for (final c in r.countsToward) {
          categories.putIfAbsent(c, () => {}).add(r.date);
        }
      }
      for (final e in kinds.entries) {
        out.add((_activitySpec('kind', e.key), SeriesCoverage(e.value)));
      }
      for (final e in categories.entries) {
        out.add((_activitySpec('category', e.key), SeriesCoverage(e.value)));
      }
    }

    if (wants('practice')) {
      final all = <String>{};
      final byPractice = <String, Set<String>>{};
      for (final s in await PracticeService(repository).sessions()) {
        if (s.status != 'confirmed') continue;
        all.add(s.date);
        byPractice.putIfAbsent(s.practiceId, () => {}).add(s.date);
      }
      final defined = {
        for (final r in await PracticeService(repository).revisions())
          r.practice.id,
      };
      if (all.isNotEmpty || defined.isNotEmpty) {
        out.add((_practiceSpec(null), SeriesCoverage(all)));
        for (final id in {...defined, ...byPractice.keys}) {
          out.add((_practiceSpec(id), SeriesCoverage(byPractice[id] ?? {})));
        }
      }
    }

    if (wants('training')) {
      final days = <String>{};
      final byExercise = <String, Set<String>>{};
      for (final session in await repository.sessions()) {
        if (session.finishedAt == null) continue;
        final date = formatInstant(
          session.startedAt,
          session.startOffsetMinutes,
        ).substring(0, 10);
        days.add(date);
        for (final set in session.allSets) {
          if (set.status != SetStatus.completed || set.role == 'warmup')
            continue;
          final exercise =
              set.substitution?.composition.exerciseId ??
              session.definition.slots
                  .firstWhere((x) => x.id == set.slotId)
                  .exerciseId;
          byExercise.putIfAbsent(exercise, () => {}).add(date);
        }
      }
      if (days.isNotEmpty) {
        for (final f in _trainingFields.keys) {
          out.add((_trainingSpec(f), SeriesCoverage(days)));
        }
        for (final e in byExercise.entries) {
          for (final f in const ['sets', 'reps', 'load']) {
            out.add((_trainingSpec(f, e.key), SeriesCoverage(e.value)));
          }
        }
      }
    }

    final order = {
      for (var i = 0; i < seriesSources.length; i++) seriesSources[i]: i,
    };
    out.sort((a, b) {
      final s = order[a.$1.source]!.compareTo(order[b.$1.source]!);
      return s != 0 ? s : a.$1.name.compareTo(b.$1.name);
    });
    return out;
  }

  /// The series named [name]; a well-formed name needs no data.
  Future<SeriesSpec> spec(String name) => _spec(name, 0);

  Future<SeriesSpec> _spec(String name, int depth) async {
    if (name.contains('(')) return _derived(name, depth);
    final colon = name.indexOf(':');
    if (colon < 1) invalid('A series name is <source>:<id>, e.g. food:energy.');
    final source = name.substring(0, colon);
    final rest = name.substring(colon + 1);
    String id(String text) => identifier({'series id': text}, 'series id');
    switch (source) {
      case 'measure':
        final parts = rest.split(';');
        final m = await ObservationService(repository).measure(id(parts.first));
        final attributes = <String, String>{};
        for (final p in parts.skip(1)) {
          final eq = p.indexOf('=');
          if (eq < 1) invalid('A measure attribute is <key>=<value>.');
          attributes[id(p.substring(0, eq))] = id(p.substring(eq + 1));
        }
        requireSeries(m, attributes);
        return _measureSpec(m, attributes);
      case 'food':
        if (rest == 'last-intake-clock') return _lastIntake;
        return _foodSpec(nutrient(rest));
      case 'plan':
        if (!_planGoals.contains(rest))
          invalid('A plan series is plan:${_planGoals.join('|')}.');
        return _planSpec(rest);
      case 'sleep':
        if (!_sleepFields.containsKey(rest))
          invalid('A sleep series is sleep:${_sleepFields.keys.join('|')}.');
        return _sleepSpec(rest);
      case 'activity':
        final parts = rest.split(':');
        if (parts.length != 2 || !const {'kind', 'category'}.contains(parts[0]))
          invalid(
            'An activity series is activity:kind:<id> or '
            'activity:category:<id>.',
          );
        return _activitySpec(parts[0], id(parts[1]));
      case 'practice':
        return _practiceSpec(rest == 'minutes' ? null : id(rest));
      case 'training':
        final parts = rest.split(';');
        if (!_trainingFields.containsKey(parts.first) || parts.length > 2)
          invalid(
            'A training series is training:<${_trainingFields.keys.join('|')}>'
            '[;exercise=<id>].',
          );
        if (parts.length == 1) return _trainingSpec(parts.first);
        if (!parts[1].startsWith('exercise=') ||
            parts.first == 'sessions' ||
            parts.first == 'minutes')
          invalid('Only training sets, reps and load take ;exercise=<id>.');
        return _trainingSpec(
          parts.first,
          id(parts[1].substring('exercise='.length)),
        );
      default:
        invalid('A series source is one of ${seriesSources.join(', ')}.');
    }
  }

  /// [name]'s value for each local date in [from, until).
  Future<Map<String, Object?>> series(
    String name,
    String from,
    String until,
  ) async {
    final s = await spec(name);
    final days = await _values(s.name, from, until);
    return {
      'policy': seriesDataPolicy,
      'series': s.toJson(),
      'from': from,
      'until': until,
      'days': days.length,
      'daysWithValue': days.where((d) => d.value != null).length,
      'summary': describeValues(days),
      'values': [
        for (final d in days)
          {
            'date': d.date,
            'status': d.status,
            'value': ?(d.value == null ? null : round3(d.value!)),
          },
      ],
    };
  }

  /// [name]'s value for each date in [from, until).
  Future<List<DayValue>> values(String name, String from, String until) =>
      _values(name, from, until);

  Future<List<DayValue>> _values(String name, String from, String until) async {
    final s = await spec(name);
    final f = s.formula;
    if (f == null) {
      return DailyMetricService(
        repository,
      ).evaluate(DailyMetric.fromJson(s.metric), from, until);
    }
    final of = [for (final n in f['of']! as List) n as String];
    if (f['op'] == 'latest') {
      final days = f['days']! as int;
      final values = await _values(of.single, addDays(from, -days + 1), until);
      return carryLatest(values, days).sublist(days - 1);
    }
    return combineSeries(
      f['op']! as String,
      await _values(of[0], from, until),
      await _values(of[1], from, until),
    );
  }

  /// `ratio(A,B)`, `difference(A,B)`, `sum(A,B)` or `latest(A,days)`, with
  /// series names (themselves possibly derived, up to 4 levels) as A and B.
  Future<SeriesSpec> _derived(String name, int depth) async {
    if (depth >= 4) invalid('Derived series nest at most 4 levels.');
    final open = name.indexOf('(');
    if (!name.endsWith(')') || open < 1)
      invalid('A derived series is op(A,B), e.g. ratio(food:protein,…).');
    final op = name.substring(0, open);
    final args = splitSeriesArguments(
      name.substring(open + 1, name.length - 1),
    );
    switch (op) {
      case 'ratio' || 'difference' || 'sum':
        if (args.length != 2) invalid('$op takes two series.');
        final a = await _spec(args[0], depth + 1);
        final b = await _spec(args[1], depth + 1);
        if (op != 'ratio' && a.unit != b.unit)
          invalid(
            '$op needs series in the same unit, not ${a.unit} and '
            '${b.unit}.',
          );
        final canonical = '$op(${a.name},${b.name})';
        return SeriesSpec(
          name: canonical,
          source: 'derived',
          formula: {
            'op': op,
            'of': [a.name, b.name],
          },
          unit: op == 'ratio' ? '${a.unit}/${b.unit}' : a.unit,
          aggregation: op,
          description: switch (op) {
            'ratio' =>
              '${a.name} divided by ${b.name} on days both are '
                  'known (a zero divisor leaves the day unknown).',
            'difference' => '${a.name} minus ${b.name} on days both are known.',
            _ => '${a.name} plus ${b.name} on days both are known.',
          },
        );
      case 'latest':
        if (args.length != 2)
          invalid('latest takes a series and a number of days.');
        final a = await _spec(args[0], depth + 1);
        final days = int.tryParse(args[1]);
        if (days == null || days < 1 || days > 366)
          invalid('latest takes 1–366 days.');
        return SeriesSpec(
          name: 'latest(${a.name},$days)',
          source: 'derived',
          formula: {
            'op': 'latest',
            'of': [a.name],
            'days': days,
          },
          unit: a.unit,
          aggregation: 'latest within $days days',
          description:
              'The most recent known value of ${a.name} on that day '
              'or up to ${days - 1} days before.',
        );
      default:
        invalid('A derived series op is ratio, difference, sum or latest.');
    }
  }

  /// Generic statistic [op] over [name] in [from, until) (policy
  /// bodytmi-series-stats/1). [options] holds the op's own fields; fields
  /// another op uses are refused rather than ignored.
  Future<Map<String, Object?>> stats(
    String op,
    String name,
    String from,
    String until,
    Map<String, Object?> options,
  ) async {
    const allowed = {
      'summary': <String>{},
      'resample': {'period', 'how', 'weekStart'},
      'rolling': {'window', 'how', 'minKnown'},
      'trend': {'per'},
      'compare': {'baseline'},
      'weekday': <String>{},
      'threshold': {'condition'},
      'correlate': {'other', 'lag'},
      'split': {'other', 'lag', 'condition'},
      'distribution': {'buckets', 'width'},
      'outliers': {'window', 'minKnown', 'threshold'},
      'changepoints': {'maxPoints', 'minSegment', 'penalty'},
      'loadRatio': {'acuteDays', 'chronicDays'},
    };
    final fields = allowed[op];
    if (fields == null) invalid('op is one of ${allowed.keys.join(', ')}.');
    final extra = options.keys.toSet().difference(fields);
    if (extra.isNotEmpty) invalid('$op does not take ${extra.join(', ')}.');
    checkDate(from, 'from');
    checkDate(until, 'until');
    final days = rangeDays(from, until);
    if (days < 1 || days > 3660) invalid('A range spans 1–3660 days.');
    int integer(String key, int fallback, int min, int max) {
      final v = options[key] ?? fallback;
      if (v is! int || v < min || v > max)
        invalid('$key is an integer $min–$max.');
      return v;
    }

    String text(String key, String fallback) {
      final v = options[key] ?? fallback;
      if (v is! String) invalid('$key is a string.');
      return v;
    }

    double? number(Map<String, Object?> j, String key) {
      final v = j[key];
      if (v == null) return null;
      if (v is num) return v.toDouble();
      if (v is String && double.tryParse(v) != null) return double.parse(v);
      invalid('$key is a number or decimal string.');
    }

    ValueCondition condition() {
      final j = jsonObject(options['condition'], 'condition');
      checkKeys(j, {'relation', 'value', 'minimum', 'maximum'});
      return ValueCondition(
        requiredString(j, 'relation'),
        value: number(j, 'value'),
        minimum: number(j, 'minimum'),
        maximum: number(j, 'maximum'),
      );
    }

    final s = await spec(name);
    final out = <String, Object?>{
      'policy': seriesStatsPolicy,
      'op': op,
      'series': {'name': s.name, 'unit': s.unit, 'aggregation': s.aggregation},
      'from': from,
      'until': until,
    };
    Future<List<DayValue>> main() => _values(name, from, until);
    switch (op) {
      case 'summary':
        out['result'] = statsSummary(await main());
      case 'resample':
        final period = options['period'];
        if (period is! String) invalid('resample takes period week|month.');
        out['result'] = {
          'period': period,
          'how': text('how', 'mean'),
          'buckets': statsResample(
            await main(),
            period: period,
            how: text('how', 'mean'),
            weekStart: integer('weekStart', 1, 1, 7),
          ),
        };
      case 'rolling':
        final window = integer('window', 7, 2, 366);
        final lead = window - 1;
        final values = await _values(name, addDays(from, -lead), until);
        out['result'] = {
          'window': window,
          'how': text('how', 'mean'),
          'values': statsRolling(
            values,
            window: window,
            how: text('how', 'mean'),
            lead: lead,
            minKnown: integer('minKnown', 1, 1, window),
          ),
        };
      case 'trend':
        out['result'] = statsTrend(await main(), per: text('per', 'week'));
      case 'compare':
        final String bFrom, bUntil;
        if (options['baseline'] == null) {
          (bFrom, bUntil) = shiftRange(from, until, -days);
        } else {
          final b = jsonObject(options['baseline'], 'baseline');
          checkKeys(b, {'from', 'until'});
          bFrom = checkDate(b['from'], 'baseline from');
          bUntil = checkDate(b['until'], 'baseline until');
          final n = rangeDays(bFrom, bUntil);
          if (n < 1 || n > 3660) invalid('A baseline spans 1–3660 days.');
        }
        out['baseline'] = {'from': bFrom, 'until': bUntil};
        out['result'] = statsCompare(
          await main(),
          await _values(name, bFrom, bUntil),
        );
      case 'weekday':
        out['result'] = statsWeekday(await main());
      case 'threshold':
        out['result'] = statsThreshold(await main(), condition());
      case 'correlate' || 'split':
        final otherName = options['other'];
        if (otherName is! String) invalid('$op takes other (a series name).');
        final lag = integer('lag', 0, -366, 366);
        final other = await spec(otherName);
        final (oFrom, oUntil) = shiftRange(from, until, lag);
        final b = await _values(otherName, oFrom, oUntil);
        out['other'] = {
          'name': other.name,
          'unit': other.unit,
          'aggregation': other.aggregation,
          'from': oFrom,
          'until': oUntil,
        };
        out['result'] = op == 'correlate'
            ? statsCorrelate(await main(), b, lag: lag)
            : statsSplit(await main(), b, condition(), lag: lag);
      case 'outliers':
        final window = integer('window', 28, 7, 366);
        final values = await _values(name, addDays(from, -window), until);
        out['result'] = statsOutliers(
          values,
          lead: window,
          window: window,
          minKnown: integer('minKnown', 7, 3, window),
          threshold: number(options, 'threshold') ?? 3.5,
        );
      case 'loadRatio':
        // Only where a day without a record means no load.
        if (!const {'training', 'activity', 'practice'}.contains(s.source))
          invalid(
            'loadRatio counts days without a value as zero, so it takes a '
            'training, activity or practice series.',
          );
        final chronic = integer('chronicDays', 28, 2, 366);
        final acute = integer('acuteDays', 7, 1, chronic - 1);
        out['result'] = statsLoadRatio(
          await _values(name, addDays(from, -(chronic - 1)), until),
          lead: chronic - 1,
          acute: acute,
          chronic: chronic,
        );
      case 'changepoints':
        out['result'] = statsChangePoints(
          await main(),
          maxPoints: integer('maxPoints', 3, 1, 20),
          minSegment: integer('minSegment', 7, 3, 366),
          penalty: number(options, 'penalty'),
        );
      case 'distribution':
        final width = number(options, 'width');
        final buckets = options['buckets'];
        if (buckets != null && buckets is! int)
          invalid('buckets is an integer.');
        out['result'] = statsDistribution(
          await main(),
          buckets: buckets as int? ?? (width == null ? 10 : null),
          width: width,
        );
    }
    return out;
  }
}
