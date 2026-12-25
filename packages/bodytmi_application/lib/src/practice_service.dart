import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'canonical_json.dart';
import 'catalog_removal_service.dart' show decodeCatalogArchive;
import 'timing_service.dart';
import 'training_repository.dart';

const practiceKind = 'practice';
const practiceSessionKind = 'practice-session';

/// Diet-record kind hiding a practice from lists; its sessions stay.
const practiceArchiveKind = 'practice-archive';
(String, int) decodePracticeArchive(Map<String, Object?> s) =>
    decodeCatalogArchive(s);

/// Archive and backup check of practices, their sessions and clocks.
void validatePracticeRecords(
  List<DietRecord> records,
  List<TimingActivity> timers,
) => validatePractices(
  [
    for (final r in records)
      if (r.kind == practiceKind) PracticeRevision.fromJson(r.snapshot),
  ],
  [
    for (final r in records)
      if (r.kind == practiceSessionKind) PracticeSession.fromJson(r.snapshot),
  ],
  timers,
);

/// Practices (meditation, breathing, quiet rest, stretching...) and their
/// timed sessions. The clock is an ordinary timing activity owned by the
/// session, so the single foreground clock (F9), pause, resume and recovery
/// after a crash work as for training; a clock running out awaits
/// confirmation and confirming completes the session.
final class PracticeService {
  const PracticeService(this.repository);
  final TrainingRepository repository;

  Future<List<PracticeRevision>> revisions() async => [
    for (final r in await repository.dietRecords(kind: practiceKind))
      PracticeRevision.fromJson(r.snapshot),
  ];

  Future<PracticeRevision> revision(String id, [int? number]) async {
    final all = [
      for (final r in await revisions())
        if (r.practice.id == id) r,
    ]..sort((a, b) => a.number.compareTo(b.number));
    if (all.isEmpty)
      throw BodyTmiException('not_found', 'Practice $id is not defined.');
    if (number == null) return all.last;
    return all.where((r) => r.number == number).firstOrNull ??
        (throw BodyTmiException(
          'not_found',
          'Practice $id has no revision $number.',
        ));
  }

