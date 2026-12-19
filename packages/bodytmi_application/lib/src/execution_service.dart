import 'package:bodytmi_core/bodytmi_core.dart';
import 'canonical_json.dart';
import 'repeat_checkpoint.dart';
import 'timing_service.dart';
import 'training_repository.dart';
import 'training_service.dart';

final class ExecutionService {
  const ExecutionService(this.repository);
  final TrainingRepository repository;
  Future<WorkoutExecution> show(String id) async =>
      await repository.execution(id) ??
      (throw const BodyTmiException(
        'not_found',
        'Workout execution not found.',
      ));
  Future<WorkoutExecution> start(
    String id,
    String sessionId,
    DateTime at,
  ) => repository.transaction(() async {
    final s = await StoredTrainingService(repository).session(sessionId);
    final plan = executionPlan(s);
    final candidate = WorkoutExecution.create(id, sessionId, at, plan.length);
    final old = await repository.execution(id);
    if (old != null) {
      if (old.sessionId != sessionId || old.createdAt != at) _conflict();
      return old;
    }
    if ((await repository.executions(sessionId: sessionId)).isNotEmpty)
      _conflict('This session already has a traversal.');
    if (s.status != SessionStatus.active || at.isBefore(s.startedAt))
      invalid('Execution needs an active session and valid start time.');
    if ((await repository.windowCheckpoints()).any(
      (c) => c.sessionId == sessionId && c.reserved,
    ))
      invalid('Release the reserved window clock before starting a traversal.');
    _validateManagedClocks(
      candidate,
      s,
      await sessionClocks(repository, sessionId, [id]),
    );
    await repository.saveExecution(candidate);
    await _prepareRest(candidate, s, at);
    return candidate;
  });

  Future<Map<String, Object?>> view(
    String id,
  ) => repository.transaction(() async {
    final e = await show(id);
    final s = await StoredTrainingService(repository).session(e.sessionId);
    final plan = orderedPlan(s, e);
    final current = e.complete ? null : plan[e.cursor];
    final kind = current == null ? 'effort' : occurrenceKind(current.activity);
    final clock = e.complete || kind == 'amrap'
        ? null
        : await repository.timingActivity(e.clockId(kind));
    final placed = current?.activity;
    final block = placed is AmrapPlacement
        ? blockCheckpoint(
            await repository.repeatCheckpoints(),
            s.id,
            placed.amrapId,
          )
        : null;
    if (clock != null &&
        (clock.sessionId != s.id ||
            clock.setId != current!.id ||
            clock.plan.restOnly != (kind == 'rest')))
      invalid(
        'Managed execution clock identity belongs to another occurrence.',
      );
    return {
      ...e.toJson(),
      'version': e.version,
      'cursor': e.cursor,
      'status': e.complete ? 'completed' : 'active',
      'sessionContentVersion': s.contentVersion,
      // What is left, in the order the traversal will walk it.
      'remaining': [for (final o in plan.skip(e.cursor)) o.id],
      'groups': [
        for (final group in activityGroups(
          s.definition.plan,
          containing: e.complete ? e.cursor : e.order[e.cursor],
        ))
          group.toJson(),
      ],
      'current': current == null
          ? null
          : {
              'id': current.id,
              'activity': current.activity.toJson(),
              'kind': kind,
              if (current.activity is Effort) 'set': s.set(current.id).toJson(),
              if (current.activity case AmrapPlacement(:final amrapId))
                'block': {
                  'amrapId': amrapId,
                  'checkpointId': block?.id,
                  'status': block == null ? 'not-started' : blockStatus(block),
                },
            },
      'timer': clock == null
          ? null
          : {
              ...clock.toViewJson(),
              'requiresRecovery': clock.status == 'running',
            },
    };
  });
  Future<TimingActivity> time(
    String id,
    int version,
    DateTime at, {
    String? metric,
    TimingPlan? plan,
  }) => repository.transaction(() async {
    final e = await show(id);
    if (e.version != version || e.complete) _conflict();
    final s = await StoredTrainingService(repository).session(e.sessionId);
    if (s.status != SessionStatus.active) invalid('Session is finalized.');
    final occurrence = orderedPlan(s, e)[e.cursor];
    if (occurrence.activity is AmrapPlacement)
      invalid(
        'An AMRAP placement is timed by its repeat checkpoint; use '
        'repeat-checkpoint start-block and run, then execution advance.',
      );
    final rest = occurrence.activity is Rest;
    if (rest && (occurrence.activity as Rest).isManual) {
      invalid('Manual rest has no duration clock; use execution advance.');
    }
    final clockId = e.clockId(rest ? 'rest' : 'effort');
    final old = await repository.timingActivity(clockId);
    if (old != null &&
        (old.sessionId != s.id ||
            old.setId != occurrence.id ||
            old.plan.restOnly != rest ||
            (!rest && old.plan.restMilliseconds != 0)))
      _conflict('Managed clock identity is already used by another context.');
    if (rest) {
      if (metric != null || plan != null)
        invalid(
          'Authored rest duration cannot be replaced by an effort timing plan.',
        );
      if (old != null) return old;
      return TimingService(
        repository,
      ).startRest(clockId, s.id, occurrence.id, at);
    }
    if (old != null) {
      if ((metric != null && old.metric != metric) ||
          (plan != null &&
              canonicalJson(old.plan.toJson()) != canonicalJson(plan.toJson())))
        _conflict();
      return old;
    }
    final set = s.set(occurrence.id);
    if (set.status != SetStatus.planned) _alreadyRecorded(set.id, set.status);
    final selected = timingMetricFor(s, set.id, metric);
    final chosen = plan ?? timingPlanFor(s, set.id, selected);
    if (!supportsTimingMetric(set, selected, chosen))
      invalid('Timing metric is incompatible with the selected plan.');
    if (chosen.restOnly || chosen.restMilliseconds != 0)
      invalid(
        'Traversal effort clocks cannot add rest outside the authored rest occurrences.',
      );
    return TimingService(
      repository,
    ).start(clockId, s.id, set.id, selected, chosen, at);
  });

