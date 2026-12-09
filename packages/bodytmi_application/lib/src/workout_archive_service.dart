import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'session_codec.dart';
import 'training_max_service.dart' show trainingMaxKind;
import 'training_repository.dart';

/// Diet-record kind marking a workout as archived: hidden from workout
/// lists and pickers while its history, records and charts stay.
const workoutArchiveKind = 'workout-archive';

(String, int) decodeWorkoutArchive(Map<String, Object?> s) {
  checkKeys(s, {'templateId', 'archivedAt'});
  parseInstant(s['archivedAt'], 'archivedAt');
  return (identifier(s, 'templateId'), 1);
}

/// What refers to a workout, and so decides how it can go away.
final class WorkoutUsage {
  const WorkoutUsage({
    required this.templateId,
    required this.revisions,
    required this.sessions,
    required this.programs,
    required this.graphs,
    required this.links,
    required this.blueprintInstances,
    required this.archived,
  });
  final String templateId;
  final int revisions, sessions;
  final List<String> programs, graphs, links, blueprintInstances;
  final bool archived;

  /// Records outside the workout's own sessions that pin it; while any
  /// remain it can only be archived.
  bool get pinned =>
      programs.isNotEmpty ||
      graphs.isNotEmpty ||
      links.isNotEmpty ||
      blueprintInstances.isNotEmpty;

  Map<String, Object?> toJson() => {
    'templateId': templateId,
    'revisions': revisions,
    'sessions': sessions,
    'programs': programs,
    'graphs': graphs,
    'links': links,
    'blueprintInstances': blueprintInstances,
    'archived': archived,
    'canDelete': !pinned && sessions == 0,
    'canDeleteWithHistory': !pinned,
  };
}

/// Archiving, restoring and deleting workouts.
final class WorkoutArchiveService {
  const WorkoutArchiveService(this.repository);
  final TrainingRepository repository;

  Future<List<Map<String, Object?>>> archived() async => [
    for (final r in await repository.dietRecords(kind: workoutArchiveKind))
      r.snapshot,
  ]..sort((a, b) => '${a['templateId']}'.compareTo('${b['templateId']}'));

  Future<WorkoutUsage> usage(
    String templateId,
  ) => repository.transaction(() async {
    final revisions = [
      for (final r in await repository.revisions())
        if (r.definition.id == templateId) r,
    ];
    if (revisions.isEmpty)
      throw BodyTmiException('not_found', 'Workout not found: $templateId.');
    bool pins(Object? node) => switch (node) {
      {'type': 'day', 'templateId': final String id} => id == templateId,
      Map<Object?, Object?> m => m.values.any(pins),
      List<Object?> l => l.any(pins),
      _ => false,
    };
    return WorkoutUsage(
      templateId: templateId,
      revisions: revisions.length,
      sessions: (await repository.sessions(templateId: templateId)).length,
      programs: {
        for (final p in await repository.programRevisions())
          if (pins(p.definition.toJson())) p.definition.id,
      }.toList()..sort(),
      graphs: {
        for (final g in await repository.derivedTargetGraphRevisions())
          if (g.graph.plans.any((p) => p.templateId == templateId)) g.graph.id,
      }.toList()..sort(),
      links: {
        for (final l in await repository.leverLinkRevisions())
          if (l.link.members.any((m) => m.templateId == templateId)) l.link.id,
      }.toList()..sort(),
      blueprintInstances: {
        for (final i in await repository.blueprintInstances())
          for (final key in i.workouts.keys)
            if (i.workoutId(key) == templateId) i.id,
      }.toList()..sort(),
      archived: (await repository.dietRecords(
        kind: workoutArchiveKind,
      )).any((r) => r.id == templateId),
    );
  });

  Future<void> archive(String templateId, DateTime at) =>
      repository.transaction(() async {
        await usage(templateId); // must exist
        final existing = (await repository.dietRecords(
          kind: workoutArchiveKind,
        )).where((r) => r.id == templateId);
        if (existing.isNotEmpty) return;
        await repository.saveDietRecord(
          DietRecord(workoutArchiveKind, templateId, 1, {
            'templateId': templateId,
            'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
          }),
        );
      });

