import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'quick_entry_test.dart' show settle, waitFor;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);
  late Directory dir;
  late ProfileClient profile;

  setUp(() {
    // The repository copy; the app copies its bundled asset instead.
    foodDataset = () async => File('../data/food/slv.json.gz').absolute.path;
  });

  Future<void> start(WidgetTester tester, {bool demo = false}) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-quick-');
      if (demo) await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open('${dir.path}/p.sqlite');
    });
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) => tester.runAsync(() async {
    await profile.close();
    await dir.delete(recursive: true);
  });

  testWidgets('usual foods log with one tap, and come off again', (
    tester,
  ) async {
    await start(tester, demo: true);
    try {
      Future<List<Map<dynamic, dynamic>>> breakfast() async {
        final day = await tester.runAsync(
          () => profile.call<Map<String, Object?>>('diary day', {
            'date': '2026-11-19',
          }),
        );
        return [
          for (final e in day!['entries']! as List) (e as Map)['entry'] as Map,
        ];
      }

      await tester.runAsync(
        () => profile.write('diary add', {
          'entry': {
            'id': 'lunch-before',
            'at': '2026-11-18T12:05:00+01:00',
            'meal': 'lunch',
            'food': {'id': 'chicken-breast'},
            'amount': {'value': '150', 'unit': 'g'},
          },
        }),
      );
      // The day after the demo's breakfast of cottage cheese and egg.
      await tester.pumpWidget(
        BodyTmiApp(profile: profile, clock: DateTime(2026, 11, 19, 7, 30)),
      );
      await tester.tap(find.text('Food'));
      await settle(tester);
      await tester.tap(find.text('Log food'));
      await settle(tester);
      expect(find.text('Usual for breakfast'), findsOneWidget);
      expect(find.text('110 g · 149 kcal'), findsOneWidget);
      expect(find.text('Breakfast: nothing logged yet'), findsOneWidget);

      // One tap logs the usual amount; the same button takes it back.
      await tester.tap(find.byTooltip('Log Egg, 110 g'));
      await waitFor(tester, find.text('Breakfast: 1 item · 149 kcal'));
      await settle(tester);
      final egg = (await breakfast()).single;
      expect((egg['food'] as Map)['id'], 'egg');
      expect(egg['meal'], 'breakfast');
      await tester.tap(find.byTooltip('Remove Egg again'));
      await waitFor(tester, find.text('Breakfast: nothing logged yet'));
      await settle(tester);
      expect(await breakfast(), isEmpty);

      // The whole meal as last time, and one of it removed below.
      await tester.tap(find.text('Breakfast like 18 Nov'));
      await waitFor(tester, find.text('Breakfast: 2 items · 339 kcal'));
      await settle(tester);
      await tester.tap(find.text('Undo'));
      await waitFor(tester, find.text('Breakfast: nothing logged yet'));
      await settle(tester);
      await tester.tap(find.text('Breakfast like 18 Nov'));
      await waitFor(tester, find.text('Breakfast: 2 items · 339 kcal'));
      await settle(tester);
      expect(find.text('Breakfast like 18 Nov'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('meal-so-far')));
      await settle(tester, rounds: 5);
      await tester.tap(find.byTooltip('Remove').last);
      await waitFor(tester, find.text('Breakfast: 1 item · 190 kcal'));
      await settle(tester);
      expect(await breakfast(), hasLength(1));
      await tester.tap(find.text('Undo'));
      await waitFor(tester, find.text('Breakfast: 2 items · 339 kcal'));
      await settle(tester);

      // Another meal has its own suggestions; the sheet starts with the
      // usual amount.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Lunch'));
      await waitFor(tester, find.text('Usual for lunch'));
      await settle(tester);
      await tester.tap(find.text('Chicken breast, grilled'));
      await settle(tester);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Amount'))
            .controller!
            .text,
        '150',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Log'));
      await waitFor(tester, find.text('Chicken breast, grilled logged'));
      await settle(tester);
      expect(
        (await breakfast()).where((e) => e['meal'] == 'lunch'),
        hasLength(1),
      );
    } finally {
      await finish(tester);
    }
  });

  testWidgets('a portion is added before a database food is logged', (
    tester,
  ) async {
    await start(tester, demo: true);
    await tester.binding.setSurfaceSize(const Size(360, 1200));
    try {
      await tester.tap(find.text('Food'));
      await settle(tester);
      await tester.tap(find.text('Log food'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'mjölk fett 3');
      await waitFor(tester, find.text('Mjölk fett 3% berikad'));
      await tester.tap(find.text('Mjölk fett 3% berikad'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('new-portion')));
      await settle(tester, rounds: 10);
      await tester.tap(find.widgetWithText(ActionChip, 'dl'));
      await tester.enterText(find.byKey(const ValueKey('portion-value')), '35');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.widgetWithText(ChoiceChip, 'dl'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Portions'), '2');
      await settle(tester, rounds: 5);
      expect(find.byKey(const ValueKey('this-energy')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Log'));
      await waitFor(tester, find.text('Mjölk fett 3% berikad logged'));
      await settle(tester);

      // Found again it is offered once, as the person's own.
      await tester.enterText(find.byType(TextField), 'mjölk fett 3');
      await waitFor(tester, find.text('Mjölk fett 3% berikad'));
      await settle(tester);
      expect(find.text('Mjölk fett 3% berikad'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('2 × dl'), findsOneWidget);
    } finally {
      await finish(tester);
    }
  });
}
