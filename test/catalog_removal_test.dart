import 'dart:convert';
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
        'canDeleteWithHistory': true,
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

  test('catalog records delete with what exists because of them', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-removal-h-');
    final path = '${dir.path}/db.sqlite';
    Future<Map<String, Object?>> run(String c, Map<String, Object?> r) async =>
        (await executeCommand(c, {
              'schemaVersion': 1,
              'database': path,
              ...r,
            }))['data']!
            as Map<String, Object?>;
    Future<String> code(Future<Object?> Function() f) async {
      try {
        await f();
      } on BodyTmiException catch (e) {
        return e.code;
      }
      return 'ok';
    }

    try {
      // A measure takes its observations and series policy along.
      await run('measure define', {
        'measure': {
          'id': 'resting-hr',
          'name': 'Resting heart rate',
          'kind': 'quantity',
          'dimension': 'frequency',
          'unit': 'bpm',
          'summaries': ['mean', 'last', 'count'],
        },
        'expectedRevision': 0,
      });
      for (final (id, bpm) in [('hr-1', '58'), ('hr-2', '61')])
        await run('observation record', {
          'observation': {
            'id': id,
            'measure': 'resting-hr',
            'value': {'value': bpm, 'unit': 'bpm'},
            'observedAt': '2026-12-0${id.substring(3)}T06:30:00+01:00',
          },
        });
      var u = await run('measure usage', {'id': 'resting-hr'});
      equal(u['canDelete'], false);
      equal(u['canDeleteWithHistory'], true);
      jsonEqual(u['withHistory'], {'observations': 2});
      // Only once archived.
      equal(
        await code(
          () => run('measure delete', {
            'id': 'resting-hr',
            'confirm': true,
            'withHistory': true,
          }),
        ),
        'conflict',
      );
      await run('measure archive', {
        'id': 'resting-hr',
        'at': '2026-12-09T10:00:00Z',
      });
      final deleted = await run('measure delete', {
        'id': 'resting-hr',
        'confirm': true,
        'withHistory': true,
      });
      jsonEqual(deleted['withHistory'], {'observations': 2});
      equal(
        await code(() => run('observation show', {'id': 'hr-1'})),
        'not_found',
      );

      // A measure a CSV mapping names still refuses.
      await run('measure define', {
        'measure': {
          'id': 'glucose',
          'name': 'Glucose',
          'kind': 'quantity',
          'dimension': 'frequency',
          'unit': 'bpm',
        },
        'expectedRevision': 0,
      });
      await run('csv mapping-save', {
        'mapping': {
          'format': 'bodytmi-csv-mapping/1',
          'id': 'meter',
          'namespace': 'meter',
          'decimal': '.',
          'date': {'column': 'date', 'format': 'YYYY-MM-DD'},
          'columns': [
            {'column': 'value', 'measure': 'glucose'},
          ],
        },
        'expectedVersion': 0,
      });
      u = await run('measure usage', {'id': 'glucose'});
      equal(u['canDeleteWithHistory'], false);
      check('${u['historyReason']}'.contains('csv-mapping meter'), '$u');

      // An exercise takes its implementations; an equipment or a gym its
      // instances, and sessions at a gym lose the gym.
      await run('exercise publish', {
        'exercise': {'id': 'old-row'},
        'expectedRevision': 0,
      });
      await run('implementation publish', {
        'implementation': {'id': 'old-row-cable', 'exerciseId': 'old-row'},
        'expectedRevision': 0,
      });
      await run('equipment publish', {
        'equipment': {'id': 'old-rack'},
        'expectedRevision': 0,
      });
      await run('gym publish', {
        'gym': {'id': 'old-gym'},
        'expectedRevision': 0,
      });
      await run('instance publish', {
        'instance': {
          'id': 'rack-1',
          'equipmentId': 'old-rack',
          'gym': 'old-gym',
        },
        'expectedRevision': 0,
      });
      await run('store publish', {
        'definition': example('upper-a')['definition'],
        'expectedRevision': 0,
      });
      await run('store start', {
        'id': 's1',
        'templateId': 'upper-a',
        'revision': 1,
        'startedAt': '2026-12-09T09:00:00+01:00',
        'gym': 'old-gym',
        'unboundSlots': ['bench-heavy', 'bench-light'],
      });
      for (final (kind, id, cascade) in [
        ('exercise', 'old-row', {'implementations': 1}),
        ('gym', 'old-gym', {'instances': 1, 'sessions': 1}),
        ('equipment', 'old-rack', <String, Object?>{}),
      ]) {
        u = await run('$kind usage', {'id': id});
        check(u['canDelete'] == (kind == 'equipment'), '$kind $u');
        await run('$kind archive', {'id': id, 'at': '2026-12-09T10:00:00Z'});
        final d = await run('$kind delete', {
          'id': id,
          'confirm': true,
          'withHistory': true,
        });
        jsonEqual(d['withHistory'], cascade);
      }
      final session = await run('store show', {'id': 's1'});
      equal((session['session'] ?? session) is Map, true);
      check(!jsonEncode(session).contains('old-gym'), 'gym left on session');
      // Everything still validates as a whole.
      await run('archive export', {'destination': '${dir.path}/x.json'});
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