  /// One explicit operation acknowledges the current occurrence and prepares any
  /// following rest. Request identity makes retries independent of later edits.
  Future<WorkoutExecution> step(
    String id,
    int version,
    int sessionVersion,
    String requestId,
    DateTime at, {
    String action = 'advance',
    Metrics actuals = const {},
    bool acceptSuggested = false,
    bool confirm = false,
    String? timerId,
    int? timerVersion,
    SetObservations? observations,
  }) => repository.transaction(() async {
    identifier({'id': requestId}, 'id');
    if (!{'advance', 'complete', 'confirm', 'skip'}.contains(action))
      invalid('Invalid execution operation.');
    if (observations != null && action != 'complete' && action != 'confirm')
      invalid('Only completing or confirming a set takes observations.');
    final request = <String, Object?>{
      'action': action,
      'version': version,
      'sessionVersion': sessionVersion,
      'at': at.toUtc().toIso8601String(),
      if (action == 'complete' || action == 'confirm')
        'actuals': metricsToJson(actuals),
      if (action == 'complete' || action == 'confirm')
        'acceptSuggested': acceptSuggested,
      if (observations != null) 'observations': observations.toJson(),
      if (action == 'skip') 'confirm': confirm,
      if (action == 'confirm') ...{
        'timerId': timerId,
        'timerVersion': timerVersion,
      },
    };
    var e = await show(id);
    final receipt = e.receipts
        .where((r) => r['requestId'] == requestId)
        .firstOrNull;
    if (receipt != null) {
      if (canonicalJson(receipt['request']) != canonicalJson(request))
        _conflict();
      return e;
    }
    if (e.version != version || e.complete) _conflict();
    final training = StoredTrainingService(repository);
    var s = await training.session(e.sessionId);
    if (s.contentVersion != sessionVersion) _conflict();
    if (s.status != SessionStatus.active || at.isBefore(s.startedAt))
      invalid('Invalid execution session/time.');
    final occurrence = orderedPlan(s, e)[e.cursor];
    final rest = occurrence.activity is Rest;
    final kind = occurrenceKind(occurrence.activity);
    String? sourceTimer;
    String? checkpointId;
    int? restTaken;
    // A set logged ahead of the cursor (e.g. squats while the bench was
    // busy) is acknowledged, never silently replaced or turned into a skip.
    if (kind == 'effort' &&
        action != 'advance' &&
        s.set(occurrence.id).status != SetStatus.planned)
      _alreadyRecorded(occurrence.id, s.set(occurrence.id).status);
    if (occurrence.activity case AmrapPlacement(:final amrapId)) {
      if (action != 'advance')
        invalid(
          'An AMRAP placement has no set results; skip or finish the block '
          'with repeat-checkpoint action (stop is an explicit skip), then '
          'execution advance.',
        );
      final block = blockCheckpoint(
        await repository.repeatCheckpoints(),
        s.id,
        amrapId,
      );
      if (block == null || blockStatus(block) != 'finished')
        invalid(
          'Finish or explicitly stop AMRAP block $amrapId before advancing.',
        );
      checkpointId = block.id;
    } else if (action == 'skip') {
      if (!confirm)
        invalid('Skipping an execution occurrence requires confirm:true.');
      final clocks = (await repository.timingActivities(
        sessionId: s.id,
      )).where((t) => t.setId == occurrence.id && t.active).toList();
      for (final t in clocks)
        await TimingService(
          repository,
        ).stop(t.id, t.version, at, confirm: true, discard: true);
      if (!rest)
        s = await training.edit(
          s.id,
          s.contentVersion,
          (s) => const TrainingService().skip(s, occurrence.id, confirm: true),
        );
      if (rest)
        sourceTimer = (await repository.timingActivity(e.clockId('rest')))?.id;
    } else if (rest) {
      if (action != 'advance')
        invalid('Rest does not contain effort results to complete.');
      if (!(occurrence.activity as Rest).isManual) {
        var clock = await repository.timingActivity(e.clockId('rest'));
        // A rest range ends whenever the user is ready after its minimum.
        if (clock != null &&
            clock.status == 'paused' &&
            clock.plan.restMaximumMilliseconds != null &&
            clock.elapsedMilliseconds >= clock.plan.restMilliseconds)
          clock = await TimingService(
            repository,
          ).stop(clock.id, clock.version, at, confirm: true);
        if (clock?.status != 'completed')
          invalid(
            clock?.plan.restMaximumMilliseconds != null &&
                    clock!.status == 'running'
                ? 'Pause the running rest clock before ending its rest range.'
                : 'Run the rest clock to its boundary (the minimum of a rest '
                      'range) or explicitly skip it.',
          );
        sourceTimer = clock!.id;
        restTaken = clock.elapsedMilliseconds;
      }
    } else {
      if (action == 'complete')
        s = await training.edit(
          s.id,
          s.contentVersion,
          (s) => const TrainingService().complete(
            s,
            occurrence.id,
            actuals,
            acceptSuggested: acceptSuggested,
          ),
        );
      if (action == 'confirm') {
        if (timerId == null || timerVersion == null)
          invalid('Timing confirmation requires timerId and timerVersion.');
        final t = await TimingService(repository).show(timerId);
        if (t.sessionId != s.id || t.setId != occurrence.id || t.plan.restOnly)
          invalid('Timer belongs to another occurrence.');
        await TimingService(repository).confirm(
          timerId,
          timerVersion,
          s.contentVersion,
          at,
          actuals,
          acceptSuggested: acceptSuggested,
        );
        s = await training.session(s.id);
      }
      // The rating goes with the result, before the rest is chosen.
      if (observations != null)
        s = await training.edit(
          s.id,
          s.contentVersion,
          (s) =>
              const TrainingService().annotate(s, occurrence.id, observations),
        );
      if (s.set(occurrence.id).status == SetStatus.planned)
        invalid('Confirm or explicitly skip effort before advancing.');
      sourceTimer = s.set(occurrence.id).timing?.timerId;
    }
    e = e.append({
      'ordinal': e.cursor,
      'path': occurrence.id,
      'kind': kind,
      'requestId': requestId,
      'request': request,
      'at': at.toUtc().toIso8601String(),
      if (kind == 'effort') 'setVersion': s.set(occurrence.id).contentVersion,
      if (kind == 'effort') 'resultStatus': s.set(occurrence.id).status.name,
      if (sourceTimer != null) 'timerId': sourceTimer,
      if (checkpointId != null) 'checkpointId': checkpointId,
      if (restTaken != null) 'restElapsedMilliseconds': restTaken,
    });
    await repository.saveExecution(e);
    await _prepareRest(e, s, at);
    return e;
  });
  Future<void> _prepareRest(
    WorkoutExecution e,
    TrainingSession s,
    DateTime at,
  ) async {
    if (!e.complete) {
      final current = orderedPlan(s, e)[e.cursor].activity;
      if (current is Rest && !current.isManual) await time(e.id, e.version, at);
    }
  }

