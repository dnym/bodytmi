import 'package:bodytmi_core/bodytmi_core.dart';

import 'daily_metrics.dart';
import 'observation_service.dart';
import 'plan_service.dart';
import 'practice_service.dart';
import 'sleep_service.dart';
import 'training_repository.dart';

const goalKind = 'goal';
const routineKind = 'routine';
const routineCheckKind = 'routine-check';
const trialKind = 'trial';
const savedReviewKind = 'saved-review';

String routineCheckId(String routineId, String date) =>
    '$routineId-${date.replaceAll('-', '')}';

/// Goals, routines, trials and saved reviews (APP-PLAN 4.6). A missing log
/// is not a missed goal; there are no streaks.
final class PlanningService {
  const PlanningService(this.repository);
  final TrainingRepository repository;

  DailyMetricService get _metrics => DailyMetricService(repository);

  Future<List<Map<String, Object?>>> _records(String kind) async => [
    for (final r in await repository.dietRecords(kind: kind)) r.snapshot,
  ];

  /// Saves a versioned record: version 1 creates (id must be new), later
  /// versions replace when [expectedVersion] matches.
  Future<Map<String, Object?>> _save(
    String kind,
    Map<String, Object?> input,
    int expectedVersion,
    Map<String, Object?> Function(Map<String, Object?>) parse,
  ) => repository.transaction(() async {
    if (input.containsKey('version'))
      invalid('The service assigns the version.');
    final id = identifier(input, 'id');
    final before = (await _records(
      kind,
    )).where((r) => r['id'] == id).firstOrNull;
    if (((before?['version'] as int?) ?? 0) != expectedVersion)
      throw BodyTmiException('conflict', 'The $kind $id changed or exists.');
    final next = parse({...input, 'version': expectedVersion + 1});
    await repository.saveDietRecord(DietRecord(kind, id, 1, next));
    return next;
  });

