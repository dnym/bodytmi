import 'package:bodytmi_core/bodytmi_core.dart';

import 'body_service.dart';
import 'diary_service.dart' show diaryDayKind;
import 'plan_service.dart';
import 'planning_service.dart';
import 'practice_service.dart';
import 'series_registry.dart';
import 'training_repository.dart';

const inventoryPolicy = 'bodytmi-inventory/1';

/// What the profile holds (policy bodytmi-inventory/1): per domain the
/// record count and first and last local dates, the profile facts, active
/// diet plans, program runs, goals, routines and trials, and how many
/// daily series each source offers. Meant as the first call before
/// choosing series or digests; it reads nothing beyond counts and names.
final class Inventory {
  const Inventory(this.repository);
  final TrainingRepository repository;

  Future<Map<String, Object?>> show({String? date}) async {
    if (date != null) checkDate(date, 'date');
    Map<String, Object?> span(Iterable<String> dates) {
      final sorted = dates.toList()..sort();
      return {
        'records': sorted.length,
        'firstDate': sorted.firstOrNull,
        'lastDate': sorted.lastOrNull,
      };
    }

    Set<String> distinct(Iterable<String> dates) => dates.toSet();

    // Observations, per measure.
    final byMeasure = <String, List<String>>{};
    for (final r in await repository.observationRecords()) {
      if (r.deleted) continue;
      byMeasure
          .putIfAbsent(r.observation.measureId, () => [])
          .add(r.observation.localDate);
    }
    final measureIds = byMeasure.keys.toList()..sort();

    final diary = await repository.diaryEntries();
    final completeDays = {
      for (final r in await repository.dietRecords(kind: diaryDayKind))
        if (r.snapshot['status'] == 'complete') r.snapshot['date']! as String,
    };
    final sleep = await repository.sleepRecords();
    final activities = await repository.activityRecords();
    final practice = [
      for (final s in await PracticeService(repository).sessions())
        if (s.status == 'confirmed') s,
    ];
    final sessions = await repository.sessions();
    String localStart(TrainingSession s) =>
        formatInstant(s.startedAt, s.startOffsetMinutes).substring(0, 10);
    final finished = [
      for (final s in sessions)
        if (s.finishedAt != null) localStart(s),
    ];
    final imported = <String, int>{};
    for (final r in await repository.importedSessions()) {
      imported[r.namespace] = (imported[r.namespace] ?? 0) + 1;
    }
    final foods = {for (final r in await repository.foodRevisions()) r.food.id};

    final domains = <String, Object?>{
      'observations': {
        ...span([for (final d in byMeasure.values) ...d]),
        'measures': [
          for (final id in measureIds) {'measure': id, ...span(byMeasure[id]!)},
        ],
      },
      'diary': {
        ...span([for (final e in diary) e.date]),
        'days': distinct([for (final e in diary) e.date]).length,
        'completeDays': completeDays.length,
      },
      'sleep': span([for (final r in sleep) r.date]),
      'activity': span([for (final r in activities) r.date]),
      'practice': span([for (final s in practice) s.date]),
      'training': {
        ...span(finished),
        'inProgress': sessions.where((s) => s.finishedAt == null).length,
        'imported': {
          for (final e
              in (imported.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key))))
            e.key: e.value,
        },
      },
      'foods': {'own': foods.length},
    };

    final profile = (await BodyService(repository).profile())?.profile;
    final heights = [
      for (final r in await repository.observationRecords(measureId: 'height'))
        if (!r.deleted) r.observation,
    ]..sort((a, b) => a.localDate.compareTo(b.localDate));
    final latestHeight = heights.lastOrNull?.value;

    final plans = [
      for (final p in await PlanService(repository).plans())
        if (p.toJson()['status'] == 'active')
          {
            'id': p.toJson()['id'],
            'startDate': p.toJson()['startDate'],
            'programme': (p.toJson()['programme'] as Map?)?['id'],
          },
    ];
    final runs = [
      for (final r in await repository.programRuns())
        if (r.status == 'active' || r.status == 'paused')
          {
            'id': r.id,
            'program':
                at(r.toJson(), ['program', 'definition', 'name']) ??
                at(r.toJson(), ['program', 'definition', 'id']),
            'status': r.status,
          },
    ];
    final planning = PlanningService(repository);
    final goals = [
      for (final g in await planning.goals())
        if (g.json['status'] == 'active')
          {'id': g.json['id'], 'name': g.json['name']},
    ];
    final routines = [
      for (final r in await planning.routines())
        if (r.json['until'] == null ||
            date == null ||
            (r.json['until']! as String).compareTo(date) > 0)
          {'id': r.json['id'], 'name': r.json['name']},
    ];
    final trials = [
      for (final t in await planning.trials())
        if (t.json['conclusion'] == null)
          {'id': t.json['id'], 'question': t.json['question']},
    ];

    final perSource = <String, int>{};
    for (final (spec, _) in await SeriesRegistry(repository).catalog()) {
      perSource[spec.source] = (perSource[spec.source] ?? 0) + 1;
    }

    return {
      'policy': inventoryPolicy,
      'date': ?date,
      'domains': domains,
      'profile': {
        'sex': profile?.sex,
        'birthDate': profile?.birthDate,
        if (date != null) 'age': profile?.ageOn(date),
        'height': latestHeight is Map ? latestHeight : null,
        'timeZone': profile?.location?.timeZone,
      },
      'active': {
        'dietPlans': plans,
        'programRuns': runs,
        'goals': goals,
        'routines': routines,
        'trials': trials,
      },
      'series': {
        'bySource': perSource,
        'total': perSource.values.fold(0, (a, b) => a + b),
      },
      'commands': [
        'series list',
        'series get',
        'series stats',
        'digest period',
        'digest day',
        'digest changes',
        'today show',
      ],
    };
  }
}

Object? at(Map<String, Object?> json, List<String> path) {
  Object? v = json;
  for (final k in path) {
    if (v is! Map) return null;
    v = v[k];
  }
  return v;
}