  /// Puts a not-yet-reached effort, or the remaining occurrences of a
  /// structural group (an exercise's sets and their rests), next: at the
  /// cursor while the current effort has not started timing, or right after
  /// the current rest. Relative order is kept and nothing is recorded; the
  /// version advances, so steps computed before the move conflict.
  Future<WorkoutExecution> move(
    String id,
    int version,
    String requestId,
    DateTime at, {
    String? occurrenceId,
    String? groupPath,
  }) => repository.transaction(() async {
    identifier({'id': requestId}, 'id');
    if ((occurrenceId == null) == (groupPath == null))
      invalid('Name exactly one occurrenceId or groupPath to move.');
    final e = await show(id);
    final retried = e.moves
        .where((m) => m['requestId'] == requestId)
        .firstOrNull;
    if (retried != null) {
      if (retried['at'] != at.toUtc().toIso8601String()) _conflict();
      return e;
    }
    if (e.version != version || e.complete) _conflict();
    final s = await StoredTrainingService(repository).session(e.sessionId);
    if (s.status != SessionStatus.active || at.isBefore(s.startedAt))
      invalid('Execution needs an active session and valid time.');
    final plan = executionPlan(s);
    final Set<int> target;
    if (occurrenceId != null) {
      final index = plan.indexWhere((o) => o.id == occurrenceId);
      if (index < 0 || plan[index].activity is! Effort)
        invalid('Only an effort occurrence of this plan can be moved.');
      target = {index};
    } else {
      final group = activityGroups(
        s.definition.plan,
        paths: {groupPath!},
      ).where((g) => g.path == groupPath).firstOrNull;
      if (group == null) invalid('Unknown structural group occurrence.');
      target = {for (var i = group.start; i < group.end; i++) i};
    }
    final current = plan[e.order[e.cursor]].activity;
    final int position;
    if (current is Rest) {
      position = e.cursor + 1;
    } else if (current is Effort) {
      if (await repository.timingActivity(e.clockId('effort')) != null)
        invalid(
          'The current effort has a clock; review or skip it before '
          'reordering.',
        );
      position = e.cursor;
    } else {
      invalid('Finish or skip the current AMRAP block before reordering.');
    }
    final moved = [
      for (var p = position; p < e.order.length; p++)
        if (target.contains(e.order[p])) e.order[p],
    ];
    if (moved.isEmpty)
      invalid(
        'Nothing of that occurrence remains to be done after the cursor.',
      );
    if (moved.any((i) => plan[i].activity is AmrapPlacement))
      invalid('An AMRAP placement cannot be moved.');
    final next = e.withMove({
      'cursor': e.cursor,
      'position': position,
      'occurrences': moved,
      'requestId': requestId,
      'at': at.toUtc().toIso8601String(),
    });
    await repository.saveExecution(next);
    await _prepareRest(next, s, at);
    return next;
  });

