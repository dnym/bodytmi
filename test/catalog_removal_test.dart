import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'fixtures.dart';
import 'support.dart';

void catalogRemovalTests() {
  test('catalog records archive, or delete only when unused', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-removal-');
    final path = '${dir.path}/db.sqlite';
    final store = await TrainingStore.open(path);
    try {
      final equipment = EquipmentService(store);
      final catalog = CatalogService(store);
      final removal = CatalogRemovalService(store);
      Future<String> code(Future<Object?> Function() f) async {
        try {
          await f();
        } on BodyTmiException catch (e) {
          return e.code;
        }
        return 'ok';
      }

      for (final id in ['gym-bar-1', 'spare'])
        await equipment.publishEquipment(
          EquipmentDefinition.fromJson({'id': id}),
          0,
        );
      for (final id in ['home', 'old'])
        await equipment.publishGym(GymDefinition.fromJson({'id': id}), 0);
      await equipment.publishInstance(
        EquipmentInstance.fromJson({
          'id': 'bar-a',
          'equipmentId': 'gym-bar-1',
          'gym': 'home',
        }),
        0,
      );
      for (final id in ['bench-press', 'unused'])
        await catalog.publishExercise(
          ExerciseDefinition.fromJson({'id': id}),
          0,
        );
      await catalog.publishImplementation(
        ExerciseImplementation.fromJson({
          'id': 'barbell',
          'exerciseId': 'bench-press',
        }),
        0,
      );
      final training = StoredTrainingService(store);
      await training.publish(definition(), 0);
      await training.start('s1', 'upper-a', 1, instant(1), gym: 'home');

      // Unused records go for good; asking first writes nothing.
      jsonEqual(await removal.usage('equipment', 'spare'), {
        'kind': 'equipment',
        'id': 'spare',
        'archived': false,
        'canDelete': true,
      });
      equal(
        await code(() => removal.delete('gym', 'old', confirm: false)),
        'validation',
      );
      await removal.delete('gym', 'old', confirm: true);
      await removal.delete('equipment', 'spare', confirm: true);
      await removal.delete('exercise', 'unused', confirm: true);
      equal(await code(() => removal.usage('gym', 'old')), 'not_found');

      // Used records: a conflict that names the use; archive instead.
      for (final (kind, id, use) in [
        ('gym', 'home', 'still in use'),
        ('equipment', 'gym-bar-1', 'workout upper-a'),
        ('exercise', 'bench-press', 'workout upper-a'),
        ('implementation', 'barbell', 'workout upper-a'),
      ]) {
        final u = await removal.usage(kind, id);
        equal(u['canDelete'], false);
        check('${u['reason']}'.contains(use), '$kind: ${u['reason']}');
        equal(
          await code(() => removal.delete(kind, id, confirm: true)),
          'conflict',
        );
        equal(await store.catalogRevisionCount(kind, id), 1);
      }
      await removal.archive('gym', 'home', instant(2));
      await removal.archive('gym', 'home', instant(3)); // already archived
      jsonEqual(await removal.archivedIds('gym'), ['home']);
      equal((await removal.usage('gym', 'home'))['archived'], true);
      await removal.unarchive('gym', 'home');
      jsonEqual(await removal.archivedIds('gym'), <String>[]);

      // The session bound bar-a at home; a later spare bar is unused.
      equal(
        await code(() => removal.delete('instance', 'bar-a', confirm: true)),
        'conflict',
      );
      await equipment.publishInstance(
        EquipmentInstance.fromJson({'id': 'loose', 'equipmentId': 'gym-bar-1'}),
        0,
      );
      await removal.archive('instance', 'loose', instant(2));
      await removal.delete('instance', 'loose', confirm: true);
      jsonEqual(await removal.archivedIds('instance'), <String>[]);
      await store.archive();
    } finally {
      await store.close();
    }
    try {
      // Through the CLI.
      Future<Map<String, Object?>> run(String c, Map<String, Object?> r) =>
          executeCommand(c, {'schemaVersion': 1, 'database': path, ...r});
      equal(
        ((await run('equipment usage', {'id': 'gym-bar-1'}))['data']!
            as Map)['canDelete'],
        false,
      );
      await run('equipment archive', {
        'id': 'gym-bar-1',
        'at': '2026-12-02T10:00:00Z',
      });
      jsonEqual((await run('equipment archived', {}))['data'], ['gym-bar-1']);
      // A graph nothing uses goes; the CLI names the kinds it knows.
      final graph = example('derived-graph-practice');
      await run('graph publish', {
        'graph': graph['graph'],
        'expectedRevision': 0,
      });
      final graphId = '${(graph['graph']! as Map)['id']}';
      equal(
        ((await run('graph usage', {'id': graphId}))['data']!
            as Map)['canDelete'],
        true,
      );
      await run('graph delete', {'id': graphId, 'confirm': true});
      try {
        await run('graph show', {'graphId': graphId});
        throw StateError('deleted graph still shown');
      } on BodyTmiException catch (e) {
        equal(e.code, 'not_found');
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