  Future<PracticeRevision> define(
    PracticeDefinition practice,
    int expectedRevision,
  ) => repository.transaction(() async {
    final all = [
      for (final r in await revisions())
        if (r.practice.id == practice.id) r,
    ]..sort((a, b) => a.number.compareTo(b.number));
    if ((all.lastOrNull?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Practice revision changed.');
    final next = PracticeRevision.publish(practice, previous: all.lastOrNull);
    await repository.saveDietRecord(
      DietRecord(practiceKind, practice.id, next.number, next.toJson()),
    );
    return next;
  });

  Future<List<PracticeSession>> sessions() async => [
    for (final r in await repository.dietRecords(kind: practiceSessionKind))
      PracticeSession.fromJson(r.snapshot),
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  Future<PracticeSession> session(String id) async =>
      (await sessions()).where((s) => s.id == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'Practice session $id not found.'));

  Future<void> _save(PracticeSession s) => repository.saveDietRecord(
    DietRecord(practiceSessionKind, s.id, 1, s.toJson()),
  );

  static String clockIdOf(String sessionId) => 'practice-$sessionId';

  /// Starts a session with a paused clock. A retry with the same inputs
  /// returns the stored session.
  Future<({PracticeSession session, TimingActivity clock})> start({
    required String id,
    required String practiceId,
    int? revision,
    required String at,
    Object? before,
    String? trackId,
    int? durationSeconds,
    bool openEnded = false,
  }) => repository.transaction(() async {
    if (openEnded && durationSeconds != null)
      invalid('An open-ended session has no durationSeconds.');
    if (id.length > 80) invalid('A practice session id is at most 80.');
    final p = await this.revision(practiceId, revision);
    final ratings = p.practice.checkRatings(before, 'before');
    if (trackId != null && !p.practice.playlist.any((t) => t['id'] == trackId))
      invalid('Practice $practiceId has no track $trackId.');
    if (durationSeconds != null &&
        (durationSeconds < 1 || durationSeconds > 86400))
      invalid('durationSeconds is 1–86400.');
    final next = PracticeSession.fromJson({
      'schemaVersion': 1,
      'id': id,
      'version': 1,
      'practice': {'id': practiceId, 'revision': p.number},
      'startedAt': at,
      'clockId': clockIdOf(id),
      'status': 'active',
      if (ratings.isNotEmpty) 'before': ratings,
      'trackId': ?trackId,
      'durationSeconds': ?durationSeconds,
      if (openEnded) 'openEnded': true,
    });
    final existing = (await sessions()).where((s) => s.id == id).firstOrNull;
    if (existing != null) {
      final first = {...existing.toJson(), 'version': 1, 'status': 'active'}
        ..remove('after')
        ..remove('actual')
        ..remove('confirmedAt')
        ..remove('notes');
      if (canonicalJson(first) != canonicalJson(next.toJson()))
        throw BodyTmiException('conflict', 'Practice session $id exists.');
      return (
        session: existing,
        clock: await TimingService(repository).show(existing.clockId!),
      );
    }
    final holder = await _clockHolder();
    if (holder != null)
      throw BodyTmiException(
        'conflict',
        'Another clock is active ($holder); finish, stop or discard it '
            'first.',
      );
    final clock = TimingActivity.create(
      id: clockIdOf(id),
      sessionId: next.clockSessionId,
      setId: 'practice',
      metric: 'duration',
      plan: p.practice.planFor(
        p.practice.sessionSeconds(
          durationSeconds: durationSeconds,
          trackId: trackId,
          openEnded: openEnded,
        ),
      ),
      at: parseInstant(at, 'at'),
      owner: 'practice',
    );
    await repository.saveTimingActivity(clock);
    await _save(next);
    return (session: next, clock: clock);
  });

  /// What holds the profile's single clock, described for a person: a
  /// practice session, a workout's set or rest timer, or a reserved timed
  /// block. Null when the clock is free.
  Future<String?> _clockHolder() async {
    for (final t in await repository.activeTimingActivities()) {
      if (t.sessionId.startsWith('practice:')) {
        final id = t.sessionId.substring('practice:'.length);
        final s = (await sessions()).where((s) => s.id == id).firstOrNull;
        return 'practice session $id'
            '${s == null ? '' : ' of ${s.practiceId}, started ${s.date}'}';
      }
      final session = await repository.session(t.sessionId);
      return '${t.status} ${t.plan.restOnly ? 'rest' : 'set'} timer of '
          'workout session ${t.sessionId}'
          '${session == null ? '' : ' (${session.definition.name})'}';
    }
    for (final c in await repository.windowCheckpoints()) {
      if (c.reserved) return 'timed block of workout session ${c.sessionId}';
    }
    for (final c in await repository.repeatCheckpoints()) {
      if (c.reserved)
        return 'AMRAP block ${c.id}'
            '${c.sessionId == null ? '' : ' of workout session ${c.sessionId}'}';
    }
    return null;
  }

  /// Ends the practice clock before (or at) its target; it then awaits
  /// confirmation. Open-ended practices always end this way.
  Future<TimingActivity> end(String id, int clockVersion, DateTime at) async {
    final s = await session(id);
    if (s.status != 'active') invalid('The practice session is not active.');
    return TimingService(
      repository,
    ).stop(s.clockId!, clockVersion, at, confirm: true);
  }

  /// Records the actual time from the ended clock, after-ratings and notes.
  Future<PracticeSession> confirm(
    String id,
    int expectedVersion,
    String at, {
    Object? after,
    String? notes,
  }) => repository.transaction(() async {
    final s = await session(id);
    if (s.status == 'confirmed') return s;
    if (s.status != 'active') invalid('The practice session was abandoned.');
    if (s.version != expectedVersion)
      throw const BodyTmiException('conflict', 'Practice session changed.');
    final p = await revision(s.practiceId, s.practiceRevision);
    final ratings = p.practice.checkRatings(after, 'after');
    final timing = TimingService(repository);
    final clock = await timing.show(s.clockId!);
    if (clock.status != 'awaitingConfirmation')
      invalid(
        clock.status == 'running'
            ? 'The clock is running; pause or recover it, then end it.'
            : 'End the practice clock before confirming the session.',
      );
    final instant = parseInstant(at, 'at');
    final next = PracticeSession.fromJson({
      ...s.toJson(),
      'version': s.version + 1,
      'status': 'confirmed',
      'confirmedAt': at,
      'actual': {
        'milliseconds': clock.effortElapsedMilliseconds,
        'source': 'clock',
        'termination': clock.termination,
      },
      if (ratings.isNotEmpty) 'after': ratings,
      'notes': ?notes,
    });
    await repository.saveTimingActivity(
      clock.confirmPractice(instant, next.version),
    );
    await _save(next);
    return next;
  });

  /// Saves the session when its practice says so (`saveWhenDone`) and its
  /// clock reached the planned time; otherwise leaves it as it is.
  Future<PracticeSession> saveIfDone(String id, String at) =>
      repository.transaction(() async {
        final s = await session(id);
        if (s.status != 'active') return s;
        final p = await revision(s.practiceId, s.practiceRevision);
        final clock = await TimingService(repository).show(s.clockId!);
        if (!p.practice.saveWhenDone ||
            clock.status != 'awaitingConfirmation' ||
            clock.termination != 'target')
          return s;
        return confirm(id, s.version, at);
      });

  /// Sets the after-ratings and notes of a saved session; one left out
  /// keeps its value.
  Future<PracticeSession> rate(
    String id,
    int expectedVersion, {
    Object? after,
    String? notes,
  }) => repository.transaction(() async {
    final s = await session(id);
    if (s.status != 'confirmed') invalid('Only a saved session is rated.');
    if (s.version != expectedVersion)
      throw const BodyTmiException('conflict', 'Practice session changed.');
    final p = await revision(s.practiceId, s.practiceRevision);
    final ratings = p.practice.checkRatings(after, 'after');
    final next = PracticeSession.fromJson({
      ...s.toJson(),
      'version': s.version + 1,
      if (ratings.isNotEmpty) 'after': ratings,
      'notes': ?notes,
    });
    await _save(next);
    return next;
  });

  /// Discards the clock and marks the session abandoned.
  Future<PracticeSession> abandon(String id, int expectedVersion) =>
      repository.transaction(() async {
        final s = await session(id);
        if (s.status != 'active')
          invalid('The practice session is not active.');
        if (s.version != expectedVersion)
          throw const BodyTmiException('conflict', 'Practice session changed.');
        final timing = TimingService(repository);
        final clock = await timing.show(s.clockId!);
        await repository.saveTimingActivity(
          clock.stop(DateTime.now().toUtc(), discard: true),
        );
        final next = PracticeSession.fromJson({
          ...s.toJson(),
          'version': s.version + 1,
          'status': 'abandoned',
        });
        await _save(next);
        return next;
      });

  /// Logs a practice done without the timer: entered time, no clock.
  Future<PracticeSession> log({
    required String id,
    required String practiceId,
    int? revision,
    required String at,
    required int milliseconds,
    Object? before,
    Object? after,
    String? notes,
  }) => repository.transaction(() async {
    if ((await sessions()).any((s) => s.id == id))
      throw BodyTmiException('conflict', 'Practice session $id exists.');
    final p = await this.revision(practiceId, revision);
    final b = p.practice.checkRatings(before, 'before');
    final a = p.practice.checkRatings(after, 'after');
    final next = PracticeSession.fromJson({
      'schemaVersion': 1,
      'id': id,
      'version': 1,
      'practice': {'id': practiceId, 'revision': p.number},
      'startedAt': at,
      'status': 'confirmed',
      'confirmedAt': at,
      'actual': {'milliseconds': milliseconds, 'source': 'manual'},
      if (b.isNotEmpty) 'before': b,
      if (a.isNotEmpty) 'after': a,
      'notes': ?notes,
    });
    await _save(next);
    return next;
  });

  // Archive and deletion (delete for good, or keep history).

  /// What names [practiceId] outside its own sessions: routines, goals,
  /// trials and saved reviews.
  Future<List<String>> _namedBy(String practiceId) async {
    final needle = '"practiceId":${jsonEncode(practiceId)}';
    return [
      for (final kind in const ['routine', 'goal', 'trial', 'saved-review'])
        for (final r in await repository.dietRecords(kind: kind))
          if (jsonEncode(r.snapshot).contains(needle)) '$kind ${r.id}',
    ]..sort();
  }

  Future<Map<String, Object?>> usage(String practiceId) async {
    final p = await revision(practiceId);
    final logged = [
      for (final s in await sessions())
        if (s.practiceId == practiceId) s,
    ];
    final namedBy = await _namedBy(practiceId);
    final active = logged.any((s) => s.status == 'active');
    return {
      'practiceId': practiceId,
      'name': p.practice.json['name'],
      'sessions': logged.length,
      'activeSession': active,
      'usedBy': namedBy,
      'archived': (await repository.dietRecords(
        kind: practiceArchiveKind,
      )).any((r) => r.id == practiceId),
      'canDelete': logged.isEmpty && namedBy.isEmpty,
      'canDeleteWithHistory': !active && namedBy.isEmpty,
    };
  }

  Future<List<String>> archivedIds() async => [
    for (final r in await repository.dietRecords(kind: practiceArchiveKind))
      r.id,
  ];

  Future<Map<String, Object?>> archive(String practiceId, DateTime at) =>
      repository.transaction(() async {
        await revision(practiceId);
        if (!(await archivedIds()).contains(practiceId))
          await repository.saveDietRecord(
            DietRecord(practiceArchiveKind, practiceId, 1, {
              'id': practiceId,
              'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
            }),
          );
        return usage(practiceId);
      });

  Future<Map<String, Object?>> unarchive(String practiceId) =>
      repository.transaction(() async {
        await revision(practiceId);
        await repository.deleteDietRecord(practiceArchiveKind, practiceId);
        return usage(practiceId);
      });

  /// Deletes every revision of the practice. Logged sessions need
  /// [withHistory], which deletes them and their clocks too; a running
  /// session must be ended or abandoned first, and a practice a routine,
  /// goal, trial or review names can only be archived.
  Future<Map<String, Object?>> deletePractice(
    String practiceId, {
    required bool confirm,
    bool withHistory = false,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a practice requires confirm:true.');
    final u = await usage(practiceId);
    final usedBy = u['usedBy']! as List;
    if (usedBy.isNotEmpty)
      throw BodyTmiException(
        'conflict',
        'Practice $practiceId is used by ${usedBy.join(', ')}; archive it '
            'instead.',
      );
    if (u['activeSession'] == true)
      throw BodyTmiException(
        'conflict',
        'Practice $practiceId has a session in progress; end or abandon it '
            'first.',
      );
    if ((u['sessions']! as int) > 0 && !withHistory)
      throw BodyTmiException(
        'conflict',
        'Practice $practiceId has ${u['sessions']} sessions; archive it, or '
            'delete it with its history (withHistory:true).',
      );
    for (final s in await sessions()) {
      if (s.practiceId == practiceId) await _deleteSession(s);
    }
    await repository.deleteDietRecord(practiceKind, practiceId);
    await repository.deleteDietRecord(practiceArchiveKind, practiceId);
    return u;
  });

  Future<void> _deleteSession(PracticeSession s) async {
    if (s.clockId != null) await repository.deleteTimingActivity(s.clockId!);
    await repository.deleteDietRecord(practiceSessionKind, s.id);
  }

  /// Deletes one practice session (any status) and its clock.
  Future<Map<String, Object?>> deleteSession(
    String id,
    int expectedVersion, {
    required bool confirm,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a practice session requires confirm:true.');
    final s = await session(id);
    if (s.version != expectedVersion)
      throw const BodyTmiException('conflict', 'Practice session changed.');
    await _deleteSession(s);
    return {'deleted': id, 'practiceId': s.practiceId, 'status': s.status};
  });
}
