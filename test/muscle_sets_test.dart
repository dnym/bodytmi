import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'dart:io';

import 'fixtures.dart';
import 'support.dart';

void muscleSetsTests() {
  test('working sets per muscle group from finalized sessions', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-muscles-');
    final path = '${dir.path}/db.sqlite';
    final store = await TrainingStore.open(path);
    try {
      final training = StoredTrainingService(store);
      await CatalogService(store).publishExercise(
        ExerciseDefinition.fromJson({
          'id': 'bench-press',
          'muscles': {
            'primary': ['pectoralis_major'],
            'secondary': [
              'triceps_brachii',
              'delt_anterior',
              'pecs_clavicular',
            ],
          },
        }),
        0,
      );
      await training.publish(definition(), 0);
      final other = definition().toJson();
      other['id'] = 'mystery-day';
      for (final slot in other['slots']! as List) {
        (slot as Map)['exercise'] = 'mystery';
      }
      await training.publish(WorkoutDefinition.fromJson(other), 0);
      Future<void> done(String id, String template, int day) async {
        var s = await training.start(id, template, 1, instant(day));
        s = await training.edit(id, s.contentVersion, (x) {
          for (final set in x.sets.take(3))
            x = const TrainingService().complete(
              x,
              set.id,
              const {},
              acceptSuggested: true,
            );
          for (final set in x.sets.skip(3))
            x = const TrainingService().skip(x, set.id, confirm: true);
          return x.finish(instant(day).add(const Duration(hours: 1)));
        });
      }

      await done('in', 'upper-a', 5);
      await done('mystery', 'mystery-day', 6);
      await done('before', 'upper-a', 1);
      await training.start('active', 'upper-a', 1, instant(7));
      await store.close();
      final data =
          (await executeCommand('store muscle-sets', {
                'schemaVersion': 1,
                'database': path,
                'from': '2026-10-03T00:00:00Z',
                'until': '2026-10-10T00:00:00Z',
                'exerciseDataset':
                    '${Directory.current.path}/data/exercises/'
                    'openexercisedb.json.gz',
              }))['data']!
              as Map<String, Object?>;
      equal(data['policy'], 'bodytmi-muscle-sets/2');
      equal(data['sessions'], 2);
      equal(data['sets'], 6);
      final groups = {
        for (final g in data['groups']! as List) (g as Map)['id']: g['sets'],
      };
      equal(groups['chest'], '3');
      equal(groups['triceps'], '1.5');
      equal(groups['shoulders'], '1.5');
      equal(groups['calves'], '0');
      Map<String, Object?> group(String id) => (data['groups']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((g) => g['id'] == id);
      // One week: sets per week equal the sets; under 5 is the lowest band.
      equal(group('chest')['setsPerWeek'], '3.0');
      equal(group('chest')['band'], 'under5');
      equal(group('calves')['band'], null);
      jsonEqual(group('chest')['regions'], ['chest']);
      check(
        '${(data['weeklySets']! as Map)['source']}'.contains('Schoenfeld'),
        'guidance names its source',
      );
      equal(weeklySetBand(4.9), 'under5');
      equal(weeklySetBand(5), '5to9');
      equal(weeklySetBand(10), '10plus');
      equal(((data['groups']! as List).first as Map)['id'], 'chest');
      jsonEqual(data['unknown'], [
        {'exerciseId': 'mystery', 'sets': 3},
      ]);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
