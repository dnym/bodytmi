import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  test('meals follow the time of day', () {
    expect(mealFor(DateTime(2026, 1, 1, 7)), 'breakfast');
    expect(mealFor(DateTime(2026, 1, 1, 12, 30)), 'lunch');
    expect(mealFor(DateTime(2026, 1, 1, 18)), 'dinner');
    expect(mealFor(DateTime(2026, 1, 1, 23)), 'snack');
  });

  testWidgets('weigh in, quick kcal and sleep from Today', (tester) async {
    await start(tester);
    try {
      await tester.tap(find.byTooltip('Quick add'));
      await settle(tester);
      await tester.tap(find.text('Weigh in'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('Enter your weight.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '81,4');
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.textContaining('Weighed 81.4'));

      await tester.tap(find.byTooltip('Quick add'));
      await settle(tester);
      await tester.tap(find.text('Quick kcal'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Energy'), '420');
      await tester.enterText(find.widgetWithText(TextField, 'Protein'), '30');
      // The day with what is typed (nothing eaten yet, no plan).
      await waitFor(tester, find.byKey(const ValueKey('day-energy')));
      await tester.pump();
      Text shown(String key) => tester.widget<Text>(find.byKey(ValueKey(key)));
      expect(shown('day-energy').data, '420 kcal');
      expect(shown('day-protein').data, '30 g');
      expect(find.byKey(const ValueKey('this-energy')), findsNothing);
      await tester.tap(find.text('Log'));
      await waitFor(tester, find.text('Logged in the diary'));
      await settle(tester);
      expect(find.textContaining('420'), findsOneWidget); // eaten, no budget

      await tester.tap(find.byTooltip('Quick add'));
      await settle(tester);
      await tester.tap(find.text('Sleep'));
      await settle(tester);
      await tester.tap(find.text('4'));
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.text('Sleep saved'));
      await settle(tester);
      // Default 23:00 to 07:00.
      expect(find.text('8 h 00'), findsOneWidget);

      final day = await tester.runAsync(
        () => profile.call<Map<String, Object?>>('diary day', {
          'date': '2026-11-18',
        }),
      );
      final entry = ((day!['entries']! as List).single as Map)['entry'] as Map;
      expect(entry['meal'], 'breakfast');
      expect(
        (((entry['quick'] as Map)['protein'] as Map)['entered']
            as Map)['value'],
        '30',
      );
    } finally {
      await finish(tester);
    }
  });

  testWidgets('two entries at the same minute are both saved', (tester) async {
    await start(tester);
    try {
      for (final kcal in ['300', '150']) {
        await tester.tap(find.byTooltip('Quick add'));
        await settle(tester);
        await tester.tap(find.text('Quick kcal'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Energy'), kcal);
        await tester.tap(find.text('Log'));
        await waitFor(tester, find.text('Logged in the diary'));
        await settle(tester);
      }
      final day = await tester.runAsync(
        () => profile.call<Map<String, Object?>>('diary day', {
          'date': '2026-11-18',
        }),
      );
      expect(day!['entries'], hasLength(2));
    } finally {
      await finish(tester);
    }
  });

  testWidgets('own meals; choosing a meal sets its usual time', (tester) async {
    await start(tester);
    try {
      Future<void> openQuick() async {
        await tester.tap(find.byTooltip('Quick add'));
        await settle(tester);
        await tester.tap(find.text('Quick kcal'));
        await settle(tester);
      }

      await openQuick();
      expect(find.text('09:30'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit meals'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('add-meal')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('meal-name-4')),
        'Pre-breakfast',
      );
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.text('Meals saved'));
      await settle(tester);
      expect(find.widgetWithText(ChoiceChip, 'Pre-breakfast'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Lunch'));
      await waitFor(tester, find.text('12:00'));
      await tester.enterText(find.widgetWithText(TextField, 'Energy'), '500');
      await tester.tap(find.text('Log'));
      await waitFor(tester, find.text('Logged in the diary'));
      await settle(tester);

      // Give the new meal a usual time; what is logged for a meal wins.
      await tester.runAsync(() async {
        final now = await profile.call<Map<String, Object?>>('diary settings');
        await profile.write('diary set-meals', {
          'meals': [
            for (final m in now['meals']! as List)
              {
                ...m as Map<String, Object?>,
                if (m['id'] == 'pre-breakfast') 'time': '06:15',
                if (m['id'] == 'lunch') 'time': '13:00',
              },
          ],
          'expectedRevision': now['revision'],
        });
      });
      await openQuick();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pre-breakfast'));
      await waitFor(tester, find.text('06:15'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Lunch'));
      await waitFor(tester, find.text('12:00'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pre-breakfast'));
      await waitFor(tester, find.text('06:15'));
      await tester.enterText(find.widgetWithText(TextField, 'Energy'), '120');
      await tester.tap(find.text('Log'));
      await waitFor(tester, find.text('Logged in the diary'));
      await settle(tester);

      final day = await tester.runAsync(
        () => profile.call<Map<String, Object?>>('diary day', {
          'date': '2026-11-18',
        }),
      );
      final entries = [
        for (final e in day!['entries']! as List) (e as Map)['entry'] as Map,
      ];
      expect(
        {for (final e in entries) e['meal']: '${e['at']}'.substring(11, 16)},
        {'lunch': '12:00', 'pre-breakfast': '06:15'},
      );
    } finally {
      await finish(tester);
    }
  });

  testWidgets('food from the dataset is adopted and logged', (tester) async {
    await start(tester, demo: true);
    try {
      await tester.tap(find.text('Food'));
      await settle(tester);
      await tester.tap(find.text('Log food'));
      await settle(tester);
      expect(find.text('Egg'), findsOneWidget); // own foods listed first
      await tester.enterText(find.byType(TextField), 'mjölk fett 3');
      await waitFor(tester, find.text('Mjölk fett 3% berikad'));
      await tester.tap(find.text('Mjölk fett 3% berikad'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '200');
      await tester.tap(find.text('Log'));
      await waitFor(tester, find.text('Mjölk fett 3% berikad logged'));
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('Mjölk fett 3% berikad'), findsOneWidget); // diary
      final foods = await tester.runAsync(
        () => profile.call<List<Object?>>('food list'),
      );
      expect(
        foods!.cast<Map>().where((f) => f['id'] == 'slv-123'),
        hasLength(1),
      );
    } finally {
      await finish(tester);
    }
  });
  testWidgets('a dry starchy food offers its cooking water', (tester) async {
    await start(tester, demo: true);
    try {
      await tester.runAsync(
        () => profile.write('food publish', {
          'food': {
            'id': 'dry-pasta',
            'name': 'Dry pasta',
            'kind': 'base',
            'basis': '100g',
            'nutrients': {
              'energy': {'value': '352', 'unit': 'kcal'},
              'fat': {'value': '1.5', 'unit': 'g'},
              'carbohydrate': {'value': '70', 'unit': 'g'},
              'sugars': {'value': '3', 'unit': 'g'},
              'fibre': {'value': '3', 'unit': 'g'},
              'protein': {'value': '12', 'unit': 'g'},
              'salt': {'value': '0.01', 'unit': 'g'},
            },
          },
          'expectedRevision': 0,
        }),
      );
      Future<Map<String, Object?>> water() async =>
          (await tester.runAsync(
                () => profile.call<Map<String, Object?>>('water day', {
                  'date': '2026-11-18',
                }),
              ))!['food']!
              as Map<String, Object?>;
      final before = double.parse('${(await water())['milliliters'] ?? 0}');

      await tester.tap(find.text('Food'));
      await settle(tester);
      await tester.tap(find.text('Log food'));
      await settle(tester);
      // Egg is moist: no suggestion.
      await tester.tap(find.text('Egg'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '100');
      await settle(tester, rounds: 5);
      expect(find.byKey(const ValueKey('cooked-in-water')), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      await tester.tap(find.text('Dry pasta'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '100');
      await settle(tester, rounds: 5);
      // 86.51 g of solids cooked to 65 % water absorb 147 g: about 150 g.
      expect(
        find.text('Boiled in water: add about 150 g water'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('cooked-in-water')));
      await settle(tester, rounds: 3);
      await tester.tap(find.text('Log'));
      await waitFor(tester, find.text('Dry pasta logged'));
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.text('Cooking water (Dry pasta)'), findsOneWidget);
      // 13.49 g in the pasta itself and 150 g absorbed.
      final after = double.parse('${(await water())['milliliters']}');
      expect(after - before, closeTo(163.49, 0.6));
    } finally {
      await finish(tester);
    }
  });
  testWidgets('the amount shows its nutrients and fills a target', (
    tester,
  ) async {
    await start(tester, demo: true);
    try {
      final day = await tester.runAsync(
        () => profile.call<Map<String, Object?>>('diary day', {
          'date': '2026-11-18',
        }),
      );
      double of(List<String> path) =>
          double.parse('${path.fold<Object?>(day, (m, k) => (m as Map?)?[k])}');
      final eaten = of(['totals', 'nutrients', 'protein', 'value']);
      final target = of(['budget', 'goals', 'protein', 'target', 'value']);

      await tester.tap(find.text('Food'));
      await settle(tester);
      await tester.tap(find.text('Log food'));
      await settle(tester);
      await tester.tap(find.text('Egg'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '200');
      await settle(tester, rounds: 5);
      Text text(String key) => tester.widget<Text>(find.byKey(ValueKey(key)));
      expect(text('this-energy').data, '270 kcal');
      expect(text('this-protein').data, '25 g');
      expect(
        text('day-protein').data,
        '${(eaten + 25).toStringAsFixed(0)} / ${target.toStringAsFixed(0)} g',
      );

      // The amount of egg (12.5 g protein per 100 g) that reaches the target.
      final need = ((target - eaten) / 0.125).ceil();
      await tester.tap(find.byKey(const ValueKey('fill-protein')));
      await settle(tester, rounds: 5);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Amount'))
            .controller!
            .text,
        '$need',
      );
    } finally {
      await finish(tester);
    }
  });
}

Future<void> settle(WidgetTester tester, {int rounds = 40}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Pumps until [finder] matches, failing after about ten seconds.
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}