  /// Skip only the unacknowledged remainder of a structural occurrence. Existing
  /// results are preserved; one transaction records every boundary and next rest.
  Future<WorkoutExecution> skipGroup(
    String id,
    int version,
    int sessionVersion,
    String requestId,
    String groupPath,
    DateTime at, {
    required bool confirm,
  }) => repository.transaction(() async {
    identifier({'id': requestId}, 'id');
    if (requestId.length > 64)
      invalid('Group request ID exceeds 64 characters.');
    if (!confirm) invalid('Skipping a group requires confirm:true.');
    final e = await show(id);
    final training = StoredTrainingService(repository);
    var s = await training.session(e.sessionId);
    final group = activityGroups(
      s.definition.plan,
      paths: {groupPath},
    ).where((g) => g.path == groupPath).firstOrNull;
    if (group == null) invalid('Unknown structural group occurrence.');
    final request = <String, Object?>{
      'action': 'skip-group',
      'version': version,
      'sessionVersion': sessionVersion,
      'at': at.toUtc().toIso8601String(),
      'confirm': true,
      'groupPath': groupPath,
      'groupStart': version - 1,
      'groupEnd': group.end,
      'groupRequestId': requestId,
    };
    final old = e.receipts
        .where((r) => r['requestId'] == requestId)
        .firstOrNull;
    if (old != null) {
      if (canonicalJson(old['request']) != canonicalJson(request)) _conflict();
      return e;
    }
    if (e.version != version ||
        e.complete ||
        s.contentVersion != sessionVersion)
      _conflict();
    if (e.moves.isNotEmpty)
      invalid(
        'This traversal was reordered; skip its remaining occurrences '
        'individually.',
      );
    if (s.status != SessionStatus.active ||
        at.isBefore(s.startedAt) ||
        !group.contains(e.cursor))
      invalid('Group does not contain the active cursor.');
    final plan = executionPlan(s);
    final remaining = plan.sublist(e.cursor, group.end);
    final paths = remaining.map((o) => o.id).toSet();
    final usedRequests = e.receipts.map((r) => r['requestId']).toSet();
    for (var i = e.cursor; i < group.end; i++) {
      if (usedRequests.contains(_groupRequestId(requestId, e.cursor, i)))
        _conflict('A group child request ID is already used.');
    }
    final timers = await repository.timingActivities(sessionId: s.id);
    for (final t in timers) {
      if (paths.contains(t.setId) &&
          (t.active || t.status == 'awaitingConfirmation')) {
        await TimingService(
          repository,
        ).stop(t.id, t.version, at, confirm: true, discard: true);
      }
    }
    final planned = s.sets
        .where(
          (set) => paths.contains(set.id) && set.status == SetStatus.planned,
        )
        .map((set) => set.id)
        .toSet();
    if (planned.isNotEmpty) {
      s = await training.edit(
        s.id,
        s.contentVersion,
        (current) => TrainingSession(
          id: current.id,
          extraSets: current.extraSets,
          revision: current.revision,
          variantSelections: current.variantSelections,
          warmupRamps: current.warmupRamps,
          gymId: current.gymId,
          gymSetupNotes: current.gymSetupNotes,
          trainingMaxInputs: current.trainingMaxInputs,
          startedAt: current.startedAt,
          startOffsetMinutes: current.startOffsetMinutes,
          sets: [
            for (final set in current.sets)
              planned.contains(set.id) ? set.skip(confirm: true) : set,
          ],
          status: current.status,
          finishedAt: current.finishedAt,
          finishOffsetMinutes: current.finishOffsetMinutes,
          endedAt: current.endedAt,
          contentVersion: current.contentVersion + 1,
          bodyMassInputs: current.bodyMassInputs,
          loadInputs: current.loadInputs,
          initialBodyMassOverrides: current.initialBodyMassOverrides,
          derivedPlanInput: current.derivedPlanInput,
          prescriptionOverrides: current.prescriptionOverrides,
        ),
      );
    }
    final receipts = <Map<String, Object?>>[...e.receipts];
    for (var i = e.cursor; i < group.end; i++) {
      final o = plan[i];
      final set = o.activity is Effort ? s.set(o.id) : null;
      receipts.add({
        'ordinal': i,
        'path': o.id,
        'kind': occurrenceKind(o.activity),
        'requestId': _groupRequestId(requestId, e.cursor, i),
        'request': {...request, 'version': i + 1},
        'at': request['at'],
        if (set != null) ...{
          'setVersion': set.contentVersion,
          'resultStatus': set.status.name,
          if (set.timing != null) 'timerId': set.timing!.timerId,
        },
      });
    }
    final next = WorkoutExecution.fromJson({
      ...e.toJson(),
      'receipts': receipts,
    });
    await repository.saveExecution(next);
    await _prepareRest(next, s, at);
    return next;
  });
}

