import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'catalog_removal_service.dart';
import 'diary_service.dart';
import 'diet_service.dart';
import 'food_archive_service.dart';
import 'food_service.dart';
import 'plan_service.dart';
import 'planning_service.dart';
import 'day_timer_service.dart';
import 'practice_service.dart';
import 'review_service.dart';
import 'session_codec.dart';
import 'sleep_service.dart';
import 'training_max_service.dart';
import 'training_repository.dart';
import 'water_service.dart' show waterExtraKind;
import 'workout_archive_service.dart';

const clearPolicy = 'bodytmi-clear/1';

/// Areas of logged records, in the order they are cleared. With a date
/// only what is dated before it goes.
const clearRecordAreas = [
  'body',
  'steps',
  'water',
  'journal',
  'measures',
  'food-diary',
  'sleep',
  'activities',
  'practice-sessions',
  'workouts',
  'imported-workouts',
];

/// Areas of things set up rather than logged, in the order they are
/// cleared. Always whole; never dated.
const clearSetupAreas = [
  'foods',
  'training-setup',
  'gyms',
  'goals',
  'practices',
  'diet-plans',
  'measure-definitions',
];

const _bodyMeasures = ['body-mass', 'body-fat', 'circumference', 'skinfold'];
const _journalMeasures = ['symptom', 'pain', 'illness', 'mood', 'energy-level'];

final class _Rollback implements Exception {
  const _Rollback();
}

final class _Cleared {
  _Cleared(this.deleted, [this.kept = const []]);
  final Map<String, int> deleted;
  final List<Map<String, Object?>> kept;
}

Never _blocked(String message) => throw BodyTmiException('conflict', message);

/// Mass delete by area (policy bodytmi-clear/1): clears whole areas of the
/// profile for good, such as the food diary or every logged workout,
/// leaving everything else as it is.
///
/// Record areas hold what was logged; an optional local date limits them
/// to what is dated before it (cutting from the start keeps what is left
/// consistent). A program run is cleared as a whole: with a date, only a
/// run whose workouts all started before it. Setup areas hold what was
/// set up (foods, workouts and programs, gyms, goals, practices, diet
/// plans, own measures); they are never dated and never take records
/// along, so an area whose records remain is blocked until those are
/// cleared too.
///
/// Everything is tried in one transaction and kept only when the whole
/// profile still validates. When the selection as a whole does not, each
/// area is tried on its own in order, and the ones that cannot go are
/// reported as blocked with the reason. Profile facts, settings, height
/// and saved import mappings are in no area.
final class ClearService {
  const ClearService(this.repository);
  final TrainingRepository repository;

  /// Every area with what clearing it would delete, each counted on its
  /// own and without checking whether it could go. Writes nothing.
  Future<Map<String, Object?>> areas({String? before}) async {
    if (before != null) checkDate(before, 'before');
    final out = <Map<String, Object?>>[];
    try {
      await repository.transaction(() async {
        for (final area in [...clearRecordAreas, ...clearSetupAreas]) {
          try {
            await repository.transaction(() async {
              out.add(
                _view(area, await _clear(area, before, false, counting: true)),
              );
              throw const _Rollback();
            });
          } on _Rollback {
            // Counted; nothing kept.
          }
        }
        throw const _Rollback();
      });
    } on _Rollback {
      // Nothing is written.
    }
    return {'policy': clearPolicy, 'before': ?before, 'areas': out};
  }

  /// What clearing [areas] would delete and which of them are blocked.
  /// Writes nothing.
  Future<Map<String, Object?>> preview(
    List<String> areas, {
    String? before,
    bool keepEaten = false,
  }) => _run(areas, before, keepEaten, apply: false);

  /// Clears [areas] for good. Nothing is deleted when any of them is
  /// blocked.
  Future<Map<String, Object?>> apply(
    List<String> areas, {
    String? before,
    bool keepEaten = false,
    required bool confirm,
  }) {
    if (!confirm) invalid('Clearing data requires confirm:true.');
    return _run(areas, before, keepEaten, apply: true);
  }

