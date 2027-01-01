import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/gym_start.dart';
import 'package:bodytmi_app/src/health_connect.dart' show stepsSource;
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/lock.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart' show foodDataset;
import 'package:bodytmi_app/src/unlock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'health_connect_test.dart' show FakeSteps;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// The saved language translates the lock screen and the app, and the
/// choice in More is kept beside the profile.
void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);
  late Directory dir;
  late String path;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bodytmi-language-');
    path = '${dir.path}/p.sqlite';
    await buildDemoProfile(path, now: clock);
  });
  tearDown(() async {
    appLanguage.value = AppLanguage.phone;
    await dir.delete(recursive: true);
  });

  testWidgets('Swedish from the lock screen on; switching back to English', (
    tester,
  ) async {
    final keys = FakeKeyStore();
    await tester.runAsync(() async {
      final p = await ProfileClient.open(path, keyStore: keys);
      await p.setLock(LockMode.passphrase, passphrase: 'correct horse');
      await p.close();
    });
    File('$path.language.json').writeAsStringSync(
      jsonEncode({'schemaVersion': 1, 'language': 'swedish'}),
    );
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await tester.pumpWidget(
      BodyTmiRoot(path: path, keyStore: keys, clock: clock),
    );
    await settle(tester);
    expect(find.text('BodyTMI är låst'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'correct horse');
    await tester.tap(find.text('Lås upp med lösenfras'));
    await settle(tester);
    await waitFor(tester, find.text('VIKTTREND'));
    expect(find.text('Onsdag 18 november'), findsOneWidget);
    expect(find.text('MATBUDGET'), findsOneWidget);
    expect(find.textContaining('kcal kvar'), findsOneWidget);
    // Material's own text follows too.
    expect(
      MaterialLocalizations.of(tester.element(find.text('VIKTTREND')))
          .cancelButtonLabel,
      'Avbryt',
    );

    await tester.tap(find.text('Per tid'));
    await settle(tester);
    expect(find.text('nu'), findsOneWidget);
    expect(find.textContaining('Frukost ·'), findsOneWidget);
    expect(find.textContaining('Sov '), findsOneWidget);

    await tester.tap(find.text('Kropp'));
    await settle(tester);
    expect(find.text('SAMMANSÄTTNING'), findsOneWidget);
    expect(find.textContaining('Kroppsfett'), findsOneWidget);
    expect(find.text('Fettfri massa'), findsOneWidget);
    expect(find.text('12 v'), findsOneWidget);

    await tester.tap(find.text('Mer'));
    await settle(tester);
    expect(find.text('Enhetsupplåsning'), findsOneWidget);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await settle(tester);
    expect(find.text('Device unlock'), findsOneWidget);
    expect(find.text('Enhetsupplåsning'), findsNothing);
    expect(
      jsonDecode(File('$path.language.json').readAsStringSync())['language'],
      'english',
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('Swedish food: the day, a dataset food, a recipe form', (
    tester,
  ) async {
    foodDataset = () async => File('../data/food/slv.json.gz').absolute.path;
    late ProfileClient profile;
    await tester.runAsync(() async => profile = await ProfileClient.open(path));
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Mat'));
      await settle(tester);
      expect(find.textContaining('FRUKOST · '), findsOneWidget);
      expect(find.text('Mina livsmedel och recept'), findsOneWidget);

      await tester.tap(find.text('Logga mat'));
      await settle(tester);
      expect(
        find.text('Sök bland dina livsmedel och i livsmedelsdatabasen'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'mjölk fett 3');
      await waitFor(tester, find.text('Mjölk fett 3% berikad'));
      // Swedish shows the database number, not the English name.
      expect(find.textContaining('Milk'), findsNothing);
      await tester.tap(find.text('Mjölk fett 3% berikad'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Mängd'), '200');
      await tester.tap(find.text('Logga'));
      await waitFor(tester, find.text('Mjölk fett 3% berikad loggat'));
      await settle(tester);
      await tester.tap(find.text('Klar'));
      await settle(tester);

      await tester.tap(find.text('Mina livsmedel och recept'));
      await settle(tester);
      expect(find.text('RECEPT'), findsOneWidget);
      await tester.tap(find.text('Lägg till'));
      await settle(tester);
      await tester.tap(find.text('Recept'));
      await settle(tester);
      expect(find.text('Nytt recept'), findsOneWidget);
      expect(find.text('Sats (valfritt)'), findsOneWidget);
      await tester.tap(find.text('Spara'));
      await settle(tester);
      expect(find.text('Ge receptet ett namn.'), findsOneWidget);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
      });
    }
  });

  testWidgets('Swedish: every More area opens without overflow at 360 px', (
    tester,
  ) async {
    late ProfileClient profile;
    stepsSource = FakeSteps();
    await tester.runAsync(() async => profile = await ProfileClient.open(path));
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Mer'));
      await settle(tester);
      for (final (tile, expected) in [
        ('Sömn', 'SENASTE 14 NÄTTERNA'),
        ('Dagbok', 'JUST NU'),
        ('Övningar', 'SENASTE PASSEN'),
        ('Mål och försök', 'Rutiner'),
        ('Kostplan', 'UNDERHÅLLSENERGI'),
        ('Assistent', 'Ställ in'),
        ('Om dig', 'KÖN'),
        ('Gym och utrustning', 'Lägg till'),
        ('Steg från Health Connect', 'STEG'),
        ('Importera CSV', 'FIL'),
      ]) {
        await tester.ensureVisible(find.text(tile));
        await tester.tap(find.text(tile));
        await settle(tester);
        expect(find.text(expected), findsWidgets, reason: tile);
        expect(tester.takeException(), isNull, reason: tile);
        await tester.tap(find.byType(BackButton));
        await settle(tester);
      }
      expect(find.text('SÄKERHETSKOPIA OCH EXPORT'), findsOneWidget);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
      });
    }
  });

  testWidgets('Swedish training: catalog names, Train tab and a workout', (
    tester,
  ) async {
    late ProfileClient profile;
    await tester.runAsync(() async {
      profile = await ProfileClient.open(path);
      // A catalog with Swedish labels (the demo's own entries differ, so
      // they are updated).
      await profile.write('catalog apply', {
        'document': jsonDecode(
          File('../examples/catalog-import-lifts.json').readAsStringSync(),
        ),
        'onChanged': 'update',
        'confirm': true,
      });
    });
    appLanguage.value = AppLanguage.swedish;
    try {
      // A narrow phone: Swedish labels are longer than English ones.
      await tester.binding.setSurfaceSize(const Size(360, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Träning'));
      await settle(tester);
      await waitFor(tester, find.text('Starta passet'));
      expect(find.text('Bänkpress'), findsWidgets);
      expect(find.text('HISTORIK'), findsOneWidget);
      // The progress card loads on its own after the tab.
      await waitFor(tester, find.text('FRAMSTEG'));
      expect(find.text('FRAMSTEG'), findsOneWidget);

      await tester.tap(find.text('Starta passet'));
      await settle(tester);
      expect(find.text('Var tränar du?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(GymStartSheet),
          matching: find.widgetWithText(FilledButton, 'Starta passet'),
        ),
      );
      await settle(tester);
      expect(find.text('BÄNKPRESS'), findsOneWidget);
      expect(find.text('11 set kvar'), findsOneWidget);
      await tester.tap(find.byTooltip('Klart som planerat').first);
      await settle(tester);
      // A set on a rep range asks how many reps it was.
      expect(tester.takeException(), isNull, reason: 'in the set sheet');
      await tester.tap(find.text('Logga set'));
      await settle(tester);
      expect(find.text('av 2:00'), findsOneWidget);
      expect(find.text('Hoppa över'), findsOneWidget);

      await tester.tap(find.text('Avsluta'));
      await settle(tester);
      expect(
        find.textContaining('planerade set är inte loggade'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Avsluta').last);
      await settle(tester);
      await settle(tester);
      expect(find.text('PROGRESSION'), findsOneWidget);
      // One logged set is not enough to judge: nothing to accept.
      expect(
        find.text('Inget att besluta: målen är kvar som de är.'),
        findsWidgets,
      );
      expect(find.text('Godkänn'), findsNothing);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
      });
    }
  });
}
