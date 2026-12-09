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

/// A program that has been run is archived first; once no run is going
/// it deletes with its history, after a backup of the profile.
void main() {
  testWidgets('delete a run program with its history', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    final start = DateTime.now().subtract(const Duration(hours: 2));
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-prog-del-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('store publish', {
        'definition': _workout('day-a', 'Day A'),
        'expectedRevision': 0,
      });
      await profile.write('program publish', {
        'definition': {
          'id': 'block',
          'name': 'Block program',
          'plan': {
            'id': 'day',
            'type': 'day',
            'label': 'Day',
            'templateId': 'day-a',
            'revision': 1,
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('run create', {
        'id': 'run',
        'programId': 'block',
        'revision': 1,
        'startedAt': isoInstant(start),
        'loop': true,
      });
      await profile.write('run start', {
        'runId': 'run',
        'expectedVersion': 1,
        'id': 'logged',
        'startedAt': isoInstant(start.add(const Duration(minutes: 1))),
      });
      final skipped = await profile.write<Map<String, Object?>>(
        'store skip-remaining',
        {'id': 'logged', 'expectedVersion': 1, 'confirm': true},
      );
      await profile.write('store finish', {
        'id': 'logged',
        'expectedVersion': skipped['contentVersion'],
        'finishedAt': isoInstant(start.add(const Duration(minutes: 30))),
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

    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Block program'));
      await settle();

      // Run once: archive first.
      await menu('Block program', 'Delete');
      expect(find.textContaining('archive it first'), findsOneWidget);
      await tester.tap(find.text('Archive').last);
      await settle();
      await waitFor(tester, find.text('Archived programs (1)'));
      await tester.tap(find.text('Archived programs (1)'));
      await settle();

      // Archived but its run still going: end it first.
      await menu('Block program', 'Delete');
      expect(find.textContaining('still going'), findsOneWidget);
      await tester.tap(find.text('OK').last);
      await settle();
      final run = await pumped(
        tester,
        profile.call<Map<String, Object?>>('run show', {'runId': 'run'}),
      );
      await pumped(
        tester,
        profile.write<Object?>('run end', {
          'runId': 'run',
          'expectedVersion': run['contentVersion'],
          'at': isoInstant(DateTime.now()),
          'confirm': true,
        }),
      );
      await settle();

      // Now it deletes with its history after a warning and a backup.
      await menu('Block program', 'Delete');
      expect(
        find.text('Delete Block program and its history?'),
        findsOneWidget,
      );
      expect(find.textContaining('1 run and the 1 workout'), findsOneWidget);
      await tester.tap(find.text('Delete for good'));
      for (
        var i = 0;
        i < 30 && find.text('Block program').evaluate().isNotEmpty;
        i++
      ) {
        await settle();
      }
      expect(find.text('Block program'), findsNothing);
      final backups = await pumped(
        tester,
        Directory('${dir.path}/recovery').list().toList(),
      );
      expect(backups.single.path, contains('before-delete-'));
      final sessions = await pumped(
        tester,
        profile.call<List<Object?>>('store history'),
      );
      expect(sessions, isEmpty);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