  Future<void> unarchive(String templateId) => repository.transaction(
    () => repository.deleteDietRecord(workoutArchiveKind, templateId),
  );

  /// Deletes every revision of the workout. A workout with sessions needs
  /// [withHistory], which deletes those sessions and everything recorded
  /// with them (results, clocks, progression decisions). Workouts pinned
  /// by programs, graphs, lever links or blueprint instances cannot be
  /// deleted.
  Future<WorkoutUsage> delete(
    String templateId, {
    required bool confirm,
    bool withHistory = false,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a workout requires confirm:true.');
    final u = await usage(templateId);
    if (u.pinned) {
      final by = [
        for (final p in u.programs) 'program $p',
        for (final g in u.graphs) 'graph $g',
        for (final l in u.links) 'lever link $l',
        for (final b in u.blueprintInstances) 'blueprint instance $b',
      ].join(', ');
      throw BodyTmiException(
        'conflict',
        'Workout $templateId is used by $by; archive it instead.',
      );
    }
    if (u.sessions > 0 && !withHistory)
      throw BodyTmiException(
        'conflict',
        'Workout $templateId has ${u.sessions} sessions; archive it, or '
            'delete it with its history (withHistory:true).',
      );
    await repository.deleteWorkout(templateId);
    await repository.deleteDietRecord(workoutArchiveKind, templateId);
    // Nothing left may refer to what was deleted.
    try {
      await StoredTrainingService(repository).exportArchive();
    } on BodyTmiException catch (e) {
      throw BodyTmiException(
        'conflict',
        'Other records depend on workout $templateId: ${e.message}',
      );
    }
    return u;
  });
}

/// Deletes one training session (finished or still in progress) and
/// everything recorded with it, after a version check. Refused while
/// other records depend on it, such as a later progression decision
/// anchored on its result; the session is then kept unchanged.
Future<Map<String, Object?>> deleteSession(
  TrainingRepository repository,
  String sessionId, {
  required int expectedVersion,
  required bool confirm,
}) => repository.transaction(() async {
  if (!confirm) invalid('Deleting a session requires confirm:true.');
  final session =
      await repository.session(sessionId) ??
      (throw BodyTmiException('not_found', 'Session not found: $sessionId.'));
  if (session.contentVersion != expectedVersion)
    throw BodyTmiException('conflict', 'Session $sessionId changed.');
  // A program day it completed: the latest one comes up again; an earlier
  // one becomes a neutral skip so later days stay where they are.
  final receipt = (await repository.programReceipts())
      .where((r) => r.sessionId == sessionId)
      .firstOrNull;
  var rewound = false;
  if (receipt != null) {
    await repository.deleteProgramReceipt(receipt.runId, receipt.ordinal);
    final run = (await repository.programRuns()).firstWhere(
      (r) => r.id == receipt.runId,
    );
    final upgradedSince = (await repository.programUpgrades()).any(
      (u) => u.runId == run.id && u.cursor > receipt.ordinal,
    );
    if (receipt.ordinal == run.cursor - 1 &&
        run.status != 'ended' &&
        !upgradedSince &&
        run.jumps.every((j) => j.ordinal <= receipt.ordinal)) {
      await repository.saveProgramRun(run.rewound());
      rewound = true;
    } else {
      await repository.insertProgramReceipt(
        ProgramReceipt(
          runId: receipt.runId,
          ordinal: receipt.ordinal,
          path: receipt.path,
          occurredAt: receipt.occurredAt,
          requestId:
              'deleted-${sessionId.length > 92 ? sessionId.substring(0, 92) : sessionId}',
        ),
      );
    }
  }
  // Shared lever steps its decisions appended go too when nothing came
  // after them on their link (otherwise validation refuses below).
  final applications = await repository.sharedLeverApplications();
  final heads = <String, int>{};
  for (final a in applications) {
    if ((heads[a.linkId] ?? 0) < a.sequence) heads[a.linkId] = a.sequence;
  }
  for (final a in applications) {
    if (a.originSessionId == sessionId && heads[a.linkId] == a.sequence)
      await repository.deleteSharedLeverApplication(a.linkId, a.sequence);
  }
  await repository.deleteSession(sessionId);
  // Targets other sessions prefilled from it keep their values but lose
  // the history-source provenance, as when a target is edited.
  var unlinked = 0;
  for (final other in await repository.sessions()) {
    if (!other.sets.any(
      (set) => set.sources.values.any((x) => x.sessionId == sessionId),
    ))
      continue;
    final json = jsonObject(jsonDecode(jsonEncode(other.toJson())), 'session');
    for (final set in jsonList(json, 'sets')) {
      final sources = jsonObject((set! as Map)['sources'], 'sources');
      sources.removeWhere((_, v) => (v! as Map)['sessionId'] == sessionId);
    }
    json['contentVersion'] = other.contentVersion + 1;
    await repository.updateSession(sessionFromJson(json));
    unlinked++;
  }
  try {
    await StoredTrainingService(repository).exportArchive();
  } on BodyTmiException catch (e) {
    throw BodyTmiException(
      'conflict',
      'Other records depend on session $sessionId: ${e.message}',
    );
  }
  return {
    'deleted': sessionId,
    'templateId': session.revision.definition.id,
    'status': session.status.name,
    if (unlinked > 0) 'unlinkedSessions': unlinked,
    if (receipt != null)
      'program': {
        'runId': receipt.runId,
        'ordinal': receipt.ordinal,
        'day': rewound ? 'again' : 'skipped',
      },
  };
});