String _groupRequestId(String id, int start, int ordinal) =>
    ordinal == start ? id : '$id-group-$ordinal';

/// A session's own clocks plus every clock whose ID is a managed clock ID of
/// one of [executionIds]. Such a clock may belong to another session, which
/// the managed-clock check must still see and reject; scoping by session
/// alone would hide it.
Future<List<TimingActivity>> sessionClocks(
  TrainingRepository repository,
  String sessionId,
  Iterable<String> executionIds,
) async {
  final byId = {
    for (final t in await repository.timingActivities(sessionId: sessionId))
      t.id: t,
  };
  for (final id in executionIds) {
    for (final t in await repository.timingActivities(
      idPrefix: 'execution-$id-',
    ))
      byId[t.id] = t;
  }
  return byId.values.toList();
}

/// The execution a managed clock ID would belong to, if that ID has the
/// managed form `execution-<id>-(effort|rest)-<ordinal>`.
String? managedClockExecution(String clockId) =>
    RegExp(r'^execution-(.+)-(?:effort|rest)-\d+$').firstMatch(clockId)?[1];

void _validateManagedClocks(
  WorkoutExecution e,
  TrainingSession s,
  List<TimingActivity> timers,
) {
  final byId = {for (final t in timers) t.id: t};
  final plan = orderedPlan(s, e);
  for (var i = 0; i < plan.length; i++) {
    if (plan[i].activity is AmrapPlacement) {
      if (byId.containsKey('execution-${e.id}-rest-$i') ||
          byId.containsKey('execution-${e.id}-effort-$i'))
        invalid('An AMRAP placement has no managed execution clock.');
      continue;
    }
    final rest = plan[i].activity is Rest;
    final t = byId['execution-${e.id}-${rest ? 'rest' : 'effort'}-$i'];
    if (t != null &&
        ((plan[i].activity is Rest && (plan[i].activity as Rest).isManual) ||
            t.sessionId != s.id ||
            t.setId != plan[i].id ||
            t.plan.restOnly != rest ||
            (!rest && t.plan.restMilliseconds != 0)))
      invalid('Managed execution clock identity belongs to another context.');
  }
}

