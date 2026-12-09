import 'package:bodytmi_core/bodytmi_core.dart';

import 'daily_metrics.dart';
import 'diary_service.dart' show diaryDayKind;
import 'observation_service.dart';
import 'practice_service.dart';
import 'training_repository.dart';

const seriesCatalogPolicy = 'bodytmi-series-catalog/1';
const seriesDataPolicy = 'bodytmi-series-data/1';

/// Sources a series name can start with, in catalog order.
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
    required this.metric,
    required this.unit,
    required this.aggregation,
    required this.description,
  });
  final String name, source, unit, aggregation, description;
  final Map<String, Object?> metric;

  Map<String, Object?> toJson() => {
    'name': name,
    'source': source,
    'unit': unit,
    'aggregation': aggregation,
    'description': description,
    'metric': metric,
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

const _trainingSessions = SeriesSpec(
  name: 'training:sessions',
  source: 'training',
  metric: {'source': 'training', 'field': 'sessions'},
  unit: 'count',
  aggregation: 'count',
  description: 'Finished workouts started that local day.',
);

/// Names every daily series the profile has data for, and evaluates one by
/// name. Series names are stable identifiers:
///
/// * `measure:<id>[;<attribute>=<value>...]` (attributes sorted)
/// * `food:<nutrient>`, `food:last-intake-clock`
/// * `plan:<energy|protein|carbohydrate|fat|fibre>`
/// * `sleep:<field>`
/// * `activity:kind:<kind>`, `activity:category:<category>`
/// * `practice:minutes`, `practice:<practiceId>`
/// * `training:sessions`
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
      final days = {
        for (final s in await repository.sessions())
          if (s.finishedAt != null)
            formatInstant(s.startedAt, s.startOffsetMinutes).substring(0, 10),
      };
      if (days.isNotEmpty) out.add((_trainingSessions, SeriesCoverage(days)));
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
  Future<SeriesSpec> spec(String name) async {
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
        if (rest != 'sessions')
          invalid('A training series is training:sessions.');
        return _trainingSessions;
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
    final metric = DailyMetric.fromJson(s.metric);
    final days = await DailyMetricService(
      repository,
    ).evaluate(metric, from, until);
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
}