  Future<Map<String, Object?>> _one(String kind, String id) async =>
      (await _records(kind)).where((r) => r['id'] == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'No $kind $id.'));

  // Goals.

  Future<Goal> saveGoal(Map<String, Object?> goal, int expectedVersion) async =>
      Goal.fromJson(
        await _save(
          goalKind,
          {'status': 'active', ...goal},
          expectedVersion,
          (j) => Goal.fromJson(j).toJson(),
        ),
      );

  Future<Goal> goal(String id) async => Goal.fromJson(await _one(goalKind, id));

  Future<List<Goal>> goals() async => [
    for (final r in await _records(goalKind)) Goal.fromJson(r),
  ];

  /// Policy bodytmi-goal-progress/1: the goal metric from its start to
  /// [asOfDate] (inclusive, or the goal end), aggregated and compared with
  /// the target. Unknown days are left out, never counted against it.
  Future<Map<String, Object?>> progress(Goal g, String asOfDate) async {
    final end = addDays(asOfDate, 1);
    final until = g.until != null && g.until!.compareTo(end) < 0
        ? g.until!
        : end;
    if (until.compareTo(g.from) <= 0)
      return {
        'goal': g.toJson(),
        'status': 'not-started',
        'policy': 'bodytmi-goal-progress/1',
      };
    final days = await _metrics.evaluate(g.metric, g.from, until);
    final known = [
      for (final d in days)
        if (d.value != null) d.value!,
    ];
    final base = {
      'policy': 'bodytmi-goal-progress/1',
      'goal': g.toJson(),
      'from': g.from,
      'until': until,
      'days': days.length,
      'knownDays': known.length,
    };
    if (g.aggregate == 'daysMet') {
      final met = known.where(g.target.met).length;
      return {
        ...base,
        'daysMet': met,
        'status': known.isEmpty ? 'unknown' : 'tracked',
      };
    }
    if (known.isEmpty) return {...base, 'status': 'unknown', 'value': null};
    final value = switch (g.aggregate) {
      'sum' => known.reduce((a, b) => a + b),
      'min' => known.reduce((a, b) => a < b ? a : b),
      'max' => known.reduce((a, b) => a > b ? a : b),
      'latest' => known.last,
      _ => known.reduce((a, b) => a + b) / known.length,
    };
    return {
      ...base,
      'value': round3(value),
      'status': g.target.met(value) ? 'met' : 'not-met',
    };
  }

  /// Body plans with a target are goals with a programme attached: the
  /// plan record holds the target, shown here without a copy.
  Future<List<Map<String, Object?>>> planGoals() async => [
    for (final p in await PlanService(repository).plans())
      if (p.target != null)
        {
          'kind': 'body-plan',
          'planId': p.id,
          'status': p.status,
          'target': p.target!.toJson(),
          'from': p.startDate,
          'until': ?p.endDate,
        },
  ];

  // Routines.

  Future<Routine> saveRoutine(
    Map<String, Object?> routine,
    int expectedVersion,
  ) => repository.transaction(() async {
    final saved = Routine.fromJson(
      await _save(
        routineKind,
        routine,
        expectedVersion,
        (j) => Routine.fromJson(j).toJson(),
      ),
    );
    // A mistyped site would never be done by any value.
    final attributes = saved.action['attributes'] as Map?;
    if (attributes != null) {
      final measure = await ObservationService(
        repository,
      ).measure('${saved.action['measure']}');
      requireSeries(measure, attributes.cast<String, String>());
    }
    return saved;
  });

  Future<List<Routine>> routines() async => [
    for (final r in await _records(routineKind)) Routine.fromJson(r),
  ];

  /// Deletes a goal, routine, trial or saved review for good, after a
  /// version check. A routine takes its own check marks with it; evidence
  /// logged elsewhere (activities, practices, observations, the diary) is
  /// never touched. To keep history instead, end the routine (until),
  /// close the goal (status) or conclude the trial.
  Future<Map<String, Object?>> delete(
    String kind,
    String id,
    int expectedVersion,
  ) => repository.transaction(() async {
    final record = await _one(kind, id);
    if (record['version'] != expectedVersion)
      throw BodyTmiException('conflict', 'The $kind $id changed.');
    final checks = kind != routineKind
        ? const <String>[]
        : [
            for (final r in await repository.dietRecords(
              kind: routineCheckKind,
            ))
              if (r.snapshot['routineId'] == id) r.id,
          ];
    for (final c in checks) {
      await repository.deleteDietRecord(routineCheckKind, c);
    }
    await repository.deleteDietRecord(kind, id);
    return {
      'deleted': id,
      if (kind == routineKind) 'checksDeleted': checks.length,
    };
  });

  Future<Map<String, Object?>> check(
    String routineId,
    String date,
    String at, {
    bool undo = false,
  }) => repository.transaction(() async {
    final routine = Routine.fromJson(await _one(routineKind, routineId));
    if (routine.action['kind'] != 'check')
      invalid('Routine $routineId is completed by its evidence, not checked.');
    checkDate(date, 'date');
    parseInstant(at, 'at');
    final record = {
      'routineId': routineId,
      'date': date,
      'at': at,
      'status': undo ? 'unchecked' : 'checked',
    };
    await repository.saveDietRecord(
      DietRecord(routineCheckKind, routineCheckId(routineId, date), 1, record),
    );
    return record;
  });

  /// Skips a due routine on [date]: neutral, and an interval counts from
  /// here. [undo] makes it due again.
  Future<Map<String, Object?>> skip(
    String routineId,
    String date,
    String at, {
    bool undo = false,
  }) => repository.transaction(() async {
    final routine = Routine.fromJson(await _one(routineKind, routineId));
    checkDate(date, 'date');
    parseInstant(at, 'at');
    final state = await _state(routine, date);
    if (undo) {
      if (!state.skipped)
        throw BodyTmiException(
          'conflict',
          'Routine $routineId is not skipped on $date.',
        );
    } else {
      if (state.evidence.isNotEmpty)
        throw BodyTmiException(
          'conflict',
          'Routine $routineId is already done on $date.',
        );
      if (state.since == null)
        throw BodyTmiException(
          'conflict',
          'Routine $routineId is not due on $date.',
        );
    }
    final record = {
      'routineId': routineId,
      'date': date,
      'at': at,
      'status': undo ? 'unchecked' : 'skipped',
    };
    await repository.saveDietRecord(
      DietRecord(routineCheckKind, routineCheckId(routineId, date), 1, record),
    );
    return record;
  });

  /// Policy bodytmi-routine-next/1: for every routine not ended by [date],
  /// the next date it is due (that date itself while it is not done), or
  /// null when it ends first.
  Future<Map<String, Object?>> nextDue(String date) async {
    checkDate(date, 'date');
    return {
      'policy': 'bodytmi-routine-next/1',
      'date': date,
      'routines': [
        for (final r in await routines())
          if (r.json['until'] == null ||
              date.compareTo(r.json['until']! as String) < 0)
            await () async {
              final state = await _state(r, date);
              final done = state.evidence.isNotEmpty || state.skipped;
              return {
                'routineId': r.id,
                'next': r.nextDue(date, state.last, doneToday: done),
                if (!done && state.since != null && state.since != date)
                  'since': state.since,
              };
            }(),
      ],
    };
  }

  /// How a routine stands on [date]: due since when (null: not due), its
  /// evidence that day, whether it was skipped that day, and the latest
  /// earlier date it was done or skipped (only looked up when it matters).
  Future<
    ({
      String? since,
      List<Map<String, Object?>> evidence,
      bool skipped,
      String? last,
    })
  >
  _state(Routine r, String date) async {
    final checks = [
      for (final c in await _records(routineCheckKind))
        if (c['routineId'] == r.id) c,
    ];
    String? last;
    if (r.staysDue) {
      for (final d in [
        for (final (day, _) in await _evidence(r, checks, null, date)) day,
        for (final c in checks)
          if (c['status'] == 'skipped') c['date']! as String,
      ]) {
        if (d.compareTo(date) < 0 && (last == null || d.compareTo(last) > 0))
          last = d;
      }
    }
    return (
      since: r.dueSince(date, last),
      evidence: [
        for (final (_, e) in await _evidence(r, checks, date, addDays(date, 1)))
          e,
      ],
      skipped: checks.any((c) => c['date'] == date && c['status'] == 'skipped'),
      last: last,
    );
  }

  /// Policy bodytmi-today/1: routines due on [date] with their due time and
  /// evidence, and active goals with progress. A routine without evidence
  /// is `not-logged`, never missed; `skipped` when it was skipped that day.
  /// `since` is given when an earlier day is still due.
  Future<Map<String, Object?>> today(String date) async {
    checkDate(date, 'date');
    final routines = <Map<String, Object?>>[];
    for (final r in await this.routines()) {
      if (!r.inForce(date)) continue;
      final state = await _state(r, date);
      if (state.since == null) continue;
      routines.add({
        'routine': r.toJson(),
        'due': await _due(r, date),
        if (state.since != date) 'since': state.since,
        'status': state.evidence.isNotEmpty
            ? 'done'
            : state.skipped
            ? 'skipped'
            : 'not-logged',
        'evidence': state.evidence,
      });
    }
    final goals = [
      for (final g in await this.goals())
        if (g.json['status'] == 'active' && g.from.compareTo(date) <= 0)
          await progress(g, date),
    ];
    return {
      'policy': 'bodytmi-today/1',
      'date': date,
      'routines': routines,
      'goals': goals,
      'planGoals': await planGoals(),
      'note': 'A missing log is not a missed goal; there are no streaks.',
    };
  }

  /// What completed the routine from [from] (null: ever) until [until]
  /// (exclusive), each with its date.
  Future<List<(String, Map<String, Object?>)>> _evidence(
    Routine r,
    List<Map<String, Object?>> checks,
    String? from,
    String until,
  ) async {
    final a = r.action;
    bool within(String date) =>
        (from == null || date.compareTo(from) >= 0) &&
        date.compareTo(until) < 0;
    switch (a['kind']) {
      case 'activity':
        return [
          for (final x in await repository.activityRecords(
            fromDate: from,
            untilDate: until,
          ))
            if (x.countsToward.contains(a['category']))
              (x.date, {'activity': x.id, 'start': x.json['start']}),
        ];
      case 'practice':
        return [
          for (final s in await PracticeService(repository).sessions())
            if (within(s.date) &&
                s.status == 'confirmed' &&
                s.practiceId == a['practiceId'])
              (
                s.date,
                {'practiceSession': s.id, 'startedAt': s.json['startedAt']},
              ),
        ];
      case 'observation':
        final wanted = (a['attributes'] as Map?) ?? const {};
        return [
          for (final o in await repository.observationRecords(
            measureId: a['measure']! as String,
            fromDate: from,
            untilDate: until,
          ))
            if (!o.deleted &&
                wanted.entries.every(
                  (e) => o.observation.attributes[e.key] == e.value,
                ))
              (o.observation.localDate, {'observation': o.observation.id}),
        ];
      default:
        return [
          for (final c in checks)
            if (c['status'] == 'checked' && within(c['date']! as String))
              (c['date']! as String, {'checkedAt': c['at']}),
        ];
    }
  }

  /// When the routine is due: a clock time, or an anchor plus offset.
  Future<Map<String, Object?>> _due(Routine r, String date) async {
    final s = r.schedule;
    final window = s['windowMinutes'];
    if (s['at'] != null)
      return {'clock': s['at'], 'basis': 'clock', 'windowMinutes': ?window};
    if (s['relative'] == null) return {'basis': 'any-time'};
    final rel = s['relative']! as Map<String, Object?>;
    final offset = (rel['offsetMinutes'] as int?) ?? 0;
    final anchor = await _anchor(rel, date);
    if (anchor.minutes == null)
      return {
        'basis': 'unknown',
        'anchor': rel['anchor'],
        'reason': anchor.reason,
      };
    return {
      ..._clockOf(anchor.minutes! + offset),
      'basis': anchor.basis,
      'anchor': rel['anchor'],
      'anchorAt': ?anchor.at,
      'offsetMinutes': offset,
      'windowMinutes': ?window,
    };
  }

  static Map<String, Object?> _clockOf(int minutes) => {
    'clock': clockText(minutes),
    if (minutes < 0 || minutes >= 1440) 'dayOffset': (minutes / 1440).floor(),
  };

  /// The times a routine can be set relative to, on [date], and where each
  /// comes from: `actual` (logged), `planned` (sleep schedule), `usual`
  /// (your logged nights) or `sun` (at the profile location).
  Future<Map<String, Object?>> anchorTimes(String date) async {
    checkDate(date, 'date');
    final anchors = <Map<String, Object?>>[];
    for (final name in const ['wake', 'bedtime', 'sunrise', 'sunset']) {
      final a = await _anchor({'anchor': name}, date);
      anchors.add({
        'anchor': name,
        if (a.minutes != null) ..._clockOf(a.minutes!),
        'basis': a.basis,
        'reason': ?a.reason,
      });
    }
    return {
      'policy': 'bodytmi-anchor-times/1',
      'date': date,
      'anchors': anchors,
    };
  }

  /// An anchor's minutes after midnight on [date]: the logged time, else
  /// the sleep schedule's, else the usual one of logged nights.
  Future<({int? minutes, String basis, String? at, String? reason})> _anchor(
    Map<String, Object?> rel,
    String date,
  ) async {
    ({int minutes, String basis, String? at})? anchor;
    final sleep = SleepService(repository);
    switch (rel['anchor']) {
      case 'wake':
        final night = (await repository.sleepRecords(
          fromDate: date,
          untilDate: addDays(date, 1),
        )).where((x) => x.isMain).firstOrNull;
        if (night != null) {
          anchor = (
            minutes: DailyMetricService.clockOn(
              date,
              night.wakeAt,
              night.wakeOffset,
            ),
            basis: 'actual',
            at: night.json['wakeAt'] as String,
          );
        } else {
          final sched = sleep.scheduleOn(date, await sleep.schedules());
          if (sched != null)
            anchor = (
              minutes: sched
                  .desiredFor(DateTime.parse('${date}T00:00:00Z').weekday)
                  .wake,
              basis: 'planned',
              at: null,
            );
          else if (await sleep.usual(date) case final u?)
            anchor = (minutes: u.wake, basis: 'usual', at: null);
        }
      case 'sunrise' || 'sunset':
        final rise = rel['anchor'] == 'sunrise';
        final location = await sleep.location();
        if (location == null) return _unknown('Set a location in the profile.');
        final day = sunDay(
          date,
          location.latitude,
          location.longitude,
          timeZone(location.timeZone),
        );
        final events = [
          for (final e
              in ((day['thresholds']! as Map)['sun']! as Map)['events']!
                  as List)
            if ((e as Map)['event'] == (rise ? 'rise' : 'set'))
              e['at']! as String,
        ];
        if (events.isEmpty)
          return _unknown(
            'The sun does not ${rise ? 'rise' : 'set'} on this date.',
          );
        final at = rise ? events.first : events.last;
        anchor = (
          minutes: clockMinutes(at.substring(11, 16), 'at'),
          basis: 'sun',
          at: at,
        );
      case 'bedtime':
        final next = addDays(date, 1);
        final night = (await repository.sleepRecords(
          fromDate: next,
          untilDate: addDays(next, 1),
        )).where((x) => x.isMain).firstOrNull;
        if (night != null) {
          anchor = (
            minutes: DailyMetricService.clockOn(
              date,
              night.start,
              night.onsetOffset,
            ),
            basis: 'actual',
            at: (night.json['bedAt'] ?? night.json['asleepAt']) as String?,
          );
        } else {
          final sched = sleep.scheduleOn(next, await sleep.schedules());
          if (sched != null) {
            final d = sched.desiredFor(
              DateTime.parse('${next}T00:00:00Z').weekday,
            );
            anchor = (
              minutes: d.sleep > d.wake ? d.sleep : d.sleep + 1440,
              basis: 'planned',
              at: null,
            );
          } else if (await sleep.usual(date) case final u?) {
            anchor = (minutes: u.bedtime, basis: 'usual', at: null);
          }
        }
      case 'meal':
        final meal = (await repository.diaryEntries(
          fromDate: date,
          untilDate: addDays(date, 1),
        )).where((e) => e.meal == rel['meal']).firstOrNull;
        if (meal != null)
          anchor = (
            minutes: DailyMetricService.clockOn(
              date,
              meal.instant,
              parseOffsetMinutes(meal.at, 'at'),
            ),
            basis: 'actual',
            at: meal.at,
          );
      default:
        final sessions = [
          for (final x in await repository.sessions())
            if (formatInstant(
                  x.startedAt,
                  x.startOffsetMinutes,
                ).substring(0, 10) ==
                date)
              x,
        ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
        if (sessions.isNotEmpty)
          anchor = (
            minutes: DailyMetricService.clockOn(
              date,
              sessions.first.startedAt,
              sessions.first.startOffsetMinutes,
            ),
            basis: 'actual',
            at: formatInstant(
              sessions.first.startedAt,
              sessions.first.startOffsetMinutes,
            ),
          );
    }
    if (anchor == null)
      return _unknown('No ${rel['anchor']} time is logged or planned.');
    return (
      minutes: anchor.minutes,
      basis: anchor.basis,
      at: anchor.at,
      reason: null,
    );
  }

  static ({int? minutes, String basis, String? at, String? reason}) _unknown(
    String reason,
  ) => (minutes: null, basis: 'unknown', at: null, reason: reason);

  // Trials.

  Future<Trial> saveTrial(
    Map<String, Object?> trial,
    int expectedVersion,
  ) async {
    if (trial.containsKey('conclusion'))
      invalid('Record the conclusion with trial conclude.');
    return Trial.fromJson(
      await _save(
        trialKind,
        trial,
        expectedVersion,
        (j) => Trial.fromJson(j).toJson(),
      ),
    );
  }

  Future<Trial> trial(String id) async =>
      Trial.fromJson(await _one(trialKind, id));

  Future<List<Trial>> trials() async => [
    for (final r in await _records(trialKind)) Trial.fromJson(r),
  ];

  /// Policy bodytmi-trial-report/1: each outcome described over the
  /// baseline and the trial period, the differences of means and medians,
  /// and how often the action was done. Descriptive only.
  Future<Map<String, Object?>> report(String id) async {
    final t = await trial(id);
    final j = t.json;
    (String, String) period(String k) =>
        ((j[k]! as Map)['from']! as String, (j[k]! as Map)['until']! as String);
    final b = period('baseline'), p = period('trial');
    final outcomes = <Map<String, Object?>>[];
    for (final o in (j['outcomes']! as List)) {
      final metric = DailyMetric.fromJson(o);
      final base = describeValues(await _metrics.evaluate(metric, b.$1, b.$2));
      final trial = describeValues(await _metrics.evaluate(metric, p.$1, p.$2));
      double? diff(String k) => base[k] == null || trial[k] == null
          ? null
          : round3((trial[k]! as double) - (base[k]! as double));
      outcomes.add({
        'metric': metric.toJson(),
        'baseline': base,
        'trial': trial,
        'meanDifference': diff('mean'),
        'medianDifference': diff('median'),
      });
    }
    final action = j['action']! as Map<String, Object?>;
    Map<String, Object?>? adherence;
    if (action['metric'] != null) {
      final metric = DailyMetric.fromJson(action['metric']);
      final target = Target.fromJson(action['target']);
      final atMost = target.json['relation'] == 'atMost';
      Future<Map<String, Object?>> count((String, String) period) async {
        var met = 0, notMet = 0, unknown = 0;
        for (final d in await _metrics.evaluate(metric, period.$1, period.$2)) {
          if (d.status == 'none') {
            atMost ? met++ : notMet++;
          } else if (d.value == null) {
            unknown++;
          } else if (target.met(d.value!)) {
            met++;
          } else {
            notMet++;
          }
        }
        return {'met': met, 'notMet': notMet, 'unknown': unknown};
      }

      adherence = {
        'target': target.toJson(),
        'baseline': await count(b),
        'trial': await count(p),
      };
    }
    return {
      'policy': 'bodytmi-trial-report/1',
      'trial': j,
      'outcomes': outcomes,
      'actionAdherence': adherence,
      'note':
          'Descriptive: the periods differ in more than the action (season, '
          'routine, expectation), so a difference is not proof of an effect. '
          'Unknown days are left out.',
    };
  }

  Future<Trial> conclude(
    String id,
    int expectedVersion,
    String decision,
    String at, {
    String? notes,
  }) => repository.transaction(() async {
    final t = await trial(id);
    if (t.version != expectedVersion)
      throw const BodyTmiException('conflict', 'The trial changed.');
    final next = Trial.fromJson({
      ...t.json,
      'version': t.version + 1,
      'conclusion': {'decision': decision, 'at': at, 'notes': ?notes},
    });
    await repository.saveDietRecord(
      DietRecord(trialKind, id, 1, next.toJson()),
    );
    return next;
  });

  // Saved reviews.

  Future<SavedReview> saveReview(
    Map<String, Object?> review,
    int expectedVersion,
  ) async => SavedReview.fromJson(
    await _save(
      savedReviewKind,
      review,
      expectedVersion,
      (j) => SavedReview.fromJson(j).toJson(),
    ),
  );

  Future<List<SavedReview>> reviews() async => [
    for (final r in await _records(savedReviewKind)) SavedReview.fromJson(r),
  ];

  /// Policy bodytmi-saved-review/1: each metric's days and summary.
  Future<Map<String, Object?>> runReview(
    String id,
    String from,
    String until,
  ) async {
    final review = SavedReview.fromJson(await _one(savedReviewKind, id));
    return {
      'policy': 'bodytmi-saved-review/1',
      'review': review.toJson(),
      'from': from,
      'until': until,
      'metrics': [
        for (final m in (review.json['metrics']! as List))
          await () async {
            final metric = DailyMetric.fromJson(m);
            final days = await _metrics.evaluate(metric, from, until);
            return {
              'metric': metric.toJson(),
              'summary': describeValues(days),
              'days': [
                for (final d in days)
                  {
                    'date': d.date,
                    'status': d.status,
                    'value': ?(d.value == null ? null : round3(d.value!)),
                  },
              ],
            };
          }(),
      ],
    };
  }
}

/// Archive check: every planning record decodes and checks reference a
/// routine.
void validatePlanningRecords(List<DietRecord> records) {
  final routines = {
    for (final r in records)
      if (r.kind == routineKind) Routine.fromJson(r.snapshot).id,
  };
  for (final r in records) {
    if (r.kind == routineCheckKind &&
        !routines.contains(r.snapshot['routineId']))
      invalid('A routine check names an unknown routine.');
  }
}
