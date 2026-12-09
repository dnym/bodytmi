import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/body_detail.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A daily step goal set on the Steps screen shows on its chart and on the
/// Body card; it applies from today, so earlier days keep none.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);

  testWidgets('set, show and clear the daily step goal', (tester) async {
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

    Future<Map> goalOn(String date) => pumped(
      tester,
      profile.call<Map<String, Object?>>('stepgoal show', {'date': date}),
    );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-step-goal-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openSteps(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('No step goal set.'));
      await tester.tap(find.byKey(const ValueKey('set-step-goal')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('step-goal-field')),
        '7500',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Change goal'));
      expect(await goalOn('2026-11-18'), containsPair('steps', 7500));
      expect(await goalOn('2026-11-17'), containsPair('steps', null));
      expect(find.textContaining('of 7,500 today'), findsOneWidget);
      // Only today has a goal, so at most one day is judged.
      expect(find.textContaining('Goal reached'), findsOneWidget);
      expect(find.textContaining('of 1 days'), findsOneWidget);

      // The Body card shows today's progress against it.
      await tester.pageBack();
      await settle();
      await tester.tap(find.text('Body').last);
      await waitFor(tester, find.textContaining('of 7,500 today'));

      // Clearing it from today.
      openSteps(tester.element(find.byType(Scaffold).first), clock: clock);
      await settle();
      await waitFor(tester, find.text('Change goal'));
      await tester.tap(find.byKey(const ValueKey('set-step-goal')));
      await settle();
      await tester.tap(find.text('No goal'));
      await waitFor(tester, find.text('No step goal set.'));
      expect(await goalOn('2026-11-18'), containsPair('steps', null));
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
