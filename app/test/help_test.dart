import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/health_connect.dart' show stepsSource;
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'health_connect_test.dart' show FakeSteps;

/// Help sheets explain the setup order and link to the next screen.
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
    dir = await Directory.systemTemp.createTemp('bodytmi-help-');
    path = '${dir.path}/p.sqlite';
    await buildDemoProfile(path, now: clock);
  });
  tearDown(() async {
    appLanguage.value = AppLanguage.phone;
    await dir.delete(recursive: true);
  });

  testWidgets('training guide: order, optional gyms and links', (tester) async {
    late ProfileClient profile;
    await tester.runAsync(() async => profile = await ProfileClient.open(path));
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Train').last);
      await settle(tester);
      await tester.tap(find.byTooltip('Help'));
      await settle(tester);
      expect(find.text('Setting up training'), findsOneWidget);
      expect(find.text('Add a gym and its equipment'), findsOneWidget);
      expect(find.text('optional'), findsOneWidget);
      expect(find.text('you are here'), findsNothing);
      // Gyms first: its link opens Gyms & equipment.
      await tester.tap(find.text('Go there').first);
      await settle(tester);
      expect(find.text('Gyms & equipment'), findsOneWidget);

      // There the gyms step is marked and has no link; the next one does.
      await tester.tap(find.byTooltip('Help'));
      await settle(tester);
      expect(find.text('you are here'), findsOneWidget);
      expect(find.text('Go there'), findsNWidgets(2));
      await tester.tap(find.text('Go there').first);
      await settle(tester);
      expect(find.text('Start a program'), findsOneWidget);

      // On Start a program both program steps are done here: no links.
      await tester.tap(find.byTooltip('Help').last);
      await settle(tester);
      expect(find.text('you are here'), findsOneWidget);
      expect(find.text('Go there'), findsOneWidget); // the gyms step
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
      });
    }
  });

  testWidgets('Swedish guides open without overflow at 360 px', (tester) async {
    late ProfileClient profile;
    stepsSource = FakeSteps();
    await tester.runAsync(() async => profile = await ProfileClient.open(path));
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2800));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Träning').last);
      await settle(tester);
      await tester.tap(find.byTooltip('Hjälp'));
      await settle(tester);
      expect(find.text('Komma igång med träning'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(180, 20));
      await settle(tester);
      await tester.tap(find.text('Mer').last);
      await settle(tester);
      for (final (tile, title) in [
        ('Kostplan', 'Komma igång med en kostplan'),
        ('Mål och försök', 'Mål, rutiner, försök och uppföljningar'),
        ('Gym och utrustning', 'Komma igång med träning'),
        ('Importera CSV', 'Importera en CSV-fil'),
      ]) {
        await tester.ensureVisible(find.text(tile));
        await tester.pump(); // More scrolls at this size.
        await tester.tap(find.text(tile));
        await settle(tester);
        await tester.tap(find.byTooltip('Hjälp'));
        await settle(tester);
        expect(find.text(title), findsOneWidget, reason: tile);
        expect(tester.takeException(), isNull, reason: tile);
        await tester.tapAt(const Offset(180, 20));
        await settle(tester);
        await tester.tap(find.byType(BackButton));
        await settle(tester);
      }
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
      });
    }
  });
}
