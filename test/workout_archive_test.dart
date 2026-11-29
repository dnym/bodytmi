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
}
