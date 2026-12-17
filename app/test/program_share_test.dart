import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/backup.dart';
import 'package:bodytmi_app/src/exercise_dataset.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_test.dart' show FakeTransfer;
import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  testWidgets('share a program as a file and import it as your own', (
    tester,
  ) async {
    exerciseDataset = () async => '../data/exercises/openexercisedb.json.gz';
    final transfer = FakeTransfer();
    fileTransfer = transfer;
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-program-share-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await tester.binding.setSurfaceSize(const Size(480, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(
        tester.element(find.byType(Scaffold).first),
        clock: clock,
      );
      await waitFor(tester, find.text('Upper/Lower'));
      await settle();

      // The program's own menu: Share sends a file.
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Upper/Lower'),
            matching: find.byType(ListTile),
          ),
          matching: find.byTooltip('More options'),
        ),
      );
      await settle();
      await tester.tap(find.text('Share'));
      await waitFor(tester, find.text('Import a shared program'));
      for (var i = 0; i < 50 && transfer.saved == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(transfer.sharedName, 'upper-lower.bodytmi-program.json');
      final document = jsonDecode(utf8.decode(transfer.saved!)) as Map;
      expect(document['format'], 'bodytmi-catalog-import/1');

      // The file comes back in as a second program of your own.
      await tester.tap(find.text('Import a shared program'));
      await waitFor(tester, find.text('Import shared program'));
      expect(find.text('Workouts: 2'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await waitFor(
        tester,
        find.text('Upper/Lower was added to your programs.'),
      );
      final programs = await pumped(
        tester,
        profile.call<List<Object?>>('program list'),
      );
      expect({
        for (final p in programs) ((p! as Map)['definition'] as Map)['id'],
      }, containsAll(['strength', 'upper-lower']));
    } finally {
      fileTransfer = const SystemFileTransfer();
      await tester.pump(const Duration(seconds: 5));
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
