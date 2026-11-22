import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/history.dart';
import 'package:bodytmi_app/src/imported_session.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

Map<String, Object?> _set(String id, int ordinal, String load, int reps) => {
  'sourceId': id,
  'ordinal': ordinal,
  'role': 'work',
  'status': 'completed',
  'actuals': {
    'load': {'value': load, 'unit': 'kg'},
    'reps': {'value': '$reps', 'unit': 'rep'},
  },
};

Map<String, Object?> _session(String id, String at, String load) => {
  'sourceId': id,
  'startedAt': at,
  'name': 'GZCLP',
  'exercises': [
    {
      'sourceId': '$id/1',
      'order': 1,
      'name': 'Squat',
      'exerciseId': 'squat',
      'implementationId': 'barbell-back-squat',
      'sets': [_set('$id/a', 1, load, 3), _set('$id/b', 2, load, 5)],
    },
    {
      'sourceId': '$id/2',
      'order': 2,
      'name': 'Dead Hang',
      'sets': [
        {
          'sourceId': '$id/h',
          'ordinal': 1,
          'role': 'work',
          'status': 'completed',
          'actuals': {
            'duration': {'value': '40', 'unit': 's'},
          },
        },
      ],
    },
  ],
};

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  testWidgets('imported workouts and daily heart rate show in the app', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-imported-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write<Object?>('import apply', {
        'document': {
          'format': 'bodytmi-history-import/1',
          'source': {'namespace': 'ptc'},
          'sessions': [
            _session('h1', '2026-11-02T07:00:00+01:00', '100'),
            _session('h2', '2026-11-09T07:00:00+01:00', '102.5'),
          ],
        },
        'importedAt': '2026-11-18T09:00:00+01:00',
        'confirm': true,
      });
      await profile.write<Object?>('measure define', {
        'measure': {
          'id': 'heart-rate',
          'name': 'Heart rate',
          'kind': 'quantity',
          'dimension': 'frequency',
          'unit': 'bpm',
          'attributes': {
            'statistic': {
              'values': ['min', 'mean', 'max'],
            },
          },
        },
        'expectedRevision': 0,
      });
      await profile.write<Object?>('observation import-apply', {
        'document': {
          'format': 'bodytmi-observation-import/1',
          'source': {'namespace': 'band'},
          'observations': [
            for (final (day, min, mean, max) in [
              ('2026-11-16', '51', '68.2', '131'),
              ('2026-11-17', '48', '66.5', '120'),
            ])
              for (final (stat, v) in [
                ('min', min),
                ('mean', mean),
                ('max', max),
              ])
                {
                  'sourceId': '$day/$stat',
                  'measure': 'heart-rate',
                  'date': day,
                  'attributes': {'statistic': stat},
                  'value': {'value': v, 'unit': 'bpm'},
                },
          ],
        },
        'confirm': true,
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3200));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Train'));
      await waitFor(tester, find.text('PROGRESS'));
      await waitFor(tester, find.text('Dead Hang'));
      final squat = find.ancestor(
        of: find.text('Barbell back squat · imported'),
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(of: squat, matching: find.text('102.5 kg')),
        findsOneWidget,
      );
      await tester.tap(squat);
      await waitFor(tester, find.text('IMPORTED · PTC'));
      Finder here(String text) => find.descendant(
        of: find.byType(ExerciseHistoryScreen),
        matching: find.text(text),
      );
      expect(here('102.5 kg × 3'), findsOneWidget);
      expect(here('100 kg × 3'), findsOneWidget);
      await waitFor(tester, find.text('Best at 5 reps · imported'));
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ExerciseHistoryScreen), findsNothing);
      await tester.tap(find.text('Dead Hang'));
      await waitFor(tester, find.text('IMPORTED · PTC'));
      expect(here('40 s'), findsNWidgets(2));
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      // Imported workouts are in History and open read-only.
      expect(find.text('2 sets'), findsNothing);
      expect(find.text('3 sets · imported from ptc'), findsNWidgets(2));
      await tester.tap(find.text('GZCLP').first);
      await waitFor(tester, find.byType(ImportedSessionScreen));
      Finder there(String text) => find.descendant(
        of: find.byType(ImportedSessionScreen),
        matching: find.text(text),
      );
      await waitFor(tester, there('102.5 kg × 5'));
      expect(there('40 s'), findsOneWidget);
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Body'));
      await waitFor(tester, find.text('HEART RATE'));
      expect(find.text('48 bpm', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('lowest 48 · mean 67 · highest 120'),
        findsOneWidget,
      );

      // The card opens Heart rate: both days with lowest, mean, highest.
      await tester.tap(find.text('HEART RATE'));
      await waitFor(tester, find.text('DAILY LOWEST'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('over 2 days; lowest 48'), findsOneWidget);
      expect(find.text('131'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
