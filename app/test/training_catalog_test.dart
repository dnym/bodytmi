import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/training_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// More → Progression rules and Exercise groups: the rules workouts use,
/// a new rule, and a group of exercises that filters Progress.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);
  late Directory dir;
  late ProfileClient profile;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-catalog-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    await tester.binding.setSurfaceSize(const Size(480, 2400));
    await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await settle(tester);
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
    });
    await pumped(tester, profile.close());
    await tester.runAsync(() => dir.delete(recursive: true));
  }

  testWidgets('progression rules: listed with their workouts, a new one', (
    tester,
  ) async {
    await open(tester);
    try {
      openProgressionRules(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Strength 3–5 reps, +2.5 kg'));
      expect(find.textContaining('3–5 reps, then +2.5 kg'), findsOneWidget);
      expect(
        find.textContaining('10 % lighter after 3 missed workouts in a row'),
        findsNWidgets(2),
      );
      expect(
        find.textContaining('Used in: Lower A, Upper A'),
        findsNWidgets(2),
      );

      await tester.tap(find.byKey(const ValueKey('new-rule')));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Double 8–12 reps, +2.5 kg'));
      await settle(tester);
      expect(find.textContaining('Not used in any workout.'), findsOneWidget);
      final rules = await pumped(
        tester,
        profile.call<List<Object?>>('preset list'),
      );
      expect(rules, hasLength(3));
    } finally {
      await close(tester);
    }
  });

  testWidgets('an exercise group filters Progress', (tester) async {
    await open(tester);
    try {
      openExerciseGroups(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('No groups yet.'));
      await tester.tap(find.byKey(const ValueKey('new-group')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('group-name')), 'Pull');
      await tester.tap(find.text('Lat pulldown'));
      await tester.tap(find.text('One arm row'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Lat pulldown, One arm row'));
      final groups = await pumped(
        tester,
        profile.call<List<Object?>>('family list'),
      );
      expect((groups.single! as Map)['family'], {
        'id': 'pull',
        'name': 'Pull',
        'exercises': ['lat-pulldown', 'one-arm-row'],
      });

      // Editing saves a new revision of the same group.
      await tester.tap(find.text('Pull'));
      await settle(tester);
      await tester.tap(find.text('One arm row').last);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      expect(
        await pumped(tester, profile.call<List<Object?>>('family list')),
        hasLength(2),
      );

      // Train → Progress shows only the group's exercises when chosen.
      Navigator.of(tester.element(find.text('Exercise groups'))).pop();
      await settle(tester);
      await tester.tap(find.text('Train').last);
      await waitFor(tester, find.byKey(const ValueKey('group-pull')));
      await settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('group-pull')));
      expect(find.widgetWithText(ListTile, 'Bench press'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('group-pull')));
      await tester.pump();
      expect(find.widgetWithText(ListTile, 'Bench press'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Lat pulldown'), findsOneWidget);
    } finally {
      await close(tester);
    }
  });
}
