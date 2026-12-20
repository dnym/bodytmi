import 'package:bodytmi_core/bodytmi_core.dart' show ExerciseDataset;
import 'package:bodytmi_app/src/muscle_map.dart';

import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/exercise_dataset.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// The Train tab counts the demo's working sets per muscle group.
void main() {
  testWidgets('sets per muscle on the Train tab', (tester) async {
    exerciseDataset = () async => '../data/exercises/openexercisedb.json.gz';
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-muscle-card-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: DateTime.now());
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 4000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await settle();
      await tester.tap(find.text('Train'));
      await waitFor(tester, find.text('SETS PER MUSCLE'));
      await tester.tap(find.text('Last 4 weeks'));
      await waitFor(tester, find.byKey(const ValueKey('muscle-back')));
      await settle();
      expect(find.byKey(const ValueKey('muscle-chest')), findsOneWidget);
      expect(find.byKey(const ValueKey('muscle-quads')), findsOneWidget);
      // The body map shades the regions of trained groups only.
      final map = tester.widget<MuscleMap>(
        find.byKey(const ValueKey('muscle-map')),
      );
      expect(map.colors.keys, containsAll(['chest', 'quadriceps']));
      expect(map.colors.containsKey('calves'), isFalse);
      expect(find.text('10 or more'), findsOneWidget);
      expect(find.textContaining('/ week'), findsWidgets);
      expect(find.textContaining('Not trained:'), findsOneWidget);
      expect(find.textContaining('No muscles known'), findsNothing);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('set muscles for an exercise that has none', (tester) async {
    exerciseDataset = () async => '../data/exercises/openexercisedb.json.gz';
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-muscle-edit-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: DateTime.now());
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      // Bench press loses its muscles.
      await profile.write('exercise publish', {
        'exercise': {'id': 'bench-press'},
        'expectedRevision': 1,
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 4000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await settle();
      await tester.tap(find.text('Train'));
      await waitFor(tester, find.text('SETS PER MUSCLE'));
      await tester.tap(find.text('Last 4 weeks'));
      await waitFor(
        tester,
        find.byKey(const ValueKey('set-muscles-bench-press')),
      );
      expect(find.byKey(const ValueKey('muscle-chest')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('set-muscles-bench-press')));
      await waitFor(tester, find.byKey(const ValueKey('muscle-group-chest')));
      await settle();
      // Save without a main muscle is refused.
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(
        find.text('Choose at least one main muscle group.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('muscle-group-chest')));
      await tester.tap(find.byKey(const ValueKey('muscle-group-triceps')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('muscle-group-triceps')));
      await tester.pump();
      expect(find.text('Triceps · Also works'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.byKey(const ValueKey('muscle-chest')));
      final shown = await pumped(
        tester,
        profile.call<Map<String, Object?>>('exercise show', {
          'exerciseId': 'bench-press',
        }),
      );
      expect((shown['exercise']! as Map)['muscles'], {
        'primary': ['chest'],
        'secondary': ['triceps'],
      });
      expect(
        find.byKey(const ValueKey('set-muscles-bench-press')),
        findsNothing,
      );
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  test('every muscle group region of the exercise library is drawn', () {
    final dataset = ExerciseDataset.fromJson(
      jsonDecode(
        utf8.decode(
          gzip.decode(
            File('../data/exercises/openexercisedb.json.gz').readAsBytesSync(),
          ),
        ),
      ),
    );
    final drawn = {...frontRegions.keys, ...backRegions.keys};
    // The map shades by muscle group, so the groups' regions are the ones
    // drawn (finer regions of single muscles are not).
    final named = {for (final g in dataset.groups) ...g.regions};
    expect(named.difference(drawn), isEmpty);
    expect(drawn.difference(named), isEmpty);
  });
}