  Map<String, Object?> _view(String area, _Cleared c) => {
    'area': area,
    'kind': clearRecordAreas.contains(area) ? 'records' : 'setup',
    'deleted': {
      for (final e in c.deleted.entries)
        if (e.value > 0) e.key: e.value,
    },
    'total': c.deleted.values.fold<int>(0, (a, b) => a + b),
    if (c.kept.isNotEmpty) 'kept': c.kept,
  };

  Future<void> _validate() => StoredTrainingService(repository).exportArchive();

  Future<Map<String, Object?>> _run(
    List<String> areas,
    String? before,
    bool keepEaten, {
    required bool apply,
  }) async {
    if (before != null) checkDate(before, 'before');
    const all = [...clearRecordAreas, ...clearSetupAreas];
    if (areas.isEmpty) invalid('Name at least one area to clear.');
    for (final a in areas) {
      if (!all.contains(a)) invalid('Unknown area $a.');
    }
    if (areas.toSet().length != areas.length)
      invalid('Areas must be distinct.');
    final ordered = [
      for (final a in all)
        if (areas.contains(a)) a,
    ];
    final cleared = <String, _Cleared>{};
    final blocked = <String, String>{};
    Future<void> work() async {
      try {
        await repository.transaction(() async {
          for (final a in ordered) {
            cleared[a] = await _clear(a, before, keepEaten);
          }
          await _validate();
        });
      } on BodyTmiException {
        // Not as a whole: find which areas can go, each given the ones
        // before it that could.
        cleared.clear();
        for (final a in ordered) {
          try {
            await repository.transaction(() async {
              cleared[a] = await _clear(a, before, keepEaten);
              await _validate();
            });
          } on BodyTmiException catch (e) {
            cleared.remove(a);
            blocked[a] = e.message;
          }
        }
      }
      if (apply && blocked.isNotEmpty)
        _blocked(
          'Nothing was deleted. '
          '${[for (final e in blocked.entries) '${e.key}: ${e.value}'].join(' ')}',
        );
      if (!apply) throw const _Rollback();
    }

    try {
      await repository.transaction(work);
    } on _Rollback {
      // A preview writes nothing.
    }
    final views = [
      for (final a in ordered)
        if (blocked[a] case final reason?)
          {
            'area': a,
            'kind': clearRecordAreas.contains(a) ? 'records' : 'setup',
            'blocked': reason,
          }
        else
          _view(a, cleared[a]!),
    ];
    return {
      'policy': clearPolicy,
      'before': ?before,
      if (keepEaten) 'keepEaten': true,
      'applied': apply,
      'areas': views,
      'total': views.fold<int>(0, (n, v) => n + ((v['total'] as int?) ?? 0)),
    };
  }

  Future<_Cleared> _clear(
    String area,
    String? before,
    bool keepEaten, {
    bool counting = false,
  }) async => switch (area) {
    'body' => _observations(_bodyMeasures, before),
    'steps' => _observations(const ['steps'], before),
    'water' => _water(before),
    'journal' => _observations(_journalMeasures, before),
    'measures' => _observations(await _ownMeasures(), before),
    'food-diary' => _diary(before),
    'sleep' => _sleep(before),
    'activities' => _activities(before),
    'practice-sessions' => _practiceSessions(before),
    'workouts' => _workouts(before),
    'imported-workouts' => _imported(before),
    'foods' => _foods(keepEaten, counting),
    'training-setup' => _trainingSetup(counting),
    'gyms' => _gyms(),
    'goals' => _goals(),
    'practices' => _practices(counting),
    'diet-plans' => _dietPlans(),
    'measure-definitions' => _measureDefinitions(counting),
    _ => invalid('Unknown area $area.'),
  };

  bool _old(String date, String? before) =>
      before == null || date.compareTo(before) < 0;

  Future<List<String>> _ownMeasures() async {
    final builtIn = {for (final m in builtInMeasures) m.id};
    return [
      for (final m in currentMeasures(await repository.measureRevisions()))
        if (!builtIn.contains(m.id)) m.id,
    ];
  }

  Future<_Cleared> _observations(List<String> measures, String? before) async {
    var n = 0;
    for (final id in measures) {
      n += (await repository.observationRecords(
        measureId: id,
        untilDate: before,
      )).where((r) => !r.deleted).length;
      await repository.deleteObservations(id, untilDate: before);
    }
    return _Cleared({'observations': n});
  }

