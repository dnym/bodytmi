import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart';
import 'package:bodytmi_app/src/sleep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<(Directory, ProfileClient)> open(WidgetTester tester) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-bars-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    return (dir, profile);
  }

  testWidgets('screens and sheets stay above a three-button navigation bar', (
    tester,
  ) async {
    // A phone-sized window drawn edge to edge behind a 48 dp button bar.
    tester.view.devicePixelRatio = 2.75;
    tester.view.physicalSize = const Size(411 * 2.75, 870 * 2.75);
    tester.view.padding = const FakeViewPadding(bottom: 48 * 2.75);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48 * 2.75);
    addTearDown(tester.view.reset);
    final (dir, profile) = await open(tester);
    try {
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      const barTop = 870.0 - 48;
      expect(
        tester.getRect(find.byType(NavigationBar)).bottom,
        lessThanOrEqualTo(barTop),
      );
      // A bottom sheet's action button is not under the bar.
      await tester.tap(find.byTooltip('Quick add'));
      await settle(tester);
      await tester.tap(find.text('Weigh in').first);
      await settle(tester);
      final save = find.descendant(
        of: find.byType(EntrySheet),
        matching: find.byType(FilledButton),
      );
      expect(tester.getRect(save.last).bottom, lessThanOrEqualTo(barTop));
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('Today section titles open their areas', (tester) async {
    final (dir, profile) = await open(tester);
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      NavigationBar bar() => tester.widget(find.byType(NavigationBar));
      await waitFor(tester, find.text('BODY MASS TREND'));
      await tester.tap(find.text('BODY MASS TREND'));
      await settle(tester);
      expect(bar().selectedIndex, 3);
      await tester.tap(find.byIcon(Icons.wb_sunny_outlined));
      await settle(tester);
      await tester.tap(find.text('FOOD BUDGET'));
      await settle(tester);
      expect(bar().selectedIndex, 2);
      await tester.tap(find.byIcon(Icons.wb_sunny_outlined));
      await settle(tester);
      await tester.tap(find.text('NEXT WORKOUT'));
      await settle(tester);
      expect(bar().selectedIndex, 1);
      await tester.tap(find.byIcon(Icons.wb_sunny_outlined));
      await settle(tester);
      await tester.tap(find.text('LAST NIGHT'));
      await waitFor(tester, find.byType(SleepScreen));
      await settle(tester);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('Today timeline rows open their areas', (tester) async {
    final (dir, profile) = await open(tester);
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      NavigationBar bar() => tester.widget(find.byType(NavigationBar));
      Future<void> byTime() async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Today'),
          ),
        );
        await settle(tester);
        await tester.tap(find.text('By time'));
        await settle(tester);
      }

      await waitFor(tester, find.text('By time'));
      await byTime();
      await tester.tap(find.textContaining('Breakfast ·'));
      await settle(tester);
      expect(bar().selectedIndex, 2);
      await byTime();
      await tester.tap(find.textContaining('Upper A ·'));
      await settle(tester);
      expect(bar().selectedIndex, 1);
      await byTime();
      await tester.tap(find.text('Last caffeine before 13:00'));
      await waitFor(tester, find.text('Goals & trials'));
      await settle(tester);
      Navigator.of(tester.element(find.text('Goals & trials').last)).pop();
      await settle(tester);
      await tester.tap(find.textContaining('Slept'));
      await waitFor(tester, find.byType(SleepScreen));
      await settle(tester);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('Body: period inside the mass card; steps open their screen', (
    tester,
  ) async {
    final (dir, profile) = await open(tester);
    try {
      await tester.binding.setSurfaceSize(const Size(420, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      await tester.tap(find.text('Body'));
      await waitFor(tester, find.text('MASS'));
      // The period buttons sit inside the Mass card.
      expect(
        find.descendant(
          of: find.ancestor(of: find.text('MASS'), matching: find.byType(Card)),
          matching: find.text('1 yr'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('STEPS · LAST 7 DAYS'));
      await waitFor(tester, find.text('PER DAY'));
      await settle(tester);
      expect(find.text('RECENT DAYS'), findsOneWidget);
      await tester.tap(find.text('12 wk'));
      await waitFor(tester, find.text('DAILY AVERAGE PER WEEK'));
      await settle(tester);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
