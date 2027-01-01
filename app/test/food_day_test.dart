import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/backup.dart';
import 'package:bodytmi_app/src/food.dart';
import 'package:bodytmi_app/src/format.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_test.dart' show FakeTransfer;
import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<(Directory, ProfileClient)> open(
    WidgetTester tester, {
    bool demo = true,
  }) async {
    foodDataset = () async => File('../data/food/slv.json.gz').absolute.path;
    copiedMeal.value = null;
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-foodday-');
      if (demo) await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    await tester.binding.setSurfaceSize(const Size(480, 2600));
    await tester.pumpWidget(const SizedBox()); // a fresh app, no old routes
    await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
    await settle(tester);
    return (dir, profile);
  }

  Future<void> close(
    WidgetTester tester,
    Directory dir,
    ProfileClient profile,
  ) async {
    await settle(tester);
    await pumped(tester, profile.close());
    await tester.runAsync(() => dir.delete(recursive: true));
  }

  Future<List<Map<String, Object?>>> entries(
    WidgetTester tester,
    ProfileClient profile,
    String date,
  ) async => [
    for (final e
        in ((await pumped(
                  tester,
                  profile.call<Map<String, Object?>>('diary day', {
                    'date': date,
                  }),
                ))['entries']!
                as List)
            .cast<Map<String, Object?>>())
      e['entry']! as Map<String, Object?>,
  ];

  testWidgets('swipe right and left to change the day', (tester) async {
    final (dir, profile) = await open(tester);
    try {
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.byTooltip('Previous day'));
      await settle(tester);
      final body = find.byType(ListView).first;
      await tester.fling(body, const Offset(300, 0), 1000);
      await settle(tester);
      expect(find.text('Tuesday 17 November'), findsOneWidget);
      await tester.fling(body, const Offset(300, 0), 1000);
      await settle(tester);
      expect(find.text('Monday 16 November'), findsOneWidget);
      await tester.fling(body, const Offset(-300, 0), 1000);
      await settle(tester);
      expect(find.text('Tuesday 17 November'), findsOneWidget);
      await tester.fling(body, const Offset(-300, 0), 1000);
      await settle(tester);
      // Today; swiping on never goes past it.
      await tester.fling(body, const Offset(-300, 0), 1000);
      await settle(tester);
      expect(find.text('Tuesday 17 November'), findsNothing);
      expect(find.byTooltip('Next day'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right),
            )
            .onPressed,
        isNull,
      );
    } finally {
      await close(tester, dir, profile);
    }
  });

  testWidgets('add food to the day shown; copy and paste a meal', (
    tester,
  ) async {
    final (dir, profile) = await open(tester);
    try {
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.byTooltip('Previous day'));
      await tester.tap(find.byTooltip('Previous day'));
      await settle(tester);
      expect(find.text('Tuesday 17 November'), findsOneWidget);

      // Log food goes to the day shown.
      await tester.tap(find.text('Log food'));
      await waitFor(tester, find.text('Log food · Tuesday 17 November'));
      await tester.enterText(find.byType(TextField).first, 'cottage');
      await waitFor(tester, find.text('Cottage cheese 1.5%'));
      await tester.tap(find.text('Cottage cheese 1.5%'));
      await waitFor(tester, find.widgetWithText(TextField, 'Amount'));
      await settle(tester);
      expect(find.text('Tuesday 17 November'), findsOneWidget); // Day row
      await tester.enterText(find.widgetWithText(TextField, 'Amount'), '200');
      await tester.tap(find.text('Snack').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Log'));
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);
      final yesterday = await entries(tester, profile, '2026-11-17');
      expect(yesterday.where((e) => e['meal'] == 'snack'), hasLength(1));

      // Jump back to today, copy breakfast, paste it into yesterday's lunch.
      await tester.tap(find.widgetWithText(TextButton, 'Today'));
      await settle(tester);
      await tester.tap(find.byTooltip('Copy or paste breakfast'));
      await settle(tester);
      await tester.tap(find.text('Copy Breakfast'));
      await settle(tester);
      expect(find.text('Copied: Breakfast, 18 Nov (2 items)'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous day'));
      await settle(tester);
      await tester.tap(find.text('Copied: Breakfast, 18 Nov (2 items)'));
      await settle(tester);
      await tester.tap(find.text('Lunch').last);
      await tester.tap(find.widgetWithText(FilledButton, 'Paste'));
      await waitFor(tester, find.text('Pasted 2 items into Lunch.'));
      final pasted = await entries(tester, profile, '2026-11-17');
      expect(
        [
          for (final e in pasted)
            if (e['meal'] == 'lunch') at(e, ['food', 'id']),
        ],
        ['cottage-cheese', 'egg'],
      );
    } finally {
      await close(tester, dir, profile);
    }
  });

  testWidgets('recipes from the database, in slices; share and import', (
    tester,
  ) async {
    final transfer = FakeTransfer();
    fileTransfer = transfer;
    final (dir, profile) = await open(tester, demo: false);
    Finder field(String label) => find.widgetWithText(TextField, label);
    try {
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.text('My foods & recipes'));
      await tester.tap(find.text('My foods & recipes'));
      await waitFor(tester, find.text('Add'));
      await settle(tester);

      // A bread slice: a database food, 39 g, with a "Slice" portion.
      await tester.tap(find.text('Add'));
      await settle(tester);
      await tester.tap(find.text('Recipe'));
      await waitFor(tester, find.text('New recipe'));
      await settle(tester);
      await tester.enterText(field('Name'), 'Bread');
      await tester.tap(find.text('Add ingredient'));
      await waitFor(
        tester,
        find.text('Search your foods and the food database'),
      );
      await settle(tester);
      await tester.enterText(
        field('Search your foods and the food database'),
        'vetebröd osötat',
      );
      await waitFor(tester, find.text('Vetebröd osötat'));
      await tester.tap(find.text('Vetebröd osötat'));
      await waitFor(tester, field('Amount'));
      await settle(tester);
      await tester.enterText(field('Amount'), '390');
      await tester.tap(find.text('Add portion'));
      await settle(tester);
      await tester.enterText(field('Name').last, 'Slice');
      await tester.enterText(field('Weight'), '39');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Bread saved'));
      await settle(tester);

      // Breakfast bread: two slices of it.
      await tester.tap(find.text('Add'));
      await settle(tester);
      await tester.tap(find.text('Recipe'));
      await waitFor(tester, find.text('New recipe'));
      await settle(tester);
      await tester.enterText(field('Name'), 'Breakfast bread');
      await tester.tap(find.text('Add ingredient'));
      await waitFor(tester, find.text('your recipe'));
      await settle(tester);
      await tester.tap(find.text('Bread').last);
      await waitFor(tester, find.text('Slice'));
      await tester.tap(find.text('Slice'));
      await settle(tester);
      await tester.enterText(field('Count'), '2');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Breakfast bread saved'));
      await settle(tester);
      final shown = await pumped(
        tester,
        profile.call<Map<String, Object?>>('food show', {
          'foodId': 'breakfast-bread',
        }),
      );
      expect(at(shown, ['food', 'components', 0, 'amount']), {
        'portion': 'slice',
        'count': '2',
      });
      // Two 39 g slices of a 390 g batch: a fifth of it.
      final bread = await pumped(
        tester,
        profile.call<Map<String, Object?>>('food show', {'foodId': 'bread'}),
      );
      expect(
        double.parse('${at(shown, ['whole', 'nutrients', 'energy', 'value'])}'),
        closeTo(
          double.parse(
                '${at(bread, ['whole', 'nutrients', 'energy', 'value'])}',
              ) /
              5,
          0.01,
        ),
      );

      // Share it, then import the file into another profile.
      await tester.tap(find.text('Breakfast bread'));
      await waitFor(tester, find.byTooltip('Share recipe'));
      await settle(tester);
      await tester.tap(find.byTooltip('Share recipe'));
      await settle(tester);
      expect(transfer.sharedName, 'breakfast-bread.bodytmi-food.json');
      await tester.tap(find.byTooltip('Save recipe as a file'));
      await waitFor(tester, find.textContaining('Saved. The receiver'));
      expect(transfer.savedName, 'breakfast-bread.bodytmi-food.json');
      final document = jsonDecode(utf8.decode(transfer.saved!)) as Map;
      expect(
        [for (final f in (document['foods'] as List).cast<Map>()) f['name']],
        ['Vetebröd osötat', 'Bread', 'Breakfast bread'],
      );
      await close(tester, dir, profile);

      final (dir2, profile2) = await open(tester, demo: false);
      try {
        await tester.tap(find.text('Food'));
        await waitFor(tester, find.text('My foods & recipes'));
        await tester.tap(find.text('My foods & recipes'));
        await waitFor(tester, find.byTooltip('Import a shared recipe'));
        await settle(tester);
        await settle(tester);
        await tester.tap(find.byTooltip('Import a shared recipe'));
        await waitFor(
          tester,
          find.text('New: Vetebröd osötat, Bread, Breakfast bread'),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Import'));
        await waitFor(tester, find.text('Imported into My foods & recipes.'));
        await settle(tester);
        expect(find.text('Breakfast bread'), findsOneWidget);
      } finally {
        await close(tester, dir2, profile2);
      }
    } finally {
      fileTransfer = const SystemFileTransfer();
    }
  });
}