  Future<_Cleared> _water(String? before) async {
    final drinks = await _observations(const ['water-intake'], before);
    return _Cleared({
      ...drinks.deleted,
      'dayExtras': await _records(waterExtraKind, (r) => _old(r.id, before)),
    });
  }

  /// Deletes the diet records of [kind] that [where] selects; counts ids.
  Future<int> _records(String kind, [bool Function(DietRecord)? where]) async {
    final ids = <String>{};
    for (final r in await repository.dietRecords(kind: kind)) {
      if (where == null || where(r)) ids.add(r.id);
    }
    for (final id in ids) {
      await repository.deleteDietRecord(kind, id);
    }
    return ids.length;
  }

  Future<_Cleared> _diary(String? before) async {
    final entries = await repository.diaryEntries(untilDate: before);
    for (final e in entries) {
      await repository.deleteDiaryEntry(e.id);
    }
    return _Cleared({
      'diaryEntries': entries.length,
      'dayMarks': await _records(
        diaryDayKind,
        (r) => _old('${r.snapshot['date']}', before),
      ),
    });
  }

  Future<_Cleared> _sleep(String? before) async {
    final records = await repository.sleepRecords(untilDate: before);
    for (final r in records) {
      await repository.deleteSleepRecord(r.id);
    }
    return _Cleared({
      'sleepRecords': records.length,
      'dayMarks': await _records(
        sleepDayKind,
        (r) => _old('${r.snapshot['date']}', before),
      ),
      'audioPlays': await _records(
        sleepAudioPlayKind,
        (r) => _old(SleepAudioPlay.fromJson(r.snapshot).date, before),
      ),
    });
  }

  Future<_Cleared> _activities(String? before) async {
    final records = await repository.activityRecords(untilDate: before);
    for (final r in records) {
      await repository.deleteActivityRecord(r.id);
    }
    return _Cleared({'activities': records.length});
  }

  Future<_Cleared> _practiceSessions(String? before) async {
    var n = 0;
    for (final s in await PracticeService(repository).sessions()) {
      if (!_old(s.date, before)) continue;
      if (s.clockId != null) await repository.deleteTimingActivity(s.clockId!);
      await repository.deleteDietRecord(practiceSessionKind, s.id);
      n++;
    }
    return _Cleared({
      'practiceSessions': n,
      'dayTimerRuns': await _records(
        dayTimerRunKind,
        (r) => _old(DayTimerRun.fromJson(r.snapshot).date, before),
      ),
    });
  }

  Future<_Cleared> _workouts(String? before) async {
    final sessions = await repository.sessions();
    bool old(TrainingSession s) => _old(
      formatInstant(s.startedAt, s.startOffsetMinutes).substring(0, 10),
      before,
    );
    final runOf = {
      for (final b in await repository.sessionPrograms()) b.sessionId: b.runId,
    };
    final byRun = <String, List<TrainingSession>>{};
    for (final s in sessions) {
      if (runOf[s.id] case final run?) byRun.putIfAbsent(run, () => []).add(s);
    }
    final doomed = <String>{};
    final kept = <Map<String, Object?>>[];
    var runs = 0;
    final maxes = await repository.dietRecords(kind: trainingMaxKind);
    for (final run in await repository.programRuns()) {
      final own = byRun[run.id] ?? const <TrainingSession>[];
      if (own.isEmpty) {
        // Nothing logged: a run still open is setup, not history.
        if (run.status == 'active' || run.status == 'paused') continue;
        if (!_old(
          formatInstant(run.startedAt, run.startOffsetMinutes).substring(0, 10),
          before,
        ))
          continue;
      } else if (!own.every(old)) {
        final earlier = own.where(old).length;
        if (earlier > 0)
          kept.add({
            'runId': run.id,
            'programId': run.program.definition.id,
            'sessions': earlier,
            'reason': 'The run also has workouts on or after the date.',
          });
        continue;
      }
      await repository.deleteProgramRun(run.id);
      for (final r in maxes) {
        if (r.snapshot['runId'] == run.id)
          await repository.deleteDietRecord(r.kind, r.id);
      }
      doomed.addAll(own.map((s) => s.id));
      runs++;
    }
    for (final s in sessions) {
      if (!runOf.containsKey(s.id) && old(s)) doomed.add(s.id);
    }
    for (final a in await repository.sharedLeverApplications()) {
      if (doomed.contains(a.originSessionId))
        await repository.deleteSharedLeverApplication(a.linkId, a.sequence);
    }
    for (final id in doomed) {
      await repository.deleteSession(id);
    }
    // Reconciliation receipts whose base decision went with a session.
    for (var changed = true; changed;) {
      changed = false;
      final receipts = await repository.progressionReconciliations();
      final anchors = {
        for (final d in await repository.progressionDecisions()) d.id,
        for (final r in receipts) r.id,
        for (final r in await repository.linkRetirements()) r.id,
      };
      for (final r in receipts) {
        if (r.previousApplication != null &&
            !anchors.contains(r.previousApplication)) {
          await repository.deleteProgressionReconciliation(r.id);
          changed = true;
        }
      }
    }
    // Targets prefilled from a deleted session keep their values and lose
    // the history source, as when one session is deleted.
    for (final other in await repository.sessions()) {
      if (!other.sets.any(
        (set) => set.sources.values.any((x) => doomed.contains(x.sessionId)),
      ))
        continue;
      final json = jsonObject(
        jsonDecode(jsonEncode(other.toJson())),
        'session',
      );
      for (final set in jsonList(json, 'sets')) {
        jsonObject(
          (set! as Map)['sources'],
          'sources',
        ).removeWhere((_, v) => doomed.contains((v! as Map)['sessionId']));
      }
      json['contentVersion'] = other.contentVersion + 1;
      await repository.updateSession(sessionFromJson(json));
    }
    return _Cleared({'sessions': doomed.length, 'runs': runs}, kept);
  }

