import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/shared_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

Uint8List _recipe(String name) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'format': 'bodytmi-food-import/1',
      'source': {'namespace': 'shared', 'app': 'bodytmi'},
      'foods': [
        {
          'sourceId': 'oats@1',
          'name': 'Oats',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {
            'energy': {'value': '370', 'unit': 'kcal'},
          },
        },
        {
          'sourceId': '$name@1',
          'name': name,
          'kind': 'composite',
          'components': [
            {
              'food': {'sourceId': 'oats@1'},
              'amount': {'value': '80', 'unit': 'g'},
            },
          ],
        },
      ],
    }),
  ),
);

void main() {
  testWidgets('a file opened with BodyTMI shows the import preview', (
    tester,
  ) async {
    final queue = <Uint8List>[_recipe('Porridge')];
    takeSharedFile = () async => queue.isEmpty ? null : queue.removeAt(0);
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-shared-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      // At start: the file that launched the app.
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await waitFor(tester, find.text('Import shared recipe'));
      expect(find.text('New: Oats, Porridge'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await waitFor(tester, find.text('Imported into My foods & recipes.'));
      final foods = await pumped(
        tester,
        profile.call<List<Object?>>('food list'),
      );
      expect([
        for (final f in foods) (f! as Map)['name'],
      ], contains('Porridge'));

      // While running: another file arrives; Oats is already there.
      queue.add(_recipe('Muesli'));
      sharedFileArrived.value++;
      await waitFor(tester, find.text('New: Muesli'));
      expect(find.text('Already in your foods: Oats'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(seconds: 1));

      // Anything else is refused with a reason.
      queue.add(Uint8List.fromList(utf8.encode('{"format":"other"}')));
      sharedFileArrived.value++;
      await waitFor(
        tester,
        find.text(
          'BodyTMI opens shared recipes and programs here; restore backups in More.',
        ),
      );
    } finally {
      await tester.pump(const Duration(seconds: 5));
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
