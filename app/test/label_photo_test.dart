import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart';
import 'package:bodytmi_app/src/label_photo.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/quick_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// OCR of a label: the name column and the value column as separate
/// blocks, as ML Kit often returns a table.
List<Map<String, Object?>> _ocr(List<(String, String)> rows) => [
  {
    'text': 'Näringsvärde per 100 g',
    'box': [10, 60, 300, 80],
  },
  for (final (i, (name, _)) in rows.indexed)
    {
      'text': name,
      'box': [10, 100 + i * 30, 140, 118 + i * 30],
    },
  for (final (i, (_, value)) in rows.indexed)
    {
      'text': value,
      'box': [300, 101 + i * 30, 430, 119 + i * 30],
    },
];

void main() {
  testWidgets('a food from a label photo, checked before saving', (
    tester,
  ) async {
    foodDataset = () async => File('../data/food/slv.json.gz').absolute.path;
    var ocr = _ocr([
      ('Energi', '1550 kJ / 370 kcal'),
      ('Fett', '7,0 g'),
      ('varav mättat fett', '1,2 g'),
      ('Kolhydrat', '59 g'),
      ('varav sockerarter', '1,0 g'),
      ('Fiber', '10 g'),
      ('Protein', '13 g'),
      ('Salt', '<0,01 g'),
    ]);
    readLabelPhoto = (_) async => ocr;
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-label-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Finder field(String label) => find.widgetWithText(TextField, label);
    String text(String label) =>
        tester.widget<TextField>(field(label)).controller!.text;
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await settle();
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.text('My foods & recipes'));
      await tester.tap(find.text('My foods & recipes'));
      await waitFor(tester, find.text('Add'));
      await settle();
      await tester.tap(find.text('Add'));
      await settle();
      await tester.tap(find.text('Food from a label photo'));
      await waitFor(tester, find.text('READ FROM A PHOTO'));
      await settle();
      expect(find.textContaining('the numbers fit together'), findsOneWidget);
      expect(text('Energy'), '370');
      expect(text('of which saturated'), '1.2');
      expect(text('Salt'), '0.01');
      await tester.enterText(field('Name'), 'Oat flakes');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Oat flakes saved'));
      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('food show', {
          'foodId': 'oat-flakes',
        }),
      );
      expect(at(saved, ['food', 'source']), {'kind': 'label'});
      expect(at(saved, ['food', 'valueTypes']), {'salt': '<'});
      expect(
        at(saved, ['food', 'nutrients', 'sugars', 'entered', 'value']),
        '1',
      );

      // A misread comma (70 g fat) and kJ only: flagged, kJ kept as kJ.
      ocr = _ocr([
        ('Energi', '1550 kJ'),
        ('Fett', '70 g'),
        ('Kolhydrat', '59 g'),
        ('Protein', '13 g'),
      ]);
      await settle();
      await tester.tap(find.text('Add'));
      await settle();
      await tester.tap(find.text('Food from a label photo'));
      await waitFor(tester, find.text('READ FROM A PHOTO'));
      await settle();
      expect(
        find.textContaining('a digit was probably misread'),
        findsOneWidget,
      );
      expect(find.textContaining('the label says 370.5 kcal'), findsOneWidget);
      expect(text('Energy'), '1550');
      expect(find.text('kJ'), findsOneWidget);
      expect(
        find.textContaining('Not found: saturated fat, sugars'),
        findsOneWidget,
      );
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('editing a database food keeps nutrients the form hides', (
    tester,
  ) async {
    foodDataset = () async => File('../data/food/slv.json.gz').absolute.path;
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-keep-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      final adopted = await pumped(
        tester,
        profile.write<Map<String, Object?>>('food adopt', {
          'dataset': await foodDataset(),
          'number': 1601,
        }),
      );
      final before = (at(adopted, ['food', 'nutrients'])! as Map).keys.toSet();
      expect(before.length, greaterThan(20));
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await settle();
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.text('My foods & recipes'));
      await tester.tap(find.text('My foods & recipes'));
      await waitFor(tester, find.text('Vetebröd osötat'));
      await settle();
      await tester.tap(find.text('Vetebröd osötat'));
      await waitFor(tester, find.text('Add portion'));
      await settle();
      await tester.tap(find.text('Add portion'));
      await settle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Name').last,
        'Slice',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount').last,
        '39',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Vetebröd osötat saved'));
      final after = await pumped(
        tester,
        profile.call<Map<String, Object?>>('food show', {'foodId': 'slv-1601'}),
      );
      expect(after['revision'], 2);
      expect((at(after, ['food', 'nutrients'])! as Map).keys.toSet(), before);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