/// Deletes a program run. Ending it keeps its history instead; a run with
/// sessions needs [withHistory], which deletes those sessions and
/// everything recorded with them (results, progression decisions,
/// training-max chains). Refused while other records depend on it.
Future<Map<String, Object?>> deleteProgramRun(
  TrainingRepository repository,
  String runId, {
  required bool confirm,
  bool withHistory = false,
}) => repository.transaction(() async {
  if (!confirm) invalid('Deleting a run requires confirm:true.');
  final run =
      (await repository.programRuns())
          .where((r) => r.id == runId)
          .firstOrNull ??
      (throw BodyTmiException('not_found', 'Run not found: $runId.'));
  final sessions = [
    for (final b in await repository.sessionPrograms())
      if (b.runId == runId) b.sessionId,
  ];
  if (sessions.isNotEmpty && !withHistory)
    throw BodyTmiException(
      'conflict',
      'Run $runId has ${sessions.length} sessions; end it to keep them, or '
          'delete it with its history (withHistory:true).',
    );
  // Receipts refer to the sessions, so the run's rows go first.
  await repository.deleteProgramRun(runId);
  for (final id in sessions) {
    await repository.deleteSession(id);
  }
  for (final r in await repository.dietRecords(kind: trainingMaxKind)) {
    if (r.snapshot['runId'] == runId)
      await repository.deleteDietRecord(r.kind, r.id);
  }
  try {
    await StoredTrainingService(repository).exportArchive();
  } on BodyTmiException catch (e) {
    throw BodyTmiException(
      'conflict',
      'Other records depend on run $runId: ${e.message}',
    );
  }
  return {
    'deleted': runId,
    'programId': run.program.definition.id,
    'sessionsDeleted': sessions.length,
  };
});

/// Diet-record kind marking a program as archived: hidden from program
/// lists and from starting new runs; its runs and their history stay.
const programArchiveKind = 'program-archive';

(String, int) decodeProgramArchive(Map<String, Object?> s) {
  checkKeys(s, {'programId', 'archivedAt'});
  parseInstant(s['archivedAt'], 'archivedAt');
  return (identifier(s, 'programId'), 1);
}

/// Archiving, restoring and deleting programs. A program that has been
/// run is deleted only once archived with every run ended or completed,
/// and only with its history: its runs, their sessions and everything
/// recorded with them go too.
final class ProgramArchiveService {
  const ProgramArchiveService(this.repository);
  final TrainingRepository repository;

