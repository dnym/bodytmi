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
}
