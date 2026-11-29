import 'dart:io';
import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'support.dart';

const _dataset = 'data/exercises/openexercisedb.json.gz';

Future<Object?> _run(String command, Map<String, Object?> request) async =>
    (await executeCommand(command, {'schemaVersion': 1, ...request}))['data'];

void exerciseDatasetTests() {
  test('the shipped exercise dataset parses and searches', () async {
    final d = await readExerciseDataset(_dataset);
    equal(d.id, 'openexercisedb');
    equal(d.source['license'], 'CC-BY-SA-4.0');
    check(d.exercises.length > 800);
    check(d.exercises.values.every((e) => e.primary.isNotEmpty));
    check(d.exercises.values.every((e) => e.license.isNotEmpty));
    equal(d.search('bench press').first.exercise.name, 'Bench Press');
    // Browsing a muscle group lists only exercises training it first hand.
    final chest = d.search('', group: 'chest', limit: 1000);
    check(chest.length > 20);
    check(
      chest.every(
        (h) => h.exercise.primary.any((m) => d.groupOf(m) == 'chest'),
      ),
    );
    // Merged IDs lead to the exercise they became.
    final (old, current) = d.aliases.entries.map((e) => (e.key, e.value)).first;
    equal(d.exercise(old)!.id, current);
    final shown =
        await _run('exercise dataset-show', {'dataset': _dataset, 'id': old})
            as Map;
    equal(shown['id'], current);
    equal(shown['mergedFrom'], old);
    check(shown['aiWritten'] is bool);
    final info =
        await _run('exercise dataset-info', {'dataset': _dataset}) as Map;
    equal((info['groups'] as List).length, d.groups.length);
  });

  test('adopting copies an exercise once, with its muscles', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-oedb-');
    final db = '${dir.path}/db.sqlite';
    try {
      // A starter-catalog bench press of the same name and ID is linked.
      await _run('exercise publish', {
        'database': db,
        'exercise': {'id': 'bench-press', 'name': 'Bench press'},
        'expectedRevision': 0,
      });
      final linked =
          await _run('exercise adopt', {
                'database': db,
                'dataset': _dataset,
                'id': '73',
              })
              as Map;
      equal(linked['published'], true);
      equal((linked['exercise'] as Map)['id'], 'bench-press');
      equal(linked['revision'], 2);
      equal(((linked['exercise'] as Map)['source'] as Map)['id'], '73');
      check(
        (((linked['exercise'] as Map)['muscles'] as Map)['primary'] as List)
            .isNotEmpty,
      );
      equal(linked['implementation'], 'barbell');
      // Again: the same exercise, nothing new.
      final again =
          await _run('exercise adopt', {
                'database': db,
                'dataset': _dataset,
                'id': '73',
              })
              as Map;
      equal(again['published'], false);
      equal(again['revision'], 2);
      // A different exercise under a taken ID gets a fresh one.
      await _run('exercise publish', {
        'database': db,
        'exercise': {'id': 'crunches', 'name': 'My crunch variation'},
        'expectedRevision': 0,
      });
      final crunch =
          await _run('exercise adopt', {
                'database': db,
                'dataset': _dataset,
                'id': '167',
              })
              as Map;
      equal((crunch['exercise'] as Map)['id'], 'crunches-2');
      final store = await TrainingStore.open(db);
      try {
        await store.archive(); // portable and valid
      } finally {
        await store.close();
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