/// The traversal order just before [move] was applied.
List<int> _orderBefore(WorkoutExecution e, Map<String, Object?> move) {
  final order = List<int>.generate(e.occurrenceCount, (i) => i);
  for (final m in e.moves) {
    if (identical(m, move)) break;
    final moved = (m['occurrences']! as List).cast<int>();
    order.removeWhere(moved.contains);
    order.insertAll(m['position']! as int, moved);
  }
  return order;
}

/// The traversal's occurrences in the order it walks them, after any moves.
List<ActivityOccurrence> orderedPlan(TrainingSession s, WorkoutExecution e) {
  final plan = executionPlan(s);
  if (plan.length != e.occurrenceCount)
    invalid('Execution plan/context mismatch.');
  return [for (final i in e.order) plan[i]];
}

List<ActivityOccurrence> executionPlan(TrainingSession s) {
  if (s.definition.plan.nodes.any((n) => n is TimeWindow))
    invalid('Scoped window traversal is not implemented yet.');
  final plan = s.definition.plan.occurrences().toList();
  if (plan.length > 10000 ||
      plan.map((o) => o.id).toSet().length != plan.length)
    invalid(
      'Execution requires at most 10000 uniquely identified occurrences.',
    );
  for (final o in plan)
    if (o.activity case Rest(
      :final durationSeconds,
      :final isManual,
      :final hardSeconds,
      :final failedSeconds,
    )) {
      if (!isManual &&
          (durationSeconds! < 1 ||
              durationSeconds > 86400 ||
              (hardSeconds ?? 0) > 86400 ||
              (failedSeconds ?? 0) > 86400))
        invalid('Execution rest duration exceeds the 24-hour clock limit.');
    }
  return plan;
}

