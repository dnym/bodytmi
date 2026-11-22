import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/csv_import.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A Google Sheets download in a Swedish locale.
const _sheet =
    'Datum,Vikt,Fett\r\n'
    '2026-11-15,"84,6","22,4 %"\r\n'
    '2026-11-16,"84,3",\r\n'
    '2026-11-17,"84,1","22,1 %"\r\n'
    '2026-11-18,abc,"21,9 %"\r\n';

void main() {
  testWidgets('map columns, preview, import, save and reuse a mapping', (
    tester,
  ) async {
    pickCsvFile = () async =>
        (name: 'Vikt.csv', bytes: Uint8List.fromList(utf8.encode(_sheet)));
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-csv-app-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await tester.binding.setSurfaceSize(const Size(480, 4000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openCsvImport(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Choose CSV file'));
      await tester.tap(find.text('Choose CSV file'));
      await waitFor(tester, find.text('Vikt.csv'));
      await waitFor(tester, find.byKey(const ValueKey('Fett/ignore')));
      // Datum and Vikt (an alias of body mass) are recognised; the decimal
      // comma is detected from the cells.
      expect(find.byKey(const ValueKey('Datum/date')), findsOneWidget);
      expect(find.byKey(const ValueKey('Vikt/m:body-mass')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('Fett/ignore')));
      await settle();
      await tester.tap(find.text('Body fat').last);
      await settle();
      // Body mass needs a time of day and zone; the profile has no zone.
      await tester.enterText(
        find.widgetWithText(TextField, 'Time zone'),
        'Europe/Stockholm',
      );
      await tester.tap(find.text('Preview'));
      await waitFor(tester, find.textContaining('3 rows to import'));
      expect(find.textContaining('1 with errors'), findsOneWidget);
      expect(find.textContaining('5 new'), findsOneWidget);
      expect(find.text('Row 5: Vikt: "abc" is not a number.'), findsOneWidget);
      // Errors block the import until they are explicitly skipped.
      FilledButton importButton() =>
          tester.widget(find.widgetWithText(FilledButton, 'Import'));
      expect(importButton().onPressed, isNull);
      await tester.tap(find.text('Skip rows with errors'));
      await settle();
      await tester.tap(find.text('Import'));
      await waitFor(tester, find.textContaining('Imported 5 new'));

      final mass = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {
          'measure': 'body-mass',
        }),
      );
      expect(
        [
          for (final r in mass)
            ((r! as Map)['observation'] as Map)['observedAt'],
        ],
        [
          '2026-11-15T07:00:00+01:00',
          '2026-11-16T07:00:00+01:00',
          '2026-11-17T07:00:00+01:00',
        ],
      );

      await tester.tap(find.text('Save mapping'));
      await waitFor(tester, find.text('Saved mapping Vikt.'));
      final saved = await pumped(
        tester,
        profile.call<List<Object?>>('csv mappings'),
      );
      expect((saved.single! as Map)['namespace'], 'vikt');

      // A fresh screen with the saved mapping: the same file is already there.
      Navigator.of(tester.element(find.byType(CsvImportScreen))).pop();
      await settle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(CsvImportScreen), findsNothing);
      openCsvImport(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Choose CSV file'));
      await waitFor(tester, find.text('Saved mapping'));
      await tester.tap(find.text('Choose CSV file'));
      await waitFor(tester, find.text('Vikt.csv'));
      await settle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await settle();
      await tester.tap(find.text('Vikt').last);
      await settle();
      expect(find.byKey(const ValueKey('Fett/m:body-fat')), findsOneWidget);
      await tester.tap(find.text('Preview'));
      await waitFor(tester, find.textContaining('5 unchanged'));
      expect(find.textContaining('0 new'), findsOneWidget);

      // Deleting the saved mapping keeps the imported values.
      await tester.tap(find.byTooltip('Delete saved mapping'));
      await settle();
      expect(find.text('Delete Vikt?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await waitFor(tester, find.text('Deleted mapping Vikt.'));
      expect(find.text('Saved mapping'), findsNothing);
      expect(
        await pumped(tester, profile.call<List<Object?>>('csv mappings')),
        isEmpty,
      );
      expect(
        await pumped(
          tester,
          profile.call<List<Object?>>('observation list', {
            'measure': 'body-mass',
          }),
        ),
        hasLength(3),
      );

      // The imported BIA readings show once BIA is the body-fat source.
      Navigator.of(tester.element(find.byType(CsvImportScreen))).pop();
      await settle();
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Body'));
      await waitFor(tester, find.textContaining('Navy ▾', findRichText: true));
      await tester.tap(find.textContaining('Navy ▾', findRichText: true));
      await settle();
      await tester.tap(find.text('BIA scale'));
      await waitFor(
        tester,
        find.text('Body fat  BIA scale ▾', findRichText: true),
      );
      await waitFor(tester, find.text('22.1 %'));
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
