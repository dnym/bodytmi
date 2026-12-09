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
}
