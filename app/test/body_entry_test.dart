import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// The Body tab's + logs weight, scale body fat and tape measurements at
/// once; the body-fat card charts the scale's readings with their trend.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);

  testWidgets('log weight, body fat and waist together; body-fat trend', (
    tester,
  ) async {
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

    Future<List<Map>> observations(String measure) async => [
      for (final r in await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {'measure': measure}),
      ))
        (r! as Map)['observation'] as Map,
    ];

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-body-entry-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      // An earlier scale reading, so two days make a chart.
      await profile.write('observation record', {
        'observation': {
          'id': 'bf-earlier',
          'measure': 'body-fat',
          'observedAt': '2026-11-10T07:00:00+01:00',
          'value': {'value': '22.5', 'unit': 'percent'},
          'attributes': {'method': 'bio-impedance'},
        },
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      await tester.tap(find.text('Body').last);
      await settle();
      final before = (await observations('body-mass')).length;

      await tester.tap(find.byTooltip('Log body'));
      await settle();
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '82.4');
      await tester.enterText(
        find.widgetWithText(TextField, 'Body fat (scale)'),
        '21.5',
      );
      await tester.tap(find.text('Measurements'));
      await settle();
      await tester.enterText(find.widgetWithText(TextField, 'Waist'), '88');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Saved: Weight, Body fat, Waist'));
      await settle();

      expect((await observations('body-mass')).length, before + 1);
      final fat = (await observations('body-fat'))
          .singleWhere((o) => '${o['id']}'.startsWith('body-fat-2026'));
      expect(fat['value'], containsPair('value', '21.5'));
      expect(fat['attributes'], {'method': 'bio-impedance'});
      final waist = (await observations('circumference'))
          .singleWhere((o) => '${o['id']}'.startsWith('circumference-waist-'));
      expect(waist['attributes'], {'site': 'waist'});
      expect(waist['value'], containsPair('value', '88'));

      // Body fat card: the scale's series, trend and chart.
      expect(find.text('BODY FAT'), findsOneWidget);
      expect(find.text('BIA scale'), findsWidgets);
      expect(
        find.text('2 days with readings', findRichText: true),
        findsNothing,
      ); // shown inside a longer line
      expect(find.textContaining('2 days with readings'), findsOneWidget);

      // Nothing filled in: nothing saved, a message instead.
      await tester.tap(find.byTooltip('Log body'));
      await settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle();
      expect(find.text('Fill in at least one value.'), findsOneWidget);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('Swedish body log fits at 360 px', (tester) async {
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

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-body-entry-sv-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      await tester.tap(find.text('Kropp').last);
      await settle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Logga kropp'));
      await settle();
      await tester.tap(find.text('Mått'));
      await settle();
      await tester.tap(find.text('Lägg till mått'));
      await settle();
      expect(find.text('Överarm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
      appLanguage.value = AppLanguage.phone;
    }
  });
}
