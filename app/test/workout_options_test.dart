import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart' show isoInstant;
import 'package:bodytmi_app/src/meditation_audio.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:bodytmi_app/src/train.dart' show openSession;
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'meditation_test.dart' show FakeAudio;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);
  late Directory dir;
  late ProfileClient profile;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
    });
    await pumped(tester, profile.close());
    await tester.runAsync(() => dir.delete(recursive: true));
  }

  Finder inSheet(Finder f) =>
      find.descendant(of: find.byType(BottomSheet), matching: f);

  testWidgets('more options: a setting, tempo and bodyweight; vary by it', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-options-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await settle(tester);
      await tester.ensureVisible(find.text('New workout'));
      await tester.tap(find.text('New workout'));
      await waitFor(tester, find.text('No exercises yet.'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Pull');
      await tester.tap(find.text('Add exercise'));
      await settle(tester);
      await tester.tap(find.text('Tap to choose'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Pull-up',
      );
      await settle(tester);
      await tester.tap(find.text('New exercise: Pull-up'));
      await settle(tester);
      await tester.tap(find.text('Reps').first);
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Reps'), '8');

      // More options: a grip setting, a 3-1-2-0 tempo, bodyweight load.
      await tester.ensureVisible(find.byKey(const ValueKey('details')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('details')));
      await settle(tester);
      await tester.ensureVisible(find.text('More options'));
      await tester.tap(find.text('More options'));
      await settle(tester);
      await tester.tap(find.text('Add a setting'));
      await settle(tester);
      await tester.enterText(
        inSheet(find.widgetWithText(TextField, 'Name')).last,
        'Grip',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Choices, separated by commas'),
        'Narrow, Wide',
      );
      await settle(tester);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      expect(find.text('Narrow (default) · Wide'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Tempo'),
        '3-1-2-0',
      );
      await tester.tap(find.text('Bodyweight load'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Share of body mass'),
        '1',
      );
      await tester.ensureVisible(find.text('Done').last);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      expect(find.text('Grip · Tempo · Bodyweight load'), findsOneWidget);
      await tester.ensureVisible(find.text('Done').last);
      await tester.tap(find.text('Done').last);
      await settle(tester);

      // Advanced view: make the sets vary by grip.
      await tester.tap(find.text('Advanced'));
      await settle(tester);
      await tester.tap(find.byTooltip('More options').at(1));
      await settle(tester);
      await tester.tap(find.text('Vary by a setting…'));
      await settle(tester);
      await tester.tap(find.text('Pull-up · Grip'));
      await settle(tester);
      expect(find.text('Varies by Grip'), findsOneWidget);
      expect(find.textContaining('Grip: Narrow · 3 ×'), findsOneWidget);
      expect(find.textContaining('Grip: Wide · 3 ×'), findsOneWidget);
      await tester.tap(find.text('Save workout'));
      await settle(tester);

      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'pull',
        }),
      );
      final def = saved['definition']! as Map;
      final slot = (def['slots']! as List).single as Map;
      expect(slot['categories'], {
        'grip': {
          'values': ['narrow', 'wide'],
          'default': 'narrow',
        },
      });
      final timing = slot['timing']! as Map;
      expect(timing['openEnded'], isTrue);
      expect(
        [
          for (final p in (timing['tempo']! as Map)['phases']! as List)
            (p as Map)['id'],
        ],
        ['lower', 'bottom', 'lift'],
      );
      expect((slot['effectiveMass']! as Map)['bodyMassFraction'], '1');
      expect(slot['bodyMass'], containsPair('context', 'health'));
      final plan = def['plan']! as Map;
      final variant = (plan['children']! as List).single as Map;
      expect(variant['type'], 'variant');
      expect((variant['branches']! as Map).keys, ['narrow', 'wide']);
    } finally {
      await close(tester);
    }
  });

  testWidgets('a setting gives each value its own tempo', (tester) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-tempo-lever-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await settle(tester);
      await tester.ensureVisible(find.text('New workout'));
      await tester.tap(find.text('New workout'));
      await waitFor(tester, find.text('No exercises yet.'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Push');
      await tester.tap(find.text('Add exercise'));
      await settle(tester);
      await tester.tap(find.text('Tap to choose'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Slow push-up',
      );
      await settle(tester);
      await tester.tap(find.text('New exercise: Slow push-up'));
      await settle(tester);
      await tester.tap(find.text('Reps').first);
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Reps'), '8');

      await tester.ensureVisible(find.byKey(const ValueKey('details')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('details')));
      await settle(tester);
      await tester.ensureVisible(find.text('More options'));
      await tester.tap(find.text('More options'));
      await settle(tester);
      await tester.tap(find.text('Add a setting'));
      await settle(tester);
      await tester.enterText(
        inSheet(find.widgetWithText(TextField, 'Name')).last,
        'Speed',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Choices, separated by commas'),
        'Standard, Slow',
      );
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tempo-per-value')));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('tempo-standard')),
        '2-0-1-0',
      );
      // A value without a tempo is refused.
      await tester.tap(find.text('Done').last);
      await settle(tester);
      expect(find.textContaining('Enter the tempo for Slow'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('tempo-slow')),
        '4-1-1-0',
      );
      await tester.tap(find.text('Done').last);
      await settle(tester);
      // The exercise's own tempo field gives way to the setting.
      expect(find.text('Tempo comes from a setting above.'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Tempo'), findsNothing);
      await tester.ensureVisible(find.text('Done').last);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.ensureVisible(find.text('Done').last);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);

      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'push',
        }),
      );
      final slot =
          ((saved['definition']! as Map)['slots']! as List).single as Map;
      final lever = (slot['categories']! as Map)['speed']! as Map;
      expect(lever['values'], ['standard', 'slow']);
      List<Object?> phases(String value) => [
        for (final p
            in ((lever['tempos']! as Map)[value]! as Map)['phases']! as List)
          '${(p as Map)['id']}:${p['milliseconds']}',
      ];
      expect(phases('standard'), ['lower:2000', 'lift:1000']);
      expect(phases('slow'), ['lower:4000', 'bottom:1000', 'lift:1000']);
      // Rep sets run the tempo on an open-ended clock.
      final timing = slot['timing']! as Map;
      expect(timing['openEnded'], isTrue);
      expect(timing.containsKey('tempo'), isFalse);
    } finally {
      await close(tester);
    }
  });

  testWidgets('a rep set with a tempo runs on a clock and ends by hand', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-tempo-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await profile.write('store publish', {
        'definition': {
          'id': 'slow',
          'name': 'Slow',
          'slots': [
            {
              'id': 'squat',
              'exercise': 'squat',
              'implementation': 'bodyweight',
              'targets': {
                'reps': {'value': '5', 'unit': 'rep'},
              },
              'timing': {
                'metric': 'duration',
                'openEnded': true,
                'tempo': {
                  'phases': [
                    {'id': 'lower', 'milliseconds': 3000},
                    {'id': 'lift', 'milliseconds': 1000},
                  ],
                },
              },
            },
          ],
          'plan': {'id': 'set', 'type': 'effort', 'slot': 'squat'},
        },
        'expectedRevision': 0,
      });
      await profile.write('store start', {
        'id': 'today',
        'templateId': 'slow',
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
      await waitFor(tester, find.text('Start timer'));
      await tester.tap(find.text('Start timer'));
      await waitFor(tester, find.textContaining('Lower'));
      await waitFor(tester, find.text('End set'));
      // Let the set run a little before ending it.
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(find.text('End set'));
      // Ending the set opens its review.
      await waitFor(tester, find.text('As planned'));
      await tester.tap(find.text('As planned'));
      Map set = const {};
      for (var i = 0; i < 20; i++) {
        await settle(tester);
        set =
            ((await pumped(
                          tester,
                          profile.call<Map<String, Object?>>('store show', {
                            'id': 'today',
                          }),
                        ))['sets']!
                        as List)
                    .single
                as Map;
        if (set['status'] == 'completed') break;
      }
      expect(set['status'], 'completed');
      expect((set['actuals']! as Map).keys, containsAll(['reps', 'duration']));
    } finally {
      await close(tester);
    }
  });

  testWidgets('a timed set that counts on logs the time actually held', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-overrun-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      // One to three seconds, then more weight.
      await profile.write('preset publish', {
        'preset': {
          'id': 'hold-1-3',
          'ruleType': 'double',
          'rule': {
            'lower': {'value': '1', 'unit': 's'},
            'upper': {'value': '3', 'unit': 's'},
            'step': {'value': '1', 'unit': 's'},
          },
        },
        'expectedRevision': 0,
      });
      await profile.write('store publish', {
        'definition': {
          'id': 'carries',
          'name': 'Carries',
          'slots': [
            {
              'id': 'carry',
              'exercise': 'suitcase-carry',
              'implementation': 'kettlebell',
              'targets': {
                'mass': {'value': '20', 'unit': 'kg'},
                'duration': {'value': '1', 'unit': 's'},
              },
              'timing': {'metric': 'duration', 'overrun': 'continue'},
              'progression': {
                'preset': {'id': 'hold-1-3', 'revision': 1},
                'step': {'value': '4', 'unit': 'kg'},
              },
            },
          ],
          'plan': {'id': 'set', 'type': 'effort', 'slot': 'carry'},
        },
        'expectedRevision': 0,
      });
      await profile.write('store start', {
        'id': 'today',
        'templateId': 'carries',
        'revision': 1,
        'startedAt': isoInstant(
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      });
    });
    final audio = FakeAudio();
    try {
      meditationAudio = audio;
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openSession(tester.element(find.byType(Scaffold).first), 'today');
      await waitFor(tester, find.text('Start timer'));
      await tester.tap(find.text('Start timer'));
      await waitFor(tester, find.text('End set'));
      // The target passes and the clock keeps going.
      await waitFor(tester, find.textContaining('target 0:01 reached'));
      expect(audio.calls, isEmpty);
      // The top of the range rings once; the clock still keeps going.
      await waitFor(
        tester,
        find.textContaining('top of the range, 0:03, reached'),
      );
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(audio.calls, ['play cue bell.ogg 0']);
      expect(find.text('End set'), findsOneWidget);
      await tester.tap(find.text('End set'));
      await waitFor(tester, find.text('As planned'));
      expect(find.text('Set ended'), findsWidgets);
      await tester.tap(find.text('As planned'));
      Map set = const {};
      for (var i = 0; i < 20; i++) {
        await settle(tester);
        set =
            ((await pumped(
                          tester,
                          profile.call<Map<String, Object?>>('store show', {
                            'id': 'today',
                          }),
                        ))['sets']!
                        as List)
                    .single
                as Map;
        if (set['status'] == 'completed') break;
      }
      expect(set['status'], 'completed');
      final actuals = set['actuals']! as Map;
      expect((actuals['mass']! as Map)['value'], '20');
      // Longer than the one-second target.
      expect(
        double.parse('${(actuals['duration']! as Map)['value']}'),
        greaterThan(2.9),
      );
    } finally {
      meditationAudio = SilentAudio();
      await close(tester);
    }
  });

  testWidgets('a new double progression for an exercise', (tester) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-preset-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await settle(tester);
      await tester.ensureVisible(find.text('New workout'));
      await tester.tap(find.text('New workout'));
      await waitFor(tester, find.text('No exercises yet.'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Day 1');
      await tester.tap(find.text('Add exercise'));
      await settle(tester);
      await tester.tap(find.text('Tap to choose'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Bench',
      );
      await settle(tester);
      await tester.tap(find.text('New exercise: Bench'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Reps'), '10');
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '80');

      // A range typed on the exercise is its progression: no rule to name.
      await tester.enterText(find.byKey(const ValueKey('reps')), '4');
      await tester.enterText(find.byKey(const ValueKey('reps-to')), '6');
      // How many sets and the rest between them are asked here too.
      await tester.enterText(find.byKey(const ValueKey('sets')), '4');
      await tester.enterText(find.byKey(const ValueKey('rest')), '150');
      await settle(tester);
      // Back-off sets are asked on the same sheet, as a share of the top set.
      expect(find.byKey(const ValueKey('backoff-percent')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('backoff-sets')), '2');
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('backoff-reps')), '6');
      await tester.enterText(
        find.byKey(const ValueKey('backoff-reps-to')),
        '8',
      );
      // The back-off sets may rest for less than the sets above.
      await tester.enterText(find.byKey(const ValueKey('backoff-rest')), '90');
      await settle(tester);
      expect(find.text('Add weight at the top of the range'), findsOneWidget);
      // The step is the exercise's; without equipment nothing else to ask.
      final step = find.byKey(const ValueKey('progression-step'));
      expect(step, findsOneWidget);
      expect(find.byKey(const ValueKey('step-by')), findsNothing);
      expect(find.byKey(const ValueKey('equipment-maximum')), findsNothing);
      await tester.enterText(
        find.descendant(of: step, matching: find.byType(TextField)),
        '5',
      );
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);

      Future<Map> savedSlot() async {
        final saved = await pumped(
          tester,
          profile.call<Map<String, Object?>>('store revision', {
            'templateId': 'day-1',
          }),
        );
        return ((saved['definition']! as Map)['slots']! as List).single as Map;
      }

      var slot = await savedSlot();
      final plan = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'day-1',
        }),
      );
      expect(
        jsonEncode((plan['definition']! as Map)['plan']),
        allOf(
          contains('"count":4'),
          contains('"restBetweenSeconds":150'),
          contains('"role":"backoff"'),
          contains('"factor":"0.9"'),
          contains('"count":2'),
          contains('"restBetweenSeconds":90'),
        ),
      );
      expect(slot['targets'], containsPair('reps', containsPair('value', '4')));
      var progression = slot['progression']! as Map;
      final pinned = progression['preset']! as Map;
      final presets = await pumped(
        tester,
        profile.call<List<Object?>>('preset list'),
      );
      final row = presets.cast<Map>().firstWhere(
        (r) => (r['preset'] as Map)['id'] == pinned['id'],
      );
      expect(row['revision'], pinned['revision']);
      expect((row['preset'] as Map)['rule'], {
        'lower': {'value': '4', 'unit': 'rep'},
        'upper': {'value': '6', 'unit': 'rep'},
      });
      expect(progression['step'], containsPair('value', '5'));
      expect(progression.containsKey('deload'), isFalse);

      // A deload is its own record, made here and picked for the exercise.
      await tester.ensureVisible(find.text('Day 1').last);
      await tester.tap(find.text('Day 1').last);
      await waitFor(tester, find.text('BENCH'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.edit_outlined).first);
      await settle(tester);
      expect(find.widgetWithText(TextField, '5'), findsWidgets);
      await tester.ensureVisible(find.byKey(const ValueKey('new-deload')));
      await tester.tap(find.byKey(const ValueKey('new-deload')));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      expect(
        find.text('After 3 failed workouts, 10 % lighter'),
        findsOneWidget,
      );
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);
      slot = await savedSlot();
      progression = slot['progression']! as Map;
      final deload = await pumped(
        tester,
        profile.call<Map<String, Object?>>('deload show', {
          'deloadId': progression['deload'],
        }),
      );
      expect(deload['after'], 3);
      expect(deload['percent'], '10');
      expect(progression['step'], containsPair('value', '5'));
    } finally {
      await close(tester);
    }
  });

  testWidgets('the equipment informs the weight step and the maximum', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-eqstep-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Upper A'));
      await settle(tester);
      await tester.ensureVisible(find.text('Upper A').last);
      await tester.tap(find.text('Upper A').last);
      await waitFor(tester, find.text('LAT PULLDOWN'));
      await settle(tester);
      // The pulldown runs on the cable stack, which moves in 5 kg steps.
      await tester.tap(find.byIcon(Icons.edit_outlined).at(2));
      await settle(tester);
      await settle(tester);
      expect(
        find.text('Cable tower: smallest step 5 kg, up to 100 kg'),
        findsOneWidget,
      );
      expect(
        find.text(
          '2.5 kg cannot be loaded on Cable tower, whose smallest step is 5 kg.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('step-by')));
      await tester.tap(find.byKey(const ValueKey('step-by')));
      await settle(tester);
      await tester.tap(find.text("The equipment's next setting").last);
      await settle(tester);
      expect(find.textContaining('cannot be loaded'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('equipment-maximum')));
      await settle(tester);
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);
      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'upper-a',
        }),
      );
      final slot = ((saved['definition']! as Map)['slots']! as List)
          .cast<Map>()
          .firstWhere((s) => s['id'] == 'pulldown');
      final progression = slot['progression']! as Map;
      expect(progression['equipmentStep'], isTrue);
      expect(progression['equipmentMaximum'], isTrue);
      expect(progression['deload'], 'after-3-drop-10');
      expect(progression['step'], containsPair('value', '2.5'));
    } finally {
      await close(tester);
    }
  });
  testWidgets('a threshold rule takes its step from the exercise', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-thrstep-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      Map<String, Object?> reps(String n) => {'value': n, 'unit': 'rep'};
      Map<String, Object?> rule({bool staged = false}) => {
        'metric': 'reps',
        'performance': {
          'direction': 'higher',
          'failureLimit': reps('2'),
          'advancementLimit': reps('3'),
        },
        if (staged) ...{
          'deloadAfter': 1,
          'stages': {
            'lever': 'scheme',
            'order': [
              for (final v in ['first', 'second'])
                {
                  'value': v,
                  'failureLimit': reps('2'),
                  'advancementLimit': reps('3'),
                },
            ],
          },
        },
      };
      await profile.write<Object?>('preset publish', {
        'preset': {
          'id': 'ladder',
          'name': 'Ladder',
          'ruleType': 'ordinal',
          'rule': {
            'metric': 'reps',
            'performance': {
              'direction': 'higher',
              'failureLimit': reps('2'),
              'advancementLimit': reps('3'),
            },
            'levels': [
              for (final (id, kg) in [('light', '70'), ('heavy', '75')])
                {
                  'id': id,
                  'targets': {
                    'mass': {'value': kg, 'unit': 'kg'},
                  },
                },
            ],
            'deloadLevel': 'light',
          },
        },
        'expectedRevision': 0,
      });
      for (final (id, name, staged) in [
        ('all-threes', 'Every set at 3 reps', false),
        ('staged-threes', 'Staged threes', true),
      ]) {
        await profile.write<Object?>('preset publish', {
          'preset': {
            'id': id,
            'name': name,
            'ruleType': 'threshold',
            'rule': rule(staged: staged),
          },
          'expectedRevision': 0,
        });
      }
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Upper A'));
      await settle(tester);
      await tester.ensureVisible(find.text('Upper A').last);
      await tester.tap(find.text('Upper A').last);
      await waitFor(tester, find.text('BENCH PRESS'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.edit_outlined).first);
      await settle(tester);
      await settle(tester);
      Future<void> choose(String name) async {
        await tester.ensureVisible(find.text('Progression'));
        await tester.tap(find.byKey(const ValueKey('progression-choice')));
        await settle(tester);
        await tester.tap(find.text(name).last);
        await settle(tester);
      }

      // A level ladder takes only a deload, back to the level it names.
      await choose('Ladder');
      expect(find.byKey(const ValueKey('progression-step')), findsNothing);
      expect(find.byKey(const ValueKey('new-deload')), findsOneWidget);
      expect(find.textContaining('On a level ladder'), findsOneWidget);
      // A staged scheme keeps what follows its last stage: no deload here.
      await choose('Staged threes');
      expect(find.byKey(const ValueKey('progression-step')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-deload')), findsNothing);
      // A plain threshold rule: step, equipment use and deload as for a
      // double progression.
      await choose('Every set at 3 reps');
      expect(find.byKey(const ValueKey('step-by')), findsOneWidget);
      expect(find.byKey(const ValueKey('new-deload')), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('progression-step')),
          matching: find.byType(TextField),
        ),
        '5',
      );
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);
      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'upper-a',
        }),
      );
      expect(saved['revision'], 2);
      final slot = ((saved['definition']! as Map)['slots']! as List)
          .cast<Map>()
          .firstWhere((s) => s['id'] == 'bench');
      final progression = slot['progression']! as Map;
      expect(progression['preset'], {'id': 'all-threes', 'revision': 1});
      expect(progression['step'], containsPair('value', '5'));
      expect(progression['deload'], 'after-3-drop-10');
      expect(progression.containsKey('objective'), isFalse);
    } finally {
      await close(tester);
    }
  });
  testWidgets('a timed exercise with a weight progresses through a time range', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-timerange-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Upper A'));
      await settle(tester);
      await tester.ensureVisible(find.text('Upper A').last);
      await tester.tap(find.text('Upper A').last);
      await waitFor(tester, find.text('BENCH PRESS'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.edit_outlined).first);
      await settle(tester);
      await settle(tester);
      // Time, held with a weight.
      await tester.tap(inSheet(find.text('Time')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('with-weight')));
      await settle(tester);
      // The range of time is typed here; seconds added per workout too.
      await tester.enterText(find.byKey(const ValueKey('duration')), '30');
      await tester.enterText(find.byKey(const ValueKey('duration-to')), '60');
      await settle(tester);
      expect(find.text('Add weight at the top of the range'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('range-step')), '10');
      await settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('progression-step')),
          matching: find.byType(TextField),
        ),
        '4',
      );
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);
      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'upper-a',
        }),
      );
      expect(saved['revision'], 2);
      final slot = ((saved['definition']! as Map)['slots']! as List)
          .cast<Map>()
          .firstWhere((s) => s['id'] == 'bench');
      expect((slot['targets']! as Map).keys.toSet(), {'duration', 'mass'});
      final progression = slot['progression']! as Map;
      expect(progression['step'], containsPair('value', '4'));
      // The clock counts on past the target, so a longer hold is logged.
      expect((slot['timing']! as Map)['overrun'], 'continue');
      final rule = await pumped(
        tester,
        profile.call<Map<String, Object?>>('preset show', {
          'presetId': (progression['preset']! as Map)['id'],
        }),
      );
      final range = (rule['preset']! as Map)['rule']! as Map;
      expect(
        [
          for (final key in ['lower', 'upper', 'step'])
            '${(range[key]! as Map)['value']} ${(range[key]! as Map)['unit']}',
        ],
        ['30 s', '60 s', '10 s'],
      );
    } finally {
      await close(tester);
    }
  });
  testWidgets('a profile with a rule saved the old way still opens', (
    tester,
  ) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-oldrule-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      // As an older version saved it: the step and deload inside the rule.
      final store = await TrainingStore.open('${dir.path}/p.sqlite');
      await store.insertProgressionPresetRevision(
        ProgressionPresetRevision.publish(
          ProgressionPreset.fromJson({
            'id': 'old-double',
            'name': 'Double 8–12 reps, +2.5 kg',
            'ruleType': 'double',
            'rule': {
              'objective': 'reps',
              'lever': 'mass',
              'lower': {'value': '8', 'unit': 'rep'},
              'upper': {'value': '12', 'unit': 'rep'},
              'objectiveStep': {'value': '1', 'unit': 'rep'},
              'leverStep': {'value': '2.5', 'unit': 'kg'},
              'deloadAfter': 3,
              'deloadPercent': '10',
            },
          }),
        ),
      );
      await store.close();
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle(tester);
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await settle(tester);
      await tester.ensureVisible(find.text('New workout'));
      await tester.tap(find.text('New workout'));
      await waitFor(tester, find.text('No exercises yet.'));
      await tester.tap(find.text('Add exercise'));
      await settle(tester);
      await tester.tap(find.text('Tap to choose'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Bench',
      );
      await settle(tester);
      await tester.tap(find.text('New exercise: Bench'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Reps'), '10');
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '80');
      // The old rule can still be chosen; it carries its own step and
      // deload, so the exercise is asked for neither.
      await tester.ensureVisible(find.text('Progression'));
      await tester.tap(find.byKey(const ValueKey('progression-choice')));
      await settle(tester);
      await tester.tap(find.text('Double 8–12 reps, +2.5 kg').last);
      await settle(tester);
      expect(find.byKey(const ValueKey('progression-step')), findsNothing);
      expect(find.byKey(const ValueKey('new-deload')), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Day 1');
      await tester.tap(find.text('Done').last);
      await settle(tester);
      await tester.tap(find.text('Save workout'));
      await settle(tester);
      final saved = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store revision', {
          'templateId': 'day-1',
        }),
      );
      final slot =
          ((saved['definition']! as Map)['slots']! as List).single as Map;
      expect(slot['progression'], {
        'preset': {'id': 'old-double', 'revision': 1},
      });
    } finally {
      await close(tester);
    }
  });
}