  Future<_Cleared> _imported(String? before) async {
    var n = 0;
    for (final r in await repository.importedSessions()) {
      if (!_old(r.session.date, before)) continue;
      await repository.deleteImportedSession(r.namespace, r.session.sourceId);
      n++;
    }
    return _Cleared({'importedSessions': n});
  }

  Future<_Cleared> _foods(bool keepEaten, bool counting) async {
    final foods = {for (final r in await repository.foodRevisions()) r.food.id};
    final logging = [
      for (final e in await repository.diaryEntries())
        if (e.food != null) e,
    ];
    var converted = 0;
    if (logging.isNotEmpty && !counting) {
      if (!keepEaten)
        _blocked(
          '${logging.length} diary entries log your foods; clear the food '
          'diary without a date as well, or keep what was eaten as quick '
          'entries (keepEaten:true).',
        );
      final math = FoodMath(await FoodService(repository).lookup());
      for (final e in logging) {
        await repository.saveDiaryEntry(eatenEntry(e, math));
        converted++;
      }
    }
    for (final id in foods) {
      await repository.deleteFood(id);
    }
    await _records(foodArchiveKind);
    return _Cleared(
      {'foods': foods.length},
      [
        if (converted > 0) {'keptAsQuickEntries': converted},
      ],
    );
  }

  Future<int> _catalog(String kind) async {
    final ids = await repository.catalogRecordIds(kind);
    for (final id in ids) {
      await repository.deleteCatalogRecord(kind, id);
    }
    if (removableCatalogKinds.contains(kind))
      await _records(catalogArchiveKind(kind));
    return ids.length;
  }

  Future<_Cleared> _trainingSetup(bool counting) async {
    if (!counting && (await repository.sessions()).isNotEmpty)
      _blocked(
        'Logged workouts remain; clear logged workouts without a date as '
        'well.',
      );
    final runs = await repository.programRuns();
    for (final run in runs) {
      await repository.deleteProgramRun(run.id);
    }
    await _records(trainingMaxKind);
    final programs = {
      for (final r in await repository.programRevisions()) r.definition.id,
    };
    final workouts = {
      for (final r in await repository.revisions()) r.definition.id,
    };
    final deleted = <String, int>{
      'runs': runs.length,
      'blueprintInstances': await _catalog('blueprint-instance'),
      'blueprints': await _catalog('blueprint'),
    };
    for (final id in programs) {
      await repository.deleteProgram(id);
    }
    await _records(programArchiveKind);
    deleted['programs'] = programs.length;
    deleted['links'] = await _catalog('link');
    deleted['graphs'] = await _catalog('graph');
    for (final id in workouts) {
      await repository.deleteWorkout(id);
    }
    await _records(workoutArchiveKind);
    deleted['workouts'] = workouts.length;
    deleted['presets'] = await _catalog('preset');
    deleted['families'] = await _catalog('family');
    deleted['implementations'] = await _catalog('implementation');
    deleted['exercises'] = await _catalog('exercise');
    return _Cleared(deleted);
  }

