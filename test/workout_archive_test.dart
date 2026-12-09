import 'dart:io';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'rest_range_test.dart' show expectRejects;
import 'support.dart';

Future<void> _conflict(Future<Object?> Function() action) async {
  try {
    await action();
  } on BodyTmiException catch (e) {
    equal(e.code, 'conflict');
    return;
  }
  throw StateError('Expected a conflict.');
}

void workoutArchiveTests() {
  test('workouts archive, delete when unused, or with their history', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-archive-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      final archive = WorkoutArchiveService(store);
      await training.publish(definition(), 0);
      final other = WorkoutDefinition.fromJson({
        ...definition().toJson(),
        'id': 'upper-b',
      });
      await training.publish(other, 0);
      await training.publish(other, 1);

      // Unused: deletes every revision.
      final unused = await archive.usage('upper-b');
      equal(unused.revisions, 2);
      equal(unused.toJson()['canDelete'], true);
      await expectRejects(() => archive.delete('upper-b', confirm: false));
      await archive.delete('upper-b', confirm: true);
      check(
        (await store.revisions()).every((r) => r.definition.id != 'upper-b'),
      );

      // With history: a finished session and a started traversal.
      var s = await training.start('s1', 'upper-a', 1, instant(1));
      for (final set in s.sets) {
        s = await training.edit(
          s.id,
          s.contentVersion,
          (x) => const TrainingService().complete(
            x,
            set.id,
            const {},
            acceptSuggested: true,
          ),
        );
      }
      await training.edit(s.id, s.contentVersion, (x) => x.finish(instant(2)));
      await training.start('s2', 'upper-a', 1, instant(3));
      await ExecutionService(store).start('x2', 's2', instant(3));

      await archive.archive('upper-a', instant(4));
      await archive.archive('upper-a', instant(5)); // already archived
      jsonEqual(await archive.archived(), [
        {'archivedAt': '2026-10-04T12:00:00.000Z', 'templateId': 'upper-a'},
      ]);
      final used = await archive.usage('upper-a');
      equal(used.sessions, 2);
      check(used.archived);
      equal(used.toJson()['canDelete'], false);
      await _conflict(() => archive.delete('upper-a', confirm: true));
      // Archiving keeps everything; unarchive brings it back.
      await archive.unarchive('upper-a');
      check(!(await archive.usage('upper-a')).archived);
      await archive.archive('upper-a', instant(4));

      await archive.delete('upper-a', confirm: true, withHistory: true);
      equal((await store.sessions()).length, 0);
      equal((await store.revisions()).length, 0);
      equal((await store.executions()).length, 0);
      equal((await archive.archived()).length, 0);
      await store.archive(); // nothing left dangling

      // Pinned by a program: archive only.
      await training.publish(definition(), 0);
      await ProgramService(store).publish(
        ProgramDefinition.fromJson(example('program-strength')['definition']),
        0,
      );
      final pinned = await archive.usage('upper-a');
      jsonEqual(pinned.programs, ['strength']);
      equal(pinned.toJson()['canDeleteWithHistory'], false);
      await _conflict(
        () => archive.delete('upper-a', confirm: true, withHistory: true),
      );
      check((await store.revisions()).isNotEmpty);

      // Programs: never run deletes; run archives only.
      final programs = ProgramArchiveService(store);
      final strength = ProgramDefinition.fromJson(
        example('program-strength')['definition'],
      );
      final spare = ProgramDefinition.fromJson({
        ...strength.toJson(),
        'id': 'spare',
      });
      await ProgramService(store).publish(spare, 0);
      equal((await programs.usage('spare'))['canDelete'], true);
      await programs.delete('spare', confirm: true);
      check(
        (await store.programRevisions()).every(
          (r) => r.definition.id != 'spare',
        ),
      );
      await ProgramService(
        store,
      ).create('run', 'strength', 1, instant(6), loop: true);
      equal((await programs.usage('strength'))['runs'], 1);
      await _conflict(() => programs.delete('strength', confirm: true));
      await programs.archive('strength', instant(6));
      equal((await programs.archived()).single['programId'], 'strength');
      await programs.unarchive('strength');
      equal((await programs.archived()).length, 0);
      await store.archive();
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });

  test('single sessions delete unless later records depend on them', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-del-session-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      final progression = StoredProgressionService(store);
      final rule = jsonObject(
        jsonObject(example('progression-preset')['preset'], 'preset')['rule'],
        'rule',
      );
      await training.publish(definition(), 0);
      Future<TrainingSession> finished(String id, int day) async {
        final s = await training.start(id, definition().id, 1, instant(day));
        return training.edit(id, s.contentVersion, (s) {
          for (final set in s.sets)
            s = const TrainingService().complete(
              s,
              set.id,
              const {},
              acceptSuggested: true,
            );
          return s.finish(instant(day).add(const Duration(hours: 1)));
        });
      }

      Future<void> accepted(String id, int day) async {
        final p = await progression.propose(id, 'bench-heavy', rule);
        await progression.accept(id, 'bench-heavy', p.version, instant(day));
      }

      // An in-progress workout is discarded.
      final active = await training.start('a', definition().id, 1, instant(1));
      await expectRejects(
        () => deleteSession(
          store,
          'a',
          expectedVersion: active.contentVersion,
          confirm: false,
        ),
      );
      await _conflict(
        () => deleteSession(
          store,
          'a',
          expectedVersion: active.contentVersion + 1,
          confirm: true,
        ),
      );
      jsonEqual(
        await deleteSession(
          store,
          'a',
          expectedVersion: active.contentVersion,
          confirm: true,
        ),
        {'deleted': 'a', 'templateId': 'upper-a', 'status': 'active'},
      );
      check(await store.session('a') == null);

      // A later decision anchored on s1 keeps s1 until s2 is gone.
      final s1 = await finished('s1', 2);
      await accepted('s1', 3);
      final s2 = await finished('s2', 4);
      await accepted('s2', 5);
      await _conflict(
        () => deleteSession(
          store,
          's1',
          expectedVersion: s1.contentVersion,
          confirm: true,
        ),
      );
      check(await store.session('s1') != null);
      await deleteSession(
        store,
        's2',
        expectedVersion: s2.contentVersion,
        confirm: true,
      );
      await deleteSession(
        store,
        's1',
        expectedVersion: s1.contentVersion,
        confirm: true,
      );
      equal((await store.sessions()).length, 0);
      await store.archive();

      // A program session goes; the run keeps its cursor.
      final programs = ProgramService(store);
      await programs.publish(
        ProgramDefinition.fromJson(example('program-strength')['definition']),
        0,
      );
      var run = await programs.create(
        'run',
        'strength',
        1,
        instant(6),
        loop: true,
      );
      Future<TrainingSession> day(String id, int at) async {
        run = (await store.programRuns()).single;
        final p = await programs.start(
          'run',
          run.contentVersion,
          id,
          instant(at),
        );
        return training.edit(id, p.contentVersion, (s) {
          for (final set in s.sets)
            s = const TrainingService().complete(
              s,
              set.id,
              const {},
              acceptSuggested: true,
            );
          return s.finish(instant(at).add(const Duration(hours: 1)));
        });
      }

      int cursor() => run.cursor;
      final p1 = await day('p1', 7);
      final p2 = await day('p2', 8);
      run = (await store.programRuns()).single;
      equal(cursor(), 2);
      // An earlier day becomes a neutral skip; the cursor stays.
      check(
        p2.sets.any((x) => x.sources.values.any((h) => h.sessionId == 'p1')),
      );
      final gone = await deleteSession(
        store,
        'p1',
        expectedVersion: p1.contentVersion,
        confirm: true,
      );
      jsonEqual(gone['program'], {
        'runId': 'run',
        'ordinal': 0,
        'day': 'skipped',
      });
      equal(gone['unlinkedSessions'], 1);
      // p2 keeps its targets but no longer cites p1.
      final kept = (await store.session('p2'))!;
      equal(kept.contentVersion, p2.contentVersion + 1);
      check(kept.sets.every((x) => x.sources.isEmpty));
      for (var i = 0; i < kept.sets.length; i++)
        jsonEqual(
          {
            for (final e in kept.sets[i].suggested.entries)
              e.key: e.value.toJson(),
          },
          {
            for (final e in p2.sets[i].suggested.entries)
              e.key: e.value.toJson(),
          },
        );
      run = (await store.programRuns()).single;
      equal(cursor(), 2);
      check(
        (await store.programReceipts()).any(
          (r) => r.ordinal == 0 && r.requestId == 'deleted-p1',
        ),
      );
      // The latest day comes up again.
      equal(
        ((await deleteSession(
              store,
              'p2',
              expectedVersion: kept.contentVersion,
              confirm: true,
            ))['program']!
            as Map)['day'],
        'again',
      );
      run = (await store.programRuns()).single;
      equal(cursor(), 1);
      await day('p3', 9);
      run = (await store.programRuns()).single;
      equal(cursor(), 2);
      await store.archive();
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });

  test('program runs delete, with their sessions when asked', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-del-run-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      final programs = ProgramService(store);
      await training.publish(definition(), 0);
      await programs.publish(
        ProgramDefinition.fromJson(example('program-strength')['definition']),
        0,
      );
      // Never started: gone at once.
      await programs.create('empty', 'strength', 1, instant(1), loop: true);
      await expectRejects(
        () => deleteProgramRun(store, 'empty', confirm: false),
      );
      equal(
        (await deleteProgramRun(
          store,
          'empty',
          confirm: true,
        ))['sessionsDeleted'],
        0,
      );
      // With a finished day: end keeps it; delete needs withHistory.
      final run = await programs.create(
        'run',
        'strength',
        1,
        instant(2),
        loop: true,
      );
      var s = await programs.start('run', run.contentVersion, 'r1', instant(3));
      s = await training.edit('r1', s.contentVersion, (x) {
        for (final set in x.sets)
          x = const TrainingService().complete(
            x,
            set.id,
            const {},
            acceptSuggested: true,
          );
        return x.finish(instant(3).add(const Duration(hours: 1)));
      });
      await _conflict(() => deleteProgramRun(store, 'run', confirm: true));
      // A run's program cannot be deleted while it has runs.
      await _conflict(
        () => ProgramArchiveService(store).delete('strength', confirm: true),
      );
      await deleteProgramRun(store, 'run', confirm: true, withHistory: true);
      equal((await store.programRuns()).length, 0);
      check(await store.session('r1') == null);
      equal((await store.programReceipts()).length, 0);
      await store.archive();
      await ProgramArchiveService(store).delete('strength', confirm: true);
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });

  test(
    'a run program deletes with its history once archived and ended',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-del-prog-');
      final store = await TrainingStore.open('${dir.path}/db.sqlite');
      try {
        final training = StoredTrainingService(store);
        final programs = ProgramService(store);
        final archive = ProgramArchiveService(store);
        await training.publish(definition(), 0);
        await programs.publish(
          ProgramDefinition.fromJson(example('program-strength')['definition']),
          0,
        );
        var run = await programs.create(
          'run',
          'strength',
          1,
          instant(2),
          loop: true,
        );
        var s = await programs.start(
          'run',
          run.contentVersion,
          'r1',
          instant(3),
        );
        s = await training.edit('r1', s.contentVersion, (x) {
          for (final set in x.sets)
            x = const TrainingService().complete(
              x,
              set.id,
              const {},
              acceptSuggested: true,
            );
          return x.finish(instant(3).add(const Duration(hours: 1)));
        });
        await programs.create('other', 'strength', 1, instant(4), loop: true);
        var u = await archive.usage('strength');
        equal(u['runs'], 2);
        equal(u['sessions'], 1);
        equal(u['activeRuns'], 2);
        equal(u['canDeleteWithHistory'], false);
        // Without history, unarchived, or with active runs: refused.
        await _conflict(() => archive.delete('strength', confirm: true));
        await _conflict(
          () => archive.delete('strength', confirm: true, withHistory: true),
        );
        await archive.archive('strength', instant(5));
        await _conflict(
          () => archive.delete('strength', confirm: true, withHistory: true),
        );
        for (final r in await store.programRuns()) {
          await programs.end(r.id, r.contentVersion, instant(5));
        }
        u = await archive.usage('strength');
        equal(u['canDeleteWithHistory'], true);
        equal(u['canDelete'], false);
        final deleted = await archive.delete(
          'strength',
          confirm: true,
          withHistory: true,
        );
        equal(deleted['sessions'], 1);
        equal((await store.programRuns()).length, 0);
        equal((await store.programRevisions()).length, 0);
        check(await store.session('r1') == null);
        equal((await archive.archived()).length, 0);
        // The workout itself stays: deleting a program does not reach it.
        check((await store.revisions()).isNotEmpty);
        await store.archive();
      } finally {
        await store.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
