import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/measures.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A measure of your own: defined, recorded twice, listed with its latest
/// value, and a yes/no measure beside it.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);

  testWidgets('define and record your own measures', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-measures-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openMeasures(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('No measures of your own yet.'));

      await tester.tap(find.byKey(const ValueKey('new-measure')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('measure-name')),
        'Resting pulse',
      );
      await tester.tap(find.byKey(const ValueKey('measure-unit')));
      await settle();
      await tester.tap(find.text('bpm').last);
      await settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Resting pulse'));
      await settle();

      Future<void> record(String value) async {
        await tester.tap(find.byKey(const ValueKey('add-value')));
        await settle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('measure-value')),
            matching: find.byType(TextField),
          ),
          value,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await settle();
      }

      await tester.tap(find.text('Resting pulse'));
      await waitFor(tester, find.byKey(const ValueKey('add-value')));
      await settle();
      await record('58');
      await waitFor(tester, find.text('58 bpm'));
      await record('61');
      await waitFor(tester, find.text('61 bpm'));
      final stored = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {
          'measure': 'resting-pulse',
        }),
      );
      expect(stored.length, 2);

      await tester.pageBack();
      await settle();
      await waitFor(tester, find.textContaining('61 bpm'));

      // A yes/no measure.
      await tester.tap(find.byKey(const ValueKey('new-measure')));
      await settle();
      await tester.enterText(
        find.byKey(const ValueKey('measure-name')),
        'Took vitamin D',
      );
      await tester.tap(find.byKey(const ValueKey('kind-boolean')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Took vitamin D'));
      await settle();
      await tester.tap(find.text('Took vitamin D'));
      await waitFor(tester, find.byKey(const ValueKey('add-value')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('add-value')));
      await settle();
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.widgetWithText(ListTile, 'Yes'));
      final answers = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {
          'measure': 'took-vitamin-d',
        }),
      );
      expect(
        (answers.single! as Map)['observation'],
        containsPair('value', true),
      );
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