void validateExecutionData(
  List<WorkoutExecution> executions,
  List<TrainingSession> sessions,
  List<TimingActivity> timers,
) {
  final sessionMap = {for (final s in sessions) s.id: s},
      timerMap = {for (final t in timers) t.id: t};
  final ids = <String>{}, owners = <String>{};
  for (final e in executions) {
    final s = sessionMap[e.sessionId];
    if (s == null || !ids.add(e.id) || !owners.add(e.sessionId))
      invalid('Duplicate or orphan workout execution.');
    if (executionPlan(s).length != e.occurrenceCount)
      invalid('Execution plan/context mismatch.');
    final plan = orderedPlan(s, e);
    _validateManagedClocks(e, s, timers);
    for (final m in e.moves) {
      // A move after the cursor position keeps the current rest first.
      final cursor = m['cursor']! as int;
      if (m['position'] != cursor &&
          executionPlan(s)[_orderBefore(e, m)[cursor]].activity is! Rest)
        invalid('An execution move can only follow the current rest.');
    }
    final groups = {
      for (final g in activityGroups(
        s.definition.plan,
        paths: {
          for (final r in e.receipts)
            if (jsonObject(r['request'], 'execution request')['action'] ==
                'skip-group')
              requiredString(
                jsonObject(r['request'], 'execution request'),
                'groupPath',
              ),
        },
      ))
        g.path: g,
    };
    if (plan.length != e.occurrenceCount ||
        e.createdAt.isBefore(s.startedAt) ||
        (s.status == SessionStatus.finalized && !e.complete))
      invalid('Execution plan/context mismatch.');
    for (final r in e.receipts) {
      final ordinal = r['ordinal']! as int;
      final o = plan[ordinal];
      final rest = o.activity is Rest;
      final kind = occurrenceKind(o.activity);
      final request = jsonObject(r['request'], 'execution request');
      final action = request['action'];
      final groupSkip = action == 'skip-group';
      final keys = {
        'action',
        'version',
        'sessionVersion',
        'at',
        if (action == 'skip' || groupSkip) 'confirm',
        if (groupSkip) ...{
          'groupPath',
          'groupStart',
          'groupEnd',
          'groupRequestId',
        },
        if (action == 'complete' || action == 'confirm') ...{
          'actuals',
          'acceptSuggested',
          'observations',
        },
        if (action == 'confirm') ...{'timerId', 'timerVersion'},
      };
      checkKeys(request, keys);
      if (!{
            'advance',
            'complete',
            'confirm',
            'skip',
            'skip-group',
          }.contains(action) ||
          request['version'] != e.versionAt(ordinal) ||
          request['at'] != r['at'] ||
          request['sessionVersion'] is! int ||
          (request['sessionVersion']! as int) < 1 ||
          (request['sessionVersion']! as int) > s.contentVersion ||
          parseInstant(r['at'], 'at').isBefore(s.startedAt) ||
          r['path'] != o.id ||
          r['kind'] != kind ||
          ((action == 'skip' || groupSkip) && request['confirm'] != true))
        invalid('Execution receipt context is inconsistent.');
      if (groupSkip) {
        final start = request['groupStart'], end = request['groupEnd'];
        final group = groups[request['groupPath']];
        final batchId = identifier(request, 'groupRequestId');
        if (batchId.length > 64 ||
            start is! int ||
            end is! int ||
            start < 0 ||
            start > ordinal ||
            e.moves.any((m) => (m['cursor']! as int) <= ordinal) ||
            ordinal >= end ||
            end > e.cursor ||
            group == null ||
            !group.contains(start) ||
            end != group.end ||
            r['requestId'] != _groupRequestId(batchId, start, ordinal))
          invalid('Group skip bounds or request identity are inconsistent.');
        final first = jsonObject(e.receipts[start]['request'], 'group request');
        if (canonicalJson({...first, 'version': ordinal + 1}) !=
            canonicalJson(request))
          invalid(
            'Group skip must retain one request across its entire range.',
          );
        if (ordinal == start) {
          for (var i = start; i < end; i++) {
            final child = jsonObject(
              e.receipts[i]['request'],
              'group child request',
            );
            if (canonicalJson({...request, 'version': i + 1}) !=
                canonicalJson(child))
              invalid(
                'Group skip receipts must cover the entire remainder atomically.',
              );
          }
        }
      }
      if (o.activity case AmrapPlacement(:final amrapId)) {
        if (action != 'advance' && !groupSkip)
          invalid('An AMRAP placement is only advanced or group-skipped.');
        if (groupSkip
            ? r.containsKey('checkpointId')
            : !r.containsKey('checkpointId'))
          invalid(
            'AMRAP placement advancement lacks its finished block checkpoint.',
          );
        if (s.definition.amrap(amrapId) == null)
          invalid('AMRAP placement names an undeclared block.');
      } else if (rest) {
        if (action != 'skip' && action != 'advance' && !groupSkip)
          invalid('Rest receipt cannot certify effort.');
        final timer = r['timerId'] == null ? null : timerMap[r['timerId']];
        if ((o.activity as Rest).isManual
            ? r.containsKey('timerId')
            : groupSkip
            ? r.containsKey('timerId')
            : (timer == null ||
                  !timer.plan.restOnly ||
                  timer.id != 'execution-${e.id}-rest-$ordinal' ||
                  timer.sessionId != s.id ||
                  timer.setId != o.id ||
                  (action == 'advance'
                      ? timer.status != 'completed'
                      : timer.active)))
          invalid('Rest advancement lacks a completed clock.');
        if (r['restElapsedMilliseconds'] !=
            (action == 'advance' && timer != null
                ? timer.elapsedMilliseconds
                : null))
          invalid('Rest receipt does not record the rest its clock measured.');
      } else {
        final set = s.set(o.id);
        if (set.status == SetStatus.planned ||
            set.contentVersion < (r['setVersion']! as int) ||
            (set.contentVersion == r['setVersion'] &&
                set.status.name != r['resultStatus']))
          invalid('Execution result acknowledgment is inconsistent.');
        if ((action == 'complete' || action == 'confirm') &&
            r['resultStatus'] != 'completed')
          invalid('Completion receipt requires confirmed results.');
        if (action == 'skip' && r['resultStatus'] != 'skipped')
          invalid('Skip receipt requires a skipped occurrence.');
        if (r['timerId'] != null) {
          final timer = timerMap[r['timerId']];
          if (timer == null ||
              timer.sessionId != s.id ||
              timer.setId != o.id ||
              timer.status != 'confirmed' ||
              timer.plan.restOnly)
            invalid('Effort acknowledgment has an unrelated timing source.');
        }
        if (action == 'complete' || action == 'confirm') {
          if (request['acceptSuggested'] is! bool)
            invalid('Completion request requires acceptSuggested.');
          final actuals = metricsFromJson(request['actuals']);
          if (action == 'complete' && set.contentVersion == r['setVersion']) {
            final expected = {
              if (request['acceptSuggested'] == true) ...set.suggested,
              ...actuals,
            };
            if (canonicalJson(metricsToJson(expected)) !=
                canonicalJson(metricsToJson(set.actuals)))
              invalid(
                'Completion receipt inputs do not match their result version.',
              );
          }
        }
        if (action == 'confirm') {
          final t = timerMap[request['timerId']];
          if (t == null ||
              t.confirmation == null ||
              t.sessionId != s.id ||
              t.setId != o.id ||
              t.confirmation!['sourceVersion'] != request['timerVersion'] ||
              t.confirmation!['setVersion'] != r['setVersion'] ||
              r['timerId'] != t.id ||
              canonicalJson(t.confirmation!['request']) !=
                  canonicalJson({
                    'expectedSessionVersion': request['sessionVersion'],
                    'at': request['at'],
                    'actuals': request['actuals'],
                    'acceptSuggested': request['acceptSuggested'],
                  }))
            invalid('Execution timing receipt is inconsistent.');
        }
      }
    }
    if (!e.complete &&
        plan[e.cursor].activity is Rest &&
        !(plan[e.cursor].activity as Rest).isManual) {
      final t = timerMap[e.clockId('rest')];
      if (t == null ||
          !t.plan.restOnly ||
          t.sessionId != s.id ||
          t.setId != plan[e.cursor].id)
        invalid('Current execution rest has no matching clock.');
    }
  }
}

