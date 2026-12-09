import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/measures.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A measure with values is archived first, then deleted with them after
/// a warning and a backup.
void main() {
  final clock = DateTime(2026, 12, 9, 7, 30);

  testWidgets('delete a measure with its values', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> menu(String name, String item) async {
      final tile = find.ancestor(
        of: find.text(name),
        matching: find.byType(ListTile),
      );
      await tester.ensureVisible(tile.first);
      await tester.tap(
        find.descendant(
          of: tile.first,
          matching: find.byTooltip('More options'),
        ),
      );
      await settle();
      await tester.tap(find.text(item).last);
      await settle();
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-measure-del-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('measure define', {
        'measure': {
          'id': 'resting-pulse',
          'name': 'Resting pulse',
          'kind': 'quantity',
          'dimension': 'frequency',
          'unit': 'bpm',
          'summaries': ['mean', 'last', 'count'],
        },
        'expectedRevision': 0,
      });
      for (final (id, bpm) in [('p1', '58'), ('p2', '61')]) {
        await profile.write('observation record', {
          'observation': {
            'id': id,
            'measure': 'resting-pulse',
            'value': {'value': bpm, 'unit': 'bpm'},
            'observedAt': '2026-12-0${id == 'p1' ? 7 : 8}T06:30:00+01:00',
          },
        });
      }
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openMeasures(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('Resting pulse'));
      await settle();

      await menu('Resting pulse', 'Delete');
      expect(find.textContaining('2 recorded values'), findsOneWidget);
      await tester.tap(find.text('Archive').last);
      await settle();
      await waitFor(tester, find.text('Archived (1)'));
      await tester.tap(find.text('Archived (1)'));
      await settle();

      await menu('Resting pulse', 'Delete');
      expect(
        find.text('Delete “Resting pulse” and its history?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete for good'));
      for (
        var i = 0;
        i < 30 && find.text('Resting pulse').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      expect(find.text('Resting pulse'), findsNothing);
      final left = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {
          'measure': 'resting-pulse',
        }),
      );
      expect(left, isEmpty);
      final backups = await pumped(
        tester,
        Directory('${dir.path}/recovery').list().toList(),
      );
      expect(backups.single.path, contains('before-delete-'));
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
