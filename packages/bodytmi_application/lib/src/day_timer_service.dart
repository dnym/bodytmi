import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

const dayTimerKind = 'day-timer';
const dayTimerRunKind = 'day-timer-run';
const dayTimerArchiveKind = 'day-timer-archive';

/// Day timers and their runs. At most one run is going at a time; it is
/// separate from the workout and practice clock.
final class DayTimerService {
  const DayTimerService(this.repository);
  final TrainingRepository repository;

  Future<List<DayTimerRevision>> revisions() async =>
      [
        for (final r in await repository.dietRecords(kind: dayTimerKind))
          DayTimerRevision.fromJson(r.snapshot),
      ]..sort((a, b) {
        final c = a.timer.id.compareTo(b.timer.id);
        return c != 0 ? c : a.number.compareTo(b.number);
      });

  Future<DayTimerRevision> revision(String id, [int? number]) async {
    final all = [
      for (final r in await revisions())
        if (r.timer.id == id && (number == null || r.number == number)) r,
    ];
    return all.lastOrNull ??
        (throw BodyTmiException('not_found', 'Day timer $id not found.'));
  }

  Future<DayTimerRevision> define(DayTimer timer, int expectedRevision) =>
      repository.transaction(() async {
        final last = (await revisions())
            .where((r) => r.timer.id == timer.id)
            .lastOrNull;
        if ((last?.number ?? 0) != expectedRevision)
          throw const BodyTmiException('conflict', 'Day timer changed.');
        final next = DayTimerRevision.publish(timer, previous: last);
        await repository.saveDietRecord(
          DietRecord(dayTimerKind, timer.id, next.number, next.toJson()),
        );
        return next;
      });

  Future<Set<String>> archivedIds() async => {
    for (final r in await repository.dietRecords(kind: dayTimerArchiveKind))
      r.id,
  };

  Future<void> setArchived(String id, DateTime? at) =>
      repository.transaction(() async {
        await revision(id);
        await repository.deleteDietRecord(dayTimerArchiveKind, id);
        if (at != null)
          await repository.saveDietRecord(
            DietRecord(dayTimerArchiveKind, id, 1, {
              'id': id,
              'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
            }),
          );
      });

  Future<List<DayTimerRun>> runs() async => [
    for (final r in await repository.dietRecords(kind: dayTimerRunKind))
      DayTimerRun.fromJson(r.snapshot),
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  Future<DayTimerRun> run(String id) async =>
      (await runs()).where((r) => r.id == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'Day timer run $id not found.'));

  Future<Map<String, Object?>> view(DayTimerRun r, DateTime at) async {
    final t = (await revision(r.timerId, r.timerRevision)).timer;
    // A run looked at from before its start (a changed clock) has not begun.
    final now = r.events.lastOrNull?.at ?? r.startedAt;
    return {
      ...r.toJson(),
      'name': t.name,
      'state': dayTimerState(r, t, at.isBefore(now) ? now : at),
    };
  }

  /// The run going (or paused) at [at], if any.
  Future<Map<String, Object?>?> active(DateTime at) async {
    for (final r in (await runs()).reversed) {
      final v = await view(r, at);
      final status = (v['state']! as Map)['status'];
      if (status == 'running' || status == 'paused') return v;
    }
    return null;
  }

  Future<void> _save(DayTimerRun r) => repository.saveDietRecord(
    DietRecord(dayTimerRunKind, r.id, 1, r.toJson()),
  );

  Future<DayTimerRun> start(String id, String timerId, String at) =>
      repository.transaction(() async {
        final t = await revision(timerId);
        final instant = parseInstant(at, 'at');
        final going = await active(instant);
        if (going != null)
          throw BodyTmiException(
            'conflict',
            'Day timer ${going['name']} is running; stop it first.',
          );
        if ((await runs()).any((r) => r.id == id))
          throw BodyTmiException('conflict', 'Day timer run $id exists.');
        final r = DayTimerRun.fromJson({
          'schemaVersion': 1,
          'id': id,
          'version': 1,
          'timer': {'id': timerId, 'revision': t.number},
          'startedAt': at,
          'events': <Object?>[],
        });
        await _save(r);
        return r;
      });

  /// Applies [event]. [expectedIndex] is the timer the user saw: a timer
  /// that ended in the meantime is not skipped or postponed by mistake.
  Future<DayTimerRun> act(
    String id,
    int expectedVersion,
    Map<String, Object?> event, {
    int? expectedIndex,
  }) => repository.transaction(() async {
    final r = await run(id);
    if (r.version != expectedVersion)
      throw const BodyTmiException('conflict', 'Day timer run changed.');
    final next = r.withEvent(event);
    final timer = (await revision(r.timerId, r.timerRevision)).timer;
    final start = r.startedAt.millisecondsSinceEpoch;
    final before = DayTimerTrace(timer, start, r.events)
      ..advanceTo(next.events.last.at.millisecondsSinceEpoch);
    if (expectedIndex != null && before.current?.index != expectedIndex)
      throw const BodyTmiException(
        'conflict',
        'Another timer has started since; look again.',
      );
    before.apply(next.events.last);
    await _save(next);
    return next;
  });

  Future<void> deleteRun(String id, int expectedVersion) =>
      repository.transaction(() async {
        if ((await run(id)).version != expectedVersion)
          throw const BodyTmiException('conflict', 'Day timer run changed.');
        await repository.deleteDietRecord(dayTimerRunKind, id);
      });

  /// Deletes every revision; its runs need [withHistory] and go with it.
  Future<int> delete(String id, {bool withHistory = false}) =>
      repository.transaction(() async {
        await revision(id);
        final own = [
          for (final r in await runs())
            if (r.timerId == id) r,
        ];
        if (own.isNotEmpty && !withHistory)
          throw BodyTmiException(
            'conflict',
            'Day timer $id has ${own.length} runs; archive it, or delete it '
                'with its history (withHistory:true).',
          );
        for (final r in own) {
          await repository.deleteDietRecord(dayTimerRunKind, r.id);
        }
        await repository.deleteDietRecord(dayTimerKind, id);
        await repository.deleteDietRecord(dayTimerArchiveKind, id);
        return own.length;
      });
}