  Future<_Cleared> _gyms() async {
    final named = {
      for (final r in await repository.revisions())
        for (final slot in r.definition.slots) ?slot.equipmentId,
    };
    final deleted = <String, int>{
      'instances': await _catalog('instance'),
      'gyms': await _catalog('gym'),
    };
    var equipment = 0, kept = 0;
    for (final id in await repository.catalogRecordIds('equipment')) {
      if (named.contains(id)) {
        kept++;
        continue;
      }
      await repository.deleteCatalogRecord('equipment', id);
      await repository.deleteDietRecord(catalogArchiveKind('equipment'), id);
      equipment++;
    }
    deleted['equipment'] = equipment;
    return _Cleared(deleted, [
      if (kept > 0)
        {'equipment': kept, 'reason': 'Kinds of equipment your workouts name.'},
    ]);
  }

  Future<_Cleared> _goals() async => _Cleared({
    'goals': await _records(goalKind),
    'routineChecks': await _records(routineCheckKind),
    'routines': await _records(routineKind),
    'trials': await _records(trialKind),
    'reviews': await _records(savedReviewKind),
  });

  Future<_Cleared> _practices(bool counting) async {
    if (!counting) {
      if ((await repository.dietRecords(
            kind: practiceSessionKind,
          )).isNotEmpty ||
          (await repository.dietRecords(kind: dayTimerRunKind)).isNotEmpty)
        _blocked(
          'Practice sessions remain; clear practice sessions without a date '
          'as well.',
        );
      final by = [
        for (final kind in const [
          routineKind,
          goalKind,
          trialKind,
          savedReviewKind,
        ])
          for (final r in await repository.dietRecords(kind: kind))
            if (jsonEncode(r.snapshot).contains('"practiceId":'))
              '$kind ${r.id}',
      ]..sort();
      if (by.isNotEmpty)
        _blocked(
          'Practices are used by ${by.join(', ')}; clear goals, routines, '
          'trials and reviews as well.',
        );
    }
    final n = await _records(practiceKind);
    await _records(practiceArchiveKind);
    final dayTimers = await _records(dayTimerKind);
    await _records(dayTimerArchiveKind);
    return _Cleared({'practices': n, 'dayTimers': dayTimers});
  }

  Future<_Cleared> _dietPlans() async {
    final deleted = <String, int>{
      'proposals': await _records(planProposalKind),
      'plans': await _records(bodyPlanKind),
      'dietRuns': await _records(dietRunKind),
      'cycles': await _records(dietCycleKind),
      'dayTypes': await _records(dayTypeKind),
    };
    await _records(catalogArchiveKind('cycle'));
    await _records(catalogArchiveKind('daytype'));
    return _Cleared(deleted);
  }

  Future<_Cleared> _measureDefinitions(bool counting) async {
    final own = await _ownMeasures();
    if (!counting) {
      var values = 0;
      for (final id in own) {
        values += (await repository.observationRecords(
          measureId: id,
        )).where((r) => !r.deleted).length;
      }
      if (values > 0)
        _blocked(
          '$values values of your own measures remain; clear your own '
          'measures\' values without a date as well.',
        );
      bool names(Object? v) => switch (v) {
        {'measure': final String m} when own.contains(m) => true,
        Map<Object?, Object?> m => m.values.any(names),
        List<Object?> l => l.any(names),
        _ => false,
      };
      final by = [
        for (final r in await repository.dietRecords())
          if (names(r.snapshot)) '${r.kind} ${r.id}',
      ]..sort();
      if (by.isNotEmpty)
        _blocked('Your own measures are used by ${by.join(', ')}.');
    }
    for (final id in own) {
      await repository.deleteMeasureHistory(id);
      await repository.deleteCatalogRecord('measure', id);
      await repository.deleteDietRecord(catalogArchiveKind('measure'), id);
    }
    return _Cleared({'measures': own.length});
  }
}
