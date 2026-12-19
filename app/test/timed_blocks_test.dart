import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart' show isoInstant;
import 'package:bodytmi_app/src/meditation_audio.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/train.dart' show openSession;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'meditation_test.dart' show FakeAudio;

/// The workout screen runs time windows (EMOM) and AMRAP blocks with real
/// clocks: short windows and blocks so the test can wait them out.
void main() {
  late Directory dir;
  late ProfileClient profile;

  Future<void> open(WidgetTester tester, Map<String, Object?> workout) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-timed-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('store publish', {
        'definition': workout,
        'expectedRevision': 0,
      });
      await profile.write('store start', {
        'id': 'today',
        'templateId': workout['id'],
        'revision': 1,
        'startedAt': isoInstant(
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      });
    });
    await tester.binding.setSurfaceSize(const Size(480, 2400));
    await tester.pumpWidget(BodyTmiApp(profile: profile));
    await tester.pump(const Duration(milliseconds: 300));
    openSession(tester.element(find.byType(Scaffold).first), 'today');
  }

  Future<void> close(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
    });
    await pumped(tester, profile.close());
    await tester.runAsync(() => dir.delete(recursive: true));
  }

  /// Lets [ms] of real time pass while the app's tickers run.
  Future<void> wait(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 100) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<List<Object?>> statuses(WidgetTester tester) async => [
    for (final s
        in (await pumped(
              tester,
              profile.call<Map<String, Object?>>('store show', {'id': 'today'}),
            ))['sets']!
            as List)
      (s! as Map)['status'],
  ];

  /// Waits (up to [ms]) until the sets have [expected] statuses.
  Future<void> until(
    WidgetTester tester,
    List<Object?> expected, {
    int ms = 6000,
  }) async {
    for (var t = 0; t < ms; t += 200) {
      final now = await statuses(tester);
      if ('$now' == '$expected') return;
      await wait(tester, 200);
    }
    debugPrint(
      'SCREEN ${[for (final w in tester.widgetList<Text>(find.byType(Text))) w.data].join(' | ')}',
    );
    expect(await statuses(tester), expected);
  }

  testWidgets('EMOM: done early, then a window that runs out', (tester) async {
    await open(tester, {
      'id': 'emom',
      'name': 'EMOM',
      'slots': [
        {
          'id': 'swing',
          'exercise': 'swing',
          'implementation': 'kettlebell',
          'targets': {
            'reps': {'value': '10', 'unit': 'rep'},
          },
        },
      ],
      'plan': {
        'id': 'minutes',
        'type': 'repeat',
        'count': 2,
        'child': {
          'id': 'minute',
          'type': 'window',
          'durationSeconds': 2,
          'child': {'id': 'swings', 'type': 'effort', 'slot': 'swing'},
        },
      },
    });
    final audio = FakeAudio();
    meditationAudio = audio;
    try {
      await waitFor(tester, find.text('TIMED WORKOUT'));
      await tester.tap(find.text('Start the clock'));
      await waitFor(tester, find.byTooltip('Pause'));
      // The screen stays on while the clock runs.
      expect(audio.screenOn, isTrue);
      // Done within the first window; its remaining time is rest.
      await tester.tap(find.text('Done'));
      await until(tester, ['completed', 'planned']);
      // The first window ends and the second starts on its own.
      await wait(tester, 2000);
      // Nothing done in the second: it runs out and asks.
      await waitFor(tester, find.text('Did not do it'));
      expect(
        find.text('Time is up for this window. Was the set done?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Did not do it'));
      await until(tester, ['completed', 'skipped']);
      await waitFor(
        tester,
        find.text('All windows are done. Finish the workout below.'),
      );
      final clock = await pumped(
        tester,
        profile.call<Map<String, Object?>>('checkpoint show', {
          'id': 'window-today',
        }),
      );
      expect(clock['reserved'], isNot(true));
      // A bell at each of the two window boundaries; the screen may sleep
      // again once the clock has stopped.
      await wait(tester, 300);
      expect(audio.calls.where((c) => c == 'play cue bell.ogg 0').length, 2);
      expect(audio.screenOn, isFalse);
    } finally {
      meditationAudio = SilentAudio();
      await close(tester);
    }
  });

  testWidgets('AMRAP: rounds counted from confirmed sets, then finished', (
    tester,
  ) async {
    final example = jsonDecode(
      File('../examples/amrap-placed-workout.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final workout = (example['definition']! as Map).cast<String, Object?>();
    final amrap = ((workout['amraps']! as List).single as Map)
        .cast<String, Object?>();
    // The AMRAP first, lasting 4 seconds, then one set.
    workout
      ..['amraps'] = [
        {...amrap, 'durationMilliseconds': 4000},
      ]
      ..['plan'] = {
        'id': 'workout',
        'type': 'sequence',
        'children': [
          {'id': 'finisher-slot', 'type': 'amrap', 'amrapId': 'finisher'},
          {'id': 'light', 'type': 'effort', 'slot': 'bench-light'},
        ],
      };
    await open(tester, workout);
    try {
      await waitFor(tester, find.text('Start AMRAP'));
      await tester.tap(find.text('Start AMRAP'));
      await waitFor(tester, find.byTooltip('Pause'));
      await waitFor(tester, find.textContaining('Round 1'));
      // One full round: both sets of the round.
      await tester.tap(find.text('Done'));
      await wait(tester, 300);
      await tester.tap(find.text('Done'));
      await waitFor(tester, find.textContaining('Round 2'));
      // Time runs out during round 2.
      await wait(tester, 4500);
      await waitFor(tester, find.text('Finish the AMRAP'));
      await tester.tap(find.text('Finish the AMRAP'));
      for (var i = 0; i < 40; i++) {
        if (find.text('Finish the AMRAP').evaluate().isEmpty) break;
        await wait(tester, 200);
      }
      final rounds = await pumped(
        tester,
        profile.call<Map<String, Object?>>('repeat-checkpoint rounds', {
          'sessionId': 'today',
          'includeActive': true,
        }),
      );
      final attempt = (rounds['attempts']! as List).single as Map;
      expect(attempt['confirmedRounds'], 1);
      // The traversal has moved past the block to the next set.
      expect(find.text('Start AMRAP'), findsNothing);
      expect(find.text('Finish the AMRAP'), findsNothing);
    } finally {
      await close(tester);
    }
  });

  testWidgets('a time window, then an AMRAP block, then a set', (tester) async {
    final example = jsonDecode(
      File('../examples/amrap-placed-workout.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final workout = (example['definition']! as Map).cast<String, Object?>();
    final amrap = ((workout['amraps']! as List).single as Map)
        .cast<String, Object?>();
    workout
      ..['amraps'] = [
        {...amrap, 'durationMilliseconds': 3000},
      ]
      ..['plan'] = {
        'id': 'workout',
        'type': 'sequence',
        'children': [
          {
            'id': 'minute',
            'type': 'window',
            'durationSeconds': 2,
            'child': {'id': 'first', 'type': 'effort', 'slot': 'bench-light'},
          },
          {'id': 'finisher-slot', 'type': 'amrap', 'amrapId': 'finisher'},
          {'id': 'last', 'type': 'effort', 'slot': 'bench-light'},
        ],
      };
    await open(tester, workout);
    try {
      await waitFor(tester, find.text('TIMED WORKOUT'));
      await tester.tap(find.text('Start the clock'));
      await waitFor(tester, find.byTooltip('Pause'));
      await tester.tap(find.text('Done'));
      await until(tester, ['completed', 'planned']);
      // The window ends; the clock stands at the block and hands over.
      await waitFor(tester, find.text('Start AMRAP'));
      await tester.tap(find.text('Start AMRAP'));
      await waitFor(tester, find.textContaining('Round 1'));
      await wait(tester, 3500);
      await waitFor(tester, find.text('Finish the AMRAP'));
      await tester.tap(find.text('Finish the AMRAP'));
      // Back on the workout's clock, at the last set.
      await waitFor(tester, find.text('TIMED WORKOUT'));
      await waitFor(tester, find.text('Done'));
      // The button is disabled until the clock has been taken back.
      await waitFor(tester, find.byTooltip('Pause'));
      await wait(tester, 500);
      await tester.tap(find.text('Done'));
      await until(tester, ['completed', 'completed']);
      await waitFor(
        tester,
        find.text('All windows are done. Finish the workout below.'),
      );
      final clock = await pumped(
        tester,
        profile.call<Map<String, Object?>>('checkpoint show', {
          'id': 'window-today',
        }),
      );
      expect(clock['reserved'], isNot(true));
    } finally {
      await close(tester);
    }
  });
}
