import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A program can be paused, resumed and ended from the Train tab.
void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  testWidgets('pause, resume and end a program', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<String> status() async =>
        '${(await pumped(tester, profile.call<Map<String, Object?>>('run show', {'runId': 'strength'})))['status']}';

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-run-menu-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      await tester.tap(find.text('Train').last);
      await waitFor(tester, find.text('UPPER/LOWER'));
      await settle();

      await tester.tap(find.byTooltip('More options').first);
      await settle();
      await tester.tap(find.text('Pause program'));
      await waitFor(tester, find.text('PAUSED PROGRAMS'));
      expect(await status(), 'paused');
      expect(find.text('UPPER/LOWER'), findsNothing);

      await tester.tap(find.byTooltip('More options').first);
      await settle();
      await tester.tap(find.text('Resume program'));
      await waitFor(tester, find.text('UPPER/LOWER'));
      expect(await status(), 'active');

      await tester.tap(find.byTooltip('More options').first);
      await settle();
      await tester.tap(find.text('End program'));
      await waitFor(tester, find.text('End Upper/Lower?'));
      await tester.tap(find.widgetWithText(FilledButton, 'End program'));
      await waitFor(tester, find.text('Upper/Lower ended'));
      await settle();
      expect(await status(), 'ended');
      expect(find.text('UPPER/LOWER'), findsNothing);
      expect(find.text('PAUSED PROGRAMS'), findsNothing);
      // Finished workouts stay in history.
      expect(find.text('HISTORY'), findsOneWidget);

      // The ended run is listed and can be deleted for good, workouts too.
      await waitFor(tester, find.text('Finished programs (1)'));
      await tester.tap(find.text('Finished programs (1)'));
      await settle();
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Upper/Lower'),
          matching: find.byTooltip('More options'),
        ),
      );
      await settle();
      expect(find.text('End program'), findsNothing);
      await tester.tap(find.text('Delete').last);
      await waitFor(tester, find.textContaining('removed for good'));
      await tester.tap(find.widgetWithText(FilledButton, 'Delete for good'));
      for (
        var i = 0;
        i < 100 && find.text('Finished programs (1)').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      expect(find.text('Finished programs (1)'), findsNothing);
      final runs = await pumped(
        tester,
        profile.call<List<Object?>>('run list'),
      );
      expect(runs.cast<Map>().any((r) => r['id'] == 'strength'), isFalse);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
