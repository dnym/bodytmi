import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// Cup buttons on Today log water drinks; a long press removes the last
/// one; the user's own cups replace the defaults.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);

  testWidgets('log, undo and edit cups', (tester) async {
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

    Future<Map> day() => pumped(
      tester,
      profile.call<Map<String, Object?>>('water day', {'date': '2026-11-18'}),
    );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-water-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await waitFor(tester, find.text('No water logged yet'));

      await tester.tap(find.byKey(const ValueKey('cup-Glass')));
      await waitFor(tester, find.text('250 ml'));
      await tester.tap(find.byKey(const ValueKey('cup-Bottle')));
      await waitFor(tester, find.text('750 ml'));
      expect(find.text('2 drinks'), findsOneWidget);
      expect(await day(), containsPair('totalMilliliters', '750'));
      // The demo profile is male: the target is 2.5 l of total water.
      expect(find.textContaining('2.5 l'), findsWidgets);

      // A long press undoes the last drink only.
      await tester.longPress(find.byKey(const ValueKey('cup-Glass')));
      await waitFor(tester, find.text('250 ml'));
      expect(await day(), containsPair('totalMilliliters', '250'));

      // Own cups.
      await tester.tap(find.byKey(const ValueKey('edit-cups')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('add-cup')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('cup-name-2')), 'Mug');
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('cup-ml-2')),
          matching: find.byType(TextField),
        ),
        '330',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.byKey(const ValueKey('cup-Mug')));
      await tester.tap(find.byKey(const ValueKey('cup-Mug')));
      await waitFor(tester, find.text('580 ml'));
      // Over a litre the total reads in litres.
      await tester.tap(find.byKey(const ValueKey('cup-Bottle')));
      await waitFor(tester, find.text('1.08 l'));
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('hot day, sauna and the opt-in rule of thumb', (tester) async {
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

    Future<Map> day() => pumped(
      tester,
      profile.call<Map<String, Object?>>('water day', {'date': '2026-11-18'}),
    );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-heat-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await waitFor(tester, find.byKey(const ValueKey('extra-hot')));

      // Tagging asks for your own amount; nothing is suggested at first.
      await tester.tap(find.byKey(const ValueKey('extra-hot')));
      await settle();
      final field = find.descendant(
        of: find.byKey(const ValueKey('extra-ml')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, '');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      expect(find.text('Enter 1–5000 ml.'), findsOneWidget);
      await tester.enterText(field, '500');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Hot day +500 ml'));
      expect(await day(), containsPair('targetMilliliters', 3000));

      await tester.tap(find.byKey(const ValueKey('extra-sauna')));
      await settle();
      await tester.enterText(field, '400');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Sauna +400 ml'));
      expect(await day(), containsPair('targetMilliliters', 3400));

      // Tapping a set tag removes it, keeping the other.
      await tester.tap(find.byKey(const ValueKey('extra-hot')));
      await waitFor(tester, find.text('Hot day'));
      expect(await day(), containsPair('targetMilliliters', 2900));
      // The amount is offered again next time.
      await settle();
      await tester.tap(find.byKey(const ValueKey('extra-hot')));
      await settle();
      expect(tester.widget<TextField>(field).controller!.text, '500');
      await tester.tap(find.text('Cancel'));
      await settle();

      // The rule of thumb is off until switched on.
      expect((await day())['exerciseRule'], isNull);
      await tester.tap(find.byKey(const ValueKey('edit-cups')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('galpin-rule')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle();
      final rule = (await day())['exerciseRule'] as Map?;
      expect(rule, containsPair('rule', 'galpin'));
      // Shown only for a day with a finished workout.
      await settle();
      expect(
        find.byKey(const ValueKey('exercise-rule')),
        rule!['exerciseMinutes'] == 0 ? findsNothing : findsWidgets,
      );
      expect((await day())['targetMilliliters'], 2900);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