/// Every AMRAP placement advance names this session's finished checkpoint
/// of the placed block.
void validatePlacementCheckpoints(
  List<WorkoutExecution> executions,
  List<TrainingSession> sessions,
  List<RepeatCheckpoint> checkpoints,
) {
  final byId = {for (final c in checkpoints) c.id: c};
  final sessionById = {for (final s in sessions) s.id: s};
  for (final e in executions) {
    for (final r in e.receipts) {
      if (r['kind'] != 'amrap' || !r.containsKey('checkpointId')) continue;
      final c = byId[r['checkpointId']];
      final placed = sessionById[e.sessionId]?.definition.plan
          .occurrences()
          .where((o) => o.id == r['path'])
          .firstOrNull
          ?.activity;
      if (c == null ||
          c.sessionId != e.sessionId ||
          placed is! AmrapPlacement ||
          c.amrapId != placed.amrapId ||
          blockStatus(c) != 'finished')
        invalid(
          'AMRAP placement advancement lacks its finished block checkpoint.',
        );
    }
  }
}

/// The session's checkpoint for one authored AMRAP block, if started.
RepeatCheckpoint? blockCheckpoint(
  List<RepeatCheckpoint> all,
  String sessionId,
  String amrapId,
) => all
    .where((c) => c.sessionId == sessionId && c.amrapId == amrapId)
    .firstOrNull;

/// The block ledger's cursor status (`finished` once done or stopped).
String blockStatus(RepeatCheckpoint c) =>
    jsonObject(c.execution['cursor'], 'cursor')['status']! as String;

Never _alreadyRecorded(String occurrenceId, SetStatus status) => _conflict(
  'Effort $occurrenceId is already ${status.name}; acknowledge it with '
  'execution advance, or correct it with store complete.',
);

Never _conflict([
  String message = 'Execution or session changed; refresh before retrying.',
]) => throw BodyTmiException('conflict', message);

/// Authored rests the session's traversals timed (walk intervals, recovery):
/// how many were taken and the measured rest, from rest receipts. Skipped and
/// manual rests are counted separately and add no time. Null without any
/// rest receipt.
Map<String, Object?>? restTotals(List<WorkoutExecution> executions) {
  var timed = 0, other = 0, milliseconds = 0;
  for (final e in executions)
    for (final r in e.receipts.where((r) => r['kind'] == 'rest')) {
      final taken = r['restElapsedMilliseconds'];
      if (taken is int) {
        timed++;
        milliseconds += taken;
      } else {
        other++;
      }
    }
  if (timed + other == 0) return null;
  final whole = milliseconds ~/ 1000;
  final fraction = (milliseconds % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return {
    'policy': 'bodytmi-rest-totals/1',
    'timed': timed,
    'untimedOrSkipped': other,
    'elapsed': Quantity(
      fraction.isEmpty ? '$whole' : '$whole.$fraction',
      's',
    ).toJson(),
  };
}
