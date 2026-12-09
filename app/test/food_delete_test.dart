import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A logged food deletes while keeping what was eaten: its diary entry
/// becomes a named quick entry, and editing that entry keeps the
/// nutrients the editor does not show.
void main() {
  final clock = DateTime(2026, 12, 9, 13);

  testWidgets('delete a food but keep what was eaten', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<Map<String, Object?>> entry() => pumped(
      tester,
      profile.call<Map<String, Object?>>('diary show', {'id': 'lunch-1'}),
    );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-food-del-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('food publish', {
        'food': {
          'id': 'bread',
          'name': 'Rye bread',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {
            'energy': {'value': '250', 'unit': 'kcal'},
            'protein': {'value': '9', 'unit': 'g'},
            'salt': {'value': '1', 'unit': 'g'},
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('diary add', {
        'entry': {
          'id': 'lunch-1',
          'at': '2026-12-09T12:00:00+01:00',
          'meal': 'lunch',
          'food': {'id': 'bread'},
          'amount': {'value': '80', 'unit': 'g'},
        },
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.text('My foods & recipes'));
      await tester.tap(find.text('My foods & recipes'));
      await waitFor(tester, find.text('Rye bread'));
      await settle();

      final tile = find.widgetWithText(ListTile, 'Rye bread');
      await tester.tap(
        find.descendant(of: tile, matching: find.byTooltip('More options')),
      );
      await settle();
      await tester.tap(find.text('Delete').last);
      await settle();
      expect(find.textContaining('keep what was eaten'), findsWidgets);
      expect(find.text('Keep the name “Rye bread”'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('keep-eaten')));
      for (
        var i = 0;
        i < 30 && find.text('Rye bread').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      expect(find.text('Rye bread'), findsNothing);
      Map<String, Object?> e = await entry();
      expect(e['name'], 'Rye bread, 80 g');
      expect(e['food'], isNull);
      expect((e['quick']! as Map).keys, containsAll(['energy', 'salt']));
      final backups = await pumped(
        tester,
        Directory('${dir.path}/recovery').list().toList(),
      );
      expect(backups.single.path, contains('before-delete-'));

      // The diary shows the name; editing keeps salt, which it hides.
      await tester.pageBack();
      await settle();
      await waitFor(tester, find.text('Rye bread, 80 g'));
      await tester.tap(find.text('Rye bread, 80 g'));
      await settle();
      expect(find.widgetWithText(TextField, 'Rye bread, 80 g'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Rye bread, 80 g'),
        'Rye bread, two slices',
      );
      await tester.tap(find.text('Save'));
      await settle();
      e = await entry();
      expect(e['name'], 'Rye bread, two slices');
      expect((e['quick']! as Map).keys, containsAll(['energy', 'salt']));
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('keep what was eaten without the name', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-food-del2-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('food publish', {
        'food': {
          'id': 'cake',
          'name': 'Secret cake',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {
            'energy': {'value': '400', 'unit': 'kcal'},
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('diary add', {
        'entry': {
          'id': 'snack-1',
          'at': '2026-12-09T12:00:00+01:00',
          'food': {'id': 'cake'},
          'amount': {'value': '100', 'unit': 'g'},
        },
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      await tester.tap(find.text('Food'));
      await waitFor(tester, find.text('My foods & recipes'));
      await tester.tap(find.text('My foods & recipes'));
      await waitFor(tester, find.text('Secret cake'));
      await settle();
      final tile = find.widgetWithText(ListTile, 'Secret cake');
      await tester.tap(
        find.descendant(of: tile, matching: find.byTooltip('More options')),
      );
      await settle();
      await tester.tap(find.text('Delete').last);
      await settle();
      await tester.tap(find.byKey(const ValueKey('keep-name')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('keep-eaten')));
      for (
        var i = 0;
        i < 30 && find.text('Secret cake').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      final e = await pumped(
        tester,
        profile.call<Map<String, Object?>>('diary show', {'id': 'snack-1'}),
      );
      expect(e['name'], isNull);
      expect(e['food'], isNull);
      expect((e['quick']! as Map).keys, contains('energy'));
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
