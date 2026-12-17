import 'dart:convert';
import 'dart:io';
import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'support.dart';

Map<String, Object?> _q(String value, String unit) => {
  'value': value,
  'unit': unit,
};

Future<void> _conflicts(Future<Object?> Function() action, String code) async {
  try {
    await action();
  } on BodyTmiException catch (e) {
    equal(e.code, code);
    return;
  }
  check(false, 'expected $code');
}

/// A program shared as a file becomes the receiver's own program.
void programShareTests() {
  test('a shared program imports as an equal program of your own', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-share-');
    final theirs = await TrainingStore.open('${dir.path}/a.sqlite');
    final mine = await TrainingStore.open('${dir.path}/b.sqlite');
    try {
      final library = await readExerciseDataset(
        'data/exercises/openexercisedb.json.gz',
      );
      await CatalogImportService(theirs).apply(
        CatalogImportDocument.fromJson(
          jsonDecode(File('data/starter-catalog.json').readAsStringSync()),
        ),
        onChanged: 'reject',
        confirm: true,
      );
      await BlueprintService(theirs).instantiate(
        'gzclp',
        1,
        'gz',
        {
          'squat-t1': _q('60', 'kg'),
          'pulldown-start': _q('30', 'kg'),
          'row-start': _q('16', 'kg'),
        },
        expectedInstance: 0,
        library: library,
      );
      final shares = ProgramShareService(theirs);
      final shared = await shares.share('gz');
      // The same program shares as the same file.
      equal(jsonEncode(await shares.share('gz')), jsonEncode(shared));
      final text = jsonEncode(shared);
      final blueprint = (shared['blueprints']! as List).single as Map;
      equal(
        ((blueprint['workouts'] as Map).keys.toList()..sort()).join(','),
        'a1,a2,b1,b2',
      );
      check((blueprint['presets'] as Map).containsKey('t1-lower'), 'presets');
      check(text.contains(r'{"$library":"615"}'), 'library exercises by ID');
      check(!shared.containsKey('exercises'), 'library exercises not copied');
      check(
        !jsonEncode(Map.of(blueprint)..remove('id')).contains('"gz-'),
        'no identities of the sender',
      );

      // Through JSON, as a file would travel.
      final document = CatalogImportDocument.fromJson(jsonDecode(text));
      final importer = ProgramShareService(mine);
      rejects(
        () => CatalogImportDocument.fromJson({...shared, 'runs': <Object?>[]}),
      );
      await _conflicts(
        () => importer.preview(document, 'lifting'),
        'validation', // library exercises need the dataset
      );
      final preview = await importer.preview(
        document,
        'lifting',
        library: library,
      );
      equal(preview['applied'], false);
      equal((preview['program']! as Map)['id'], 'lifting');
      equal(preview['libraryExercises'], 6);
      check((await mine.programRevisions()).isEmpty, 'a preview keeps nothing');
      check((await mine.exerciseRevisions()).isEmpty, 'nor its exercises');
      await _conflicts(
        () => importer.import(
          document,
          'lifting',
          confirm: false,
          library: library,
        ),
        'validation',
      );

      final report = await importer.import(
        document,
        'lifting',
        confirm: true,
        library: library,
      );
      equal(report['applied'], true);
      jsonEqual(report['workouts'], {
        'lifting-a1': 1,
        'lifting-a2': 1,
        'lifting-b1': 1,
        'lifting-b2': 1,
      });
      // Every document equals the sender's under the new name.
      String renamed(Object? json) => canonicalJson(json)
          .replaceAll('"gz-', '"lifting-')
          .replaceAll('"id":"gz"', '"id":"lifting"');
      equal(
        canonicalJson(
          (await ProgramService(mine).revision('lifting')).definition.toJson(),
        ),
        renamed(
          (await ProgramService(theirs).revision('gz')).definition.toJson(),
        ),
      );
      for (final key in ['a1', 'a2', 'b1', 'b2']) {
        equal(
          canonicalJson(
            (await StoredTrainingService(
              mine,
            ).revision('lifting-$key')).definition.toJson(),
          ),
          renamed(
            (await StoredTrainingService(
              theirs,
            ).revision('gz-$key')).definition.toJson(),
          ),
        );
      }
      equal(
        canonicalJson(
          (await PresetService(mine).revision('lifting-t3')).preset.toJson(),
        ),
        renamed(
          (await PresetService(theirs).revision('gz-t3')).preset.toJson(),
        ),
      );
      // It runs like any program.
      final programs = ProgramService(mine);
      final run = await programs.create(
        'r',
        'lifting',
        1,
        instant(1),
        loop: true,
      );
      final session = await programs.start(
        'r',
        run.contentVersion,
        's1',
        instant(1),
      );
      equal(session.definition.id, 'lifting-a1');
      await StoredTrainingService(mine).exportArchive();

      // The same file under the same name is a retry: nothing new.
      await importer.import(
        document,
        'lifting',
        confirm: true,
        library: library,
      );
      equal((await ProgramService(mine).revision('lifting')).number, 1);
      // Another name is a second, independent program.
      await importer.import(document, 'again', confirm: true, library: library);
      equal((await mine.blueprintRevisions()).length, 1);
    } finally {
      await theirs.close();
      await mine.close();
      await dir.delete(recursive: true);
    }
  });

  test(
    'own exercises travel; the receiver keeps theirs of the same ID',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-share-');
      final theirs = await TrainingStore.open('${dir.path}/a.sqlite');
      final mine = await TrainingStore.open('${dir.path}/b.sqlite');
      try {
        Future<void> catalog(TrainingStore store, String exerciseName) async {
          await CatalogService(store).publishExercise(
            ExerciseDefinition.fromJson({
              'id': 'bench-press',
              'name': exerciseName,
            }),
            0,
          );
        }

        await catalog(theirs, 'Bench press');
        await CatalogService(theirs).publishImplementation(
          ExerciseImplementation.fromJson({
            'id': 'barbell',
            'exerciseId': 'bench-press',
          }),
          0,
        );
        await EquipmentService(theirs).publishEquipment(
          EquipmentDefinition.fromJson({'id': 'gym-bar-1', 'name': 'Bar'}),
          0,
        );
        final training = StoredTrainingService(theirs);
        await training.publish(definition(), 0);
        // A second revision the program does not pin must not be shared.
        await training.publish(
          WorkoutDefinition.fromJson({
            ...copyJson(definition().toJson()),
            'name': 'Upper A, changed',
          }),
          1,
        );
        await ProgramService(theirs).publish(
          ProgramDefinition.fromJson(example('program-strength')['definition']),
          0,
        );
        final shared = await ProgramShareService(theirs).share('strength');
        equal(
          ((shared['exercises']! as List).single as Map)['id'],
          'bench-press',
        );
        equal(
          ((shared['implementations']! as List).single as Map)['id'],
          'barbell',
        );
        equal(
          ((shared['equipment']! as List).single as Map)['id'],
          'gym-bar-1',
        );

        await catalog(mine, 'My bench');
        final report = await ProgramShareService(mine).import(
          CatalogImportDocument.fromJson(jsonDecode(jsonEncode(shared))),
          'strength',
          confirm: true,
        );
        equal(((report['catalog']! as Map)['counts'] as Map)['changed'], 1);
        final exercises = await mine.exerciseRevisions();
        equal(exercises.single.exercise.name, 'My bench');
        equal((await mine.implementationRevisions()).single.number, 1);
        final workout = await StoredTrainingService(
          mine,
        ).revision('strength-upper-a');
        equal(workout.number, 1);
        equal(workout.definition.name, 'Upper A');
        await StoredTrainingService(mine).exportArchive();
      } finally {
        await theirs.close();
        await mine.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
