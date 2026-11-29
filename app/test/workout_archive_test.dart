import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart' show isoInstant;
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

Map<String, Object?> _workout(String id, String name) => {
  'id': id,
  'name': name,
  'slots': [
    {
      'id': 'press',
      'exercise': 'press',
      'implementation': 'barbell',
      'targets': {
        'mass': {'value': '40', 'unit': 'kg'},
        'reps': {'value': '8', 'unit': 'rep'},
      },
    },
  ],
  'plan': {
    'id': 'sets',
    'type': 'repeat',
    'count': 3,
    'restBetweenSeconds': 90,
    'child': {'id': 'set', 'type': 'effort', 'slot': 'press'},
  },
};

/// Unused workouts delete outright; used ones archive, and from the
/// archived list delete with their history after a warning.
void main() {
  testWidgets('archive and delete workouts', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-archive-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      for (final (id, name) in [('draft', 'Draft day'), ('used', 'Used day')]) {
        await profile.write('store publish', {
          'definition': _workout(id, name),
          'expectedRevision': 0,
        });
      }
      await profile.write('program publish', {
        'definition': {
          'id': 'spare',
          'name': 'Spare program',
          'plan': {
            'id': 'day',
            'type': 'day',
            'label': 'Day',
            'templateId': 'used',
            'revision': 1,
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('store start', {
        'id': 'today',
        'templateId': 'used',
        'revision': 1,
        'startedAt': isoInstant(
          DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      });
    });
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> menu(String workout, String item) async {
      final tile = find.widgetWithText(ListTile, workout);
      await tester.ensureVisible(tile);
      await tester.tap(
        find.descendant(of: tile, matching: find.byTooltip('More options')),
      );
      await settle();
      await tester.tap(find.text(item).last);
      await settle();
    }

    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Draft day'));
      await settle();

      // A program never run deletes.
      await menu('Spare program', 'Delete');
      expect(find.text('Delete Spare program?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      for (
        var i = 0;
        i < 20 && find.text('Spare program').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      expect(find.text('Spare program'), findsNothing);

      // Never used: deleted for good after a confirmation.
      await menu('Draft day', 'Delete');
      expect(find.text('Delete Draft day?'), findsOneWidget);
      await tester.tap(find.text('Delete').last);
      await settle();
      expect(find.text('Draft day'), findsNothing);

      // Used: deleting offers archiving instead.
      await menu('Used day', 'Delete');
      expect(find.text('Used day has history'), findsOneWidget);
      await tester.tap(find.text('Archive').last);
      await settle();
      await waitFor(tester, find.text('Archived workouts (1)'));
      await tester.tap(find.text('Archived workouts (1)'));
      await settle();

      // From the archive: deleted with its history after a warning.
      await menu('Used day', 'Delete');
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      await tester.tap(find.text('Delete for good'));
      await settle();
      expect(find.text('Used day'), findsNothing);
      final left = await pumped(
        tester,
        profile.call<List<Object?>>('store list'),
      );
      expect(left, isEmpty);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
