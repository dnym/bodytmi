import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/exercise_dataset.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// The exercise picker searches and browses the bundled library; picking
/// an exercise copies it into the catalog with its muscles, and the sheet
/// shows what it trains, with AI-written text labelled.
void main() {
  testWidgets('pick an exercise from the library', (tester) async {
    exerciseDataset = () async => '../data/exercises/openexercisedb.json.gz';
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-library-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await tester.ensureVisible(find.text('New workout').last);
      await tester.tap(find.text('New workout').last);
      await waitFor(tester, find.text('Add exercise'));
      await tester.tap(find.text('Add exercise'));
      await settle();
      await tester.tap(find.text('Tap to choose'));
      await settle();

      // Browse by muscle group.
      await waitFor(tester, find.text('Chest'));
      await tester.tap(find.text('Chest'));
      await settle();
      expect(find.textContaining(' · Chest'), findsWidgets);
      await tester.tap(find.text('Chest'));
      await settle();

      // Search, and pick.
      await tester.enterText(find.byType(TextField).last, 'bench press');
      await settle();
      await waitFor(tester, find.text('Bench Press'));
      await tester.tap(find.text('Bench Press'));
      await settle();
      expect(find.text('Bench Press'), findsOneWidget);
      await waitFor(tester, find.text('About this exercise'));
      await tester.tap(find.text('About this exercise'));
      await settle();
      expect(find.textContaining('Mainly:'), findsOneWidget);
      expect(find.textContaining('AI-written'), findsWidgets);

      final catalog = await pumped(
        tester,
        profile.call<List<Object?>>('exercise list'),
      );
      final bench = ((catalog.single! as Map)['exercise'] as Map);
      expect(bench['id'], 'bench-press');
      expect((bench['source'] as Map)['dataset'], 'openexercisedb');
      expect(((bench['muscles'] as Map)['primary'] as List), isNotEmpty);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
