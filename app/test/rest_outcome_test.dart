import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart' show isoInstant;
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/train.dart' show openSession;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// Rating a set's effort suggests the rest after it: a hard set gets the
/// longer rest, shown counting up with its reason.
void main() {
  testWidgets('a set rated hard suggests the hard rest', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-rest-outcome-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('store publish', {
        'definition': {
          'id': 'press',
          'name': 'Press',
          'slots': [
            {
              'id': 'press',
              'exercise': 'press',
              'implementation': 'barbell',
              'targets': {
                'mass': {'value': '50', 'unit': 'kg'},
                'reps': {'value': '8', 'unit': 'rep'},
              },
            },
          ],
          'plan': {
            'id': 'sets',
            'type': 'repeat',
            'count': 3,
            'restBetweenSeconds': 60,
            'restBetweenHardSeconds': 90,
            'restBetweenFailedSeconds': 120,
            'child': {
              'id': 'set',
              'type': 'effort',
              'slot': 'press',
              'rpe': '8',
              'targets': {
                'reps': {'value': '6', 'unit': 'rep'},
              },
              'objectives': {
                'reps': {
                  'mode': 'range',
                  'minimum': {'value': '6', 'unit': 'rep'},
                  'maximum': {'value': '9', 'unit': 'rep'},
                  'upperMeaning': 'progressionThreshold',
                },
              },
            },
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('store start', {
        'id': 'today',
        'templateId': 'press',
        'revision': 1,
        'startedAt': isoInstant(
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openSession(tester.element(find.byType(Scaffold).first), 'today');
      await waitFor(tester, find.byTooltip('Done as planned'));
      // Planned sets show their rep range and the effort to aim for.
      expect(find.text('50 kg × 6–9'), findsNWidgets(3));
      // Said once for the run of sets that share it.
      expect(find.text('Aim for RPE 8 · 2 RIR'), findsOneWidget);
      // A range asks how many reps it was; the effort goes in the same sheet.
      await tester.tap(find.byTooltip('Done as planned').first);
      await waitFor(tester, find.byKey(const ValueKey('reps-7')));
      await tester.tap(find.byKey(const ValueKey('reps-7')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('RPE 9 · 1 RIR'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Log set'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await waitFor(tester, find.text('Hard set: suggested 1:30'));
      final set =
          ((await pumped(
                        tester,
                        profile.call<Map<String, Object?>>('store show', {
                          'id': 'today',
                        }),
                      ))['sets']!
                      as List)
                  .first
              as Map;
      expect(set['observations'], {
        'rpe': {'value': '9', 'scale': '0-10'},
        'rir': '1',
      });
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