  Future<List<Map<String, Object?>>> archived() async => [
    for (final r in await repository.dietRecords(kind: programArchiveKind))
      r.snapshot,
  ]..sort((a, b) => '${a['programId']}'.compareTo('${b['programId']}'));

  Future<Map<String, Object?>> usage(String programId) =>
      repository.transaction(() async {
        final revisions = [
          for (final r in await repository.programRevisions())
            if (r.definition.id == programId) r,
        ];
        if (revisions.isEmpty)
          throw BodyTmiException('not_found', 'Program not found: $programId.');
        final runs = [
          for (final r in await repository.programRuns())
            if (r.program.definition.id == programId) r,
        ];
        final blueprints = [
          for (final i in await repository.blueprintInstances())
            if (i.programRevision != null && i.id == programId) i.id,
        ];
        final runIds = {for (final r in runs) r.id};
        final sessions = [
          for (final b in await repository.sessionPrograms())
            if (runIds.contains(b.runId)) b.sessionId,
        ];
        final activeRuns = runs
            .where((r) => r.status == 'active' || r.status == 'paused')
            .length;
        final archived = (await repository.dietRecords(
          kind: programArchiveKind,
        )).any((r) => r.id == programId);
        return {
          'programId': programId,
          'revisions': revisions.length,
          'runs': runs.length,
          'activeRuns': activeRuns,
          'sessions': sessions.length,
          'blueprintInstances': blueprints,
          'archived': archived,
          'canDelete': runs.isEmpty && blueprints.isEmpty,
          'canDeleteWithHistory':
              blueprints.isEmpty &&
              activeRuns == 0 &&
              (runs.isEmpty || archived),
        };
      });

  Future<void> archive(String programId, DateTime at) =>
      repository.transaction(() async {
        await usage(programId);
        if ((await repository.dietRecords(
          kind: programArchiveKind,
        )).any((r) => r.id == programId))
          return;
        await repository.saveDietRecord(
          DietRecord(programArchiveKind, programId, 1, {
            'programId': programId,
            'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
          }),
        );
      });

  Future<void> unarchive(String programId) => repository.transaction(
    () => repository.deleteDietRecord(programArchiveKind, programId),
  );

  /// Deletes every revision of a program. A program that has been run
  /// needs [withHistory], an archived program and no active or paused
  /// run; its runs go with their sessions and everything recorded with
  /// them. Refused while other records depend on it.
  Future<Map<String, Object?>> delete(
    String programId, {
    required bool confirm,
    bool withHistory = false,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a program requires confirm:true.');
    final u = await usage(programId);
    if ((u['blueprintInstances']! as List).isNotEmpty)
      throw BodyTmiException(
        'conflict',
        'Program $programId belongs to a blueprint instance; delete the '
            'instance (blueprint delete-instance) or archive the program.',
      );
    final runs = u['runs']! as int;
    if (runs > 0) {
      if (!withHistory)
        throw BodyTmiException(
          'conflict',
          'Program $programId has $runs runs; archive it to keep them, or '
              'delete it with its history (withHistory:true).',
        );
      if (u['archived'] != true)
        throw BodyTmiException(
          'conflict',
          'Archive program $programId before deleting it with its history.',
        );
      if ((u['activeRuns']! as int) > 0)
        throw BodyTmiException(
          'conflict',
          'Program $programId has active or paused runs; end them first.',
        );
    }
    for (final r in await repository.programRuns()) {
      if (r.program.definition.id == programId)
        await deleteProgramRun(
          repository,
          r.id,
          confirm: true,
          withHistory: true,
        );
    }
    await repository.deleteProgram(programId);
    await repository.deleteDietRecord(programArchiveKind, programId);
    try {
      await StoredTrainingService(repository).exportArchive();
    } on BodyTmiException catch (e) {
      throw BodyTmiException(
        'conflict',
        'Other records depend on program $programId: ${e.message}',
      );
    }
    return u;
  });
}
