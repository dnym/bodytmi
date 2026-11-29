import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  testWidgets('edit a workout, make a new one, refuse an advanced one', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    Future<T> pumped<T>(Future<T> future) async {
      T? result;
      Object? error;
      var done = false;
      future.then(
        (v) {
          result = v;
          done = true;
        },
        onError: (Object e) {
          error = e;
          done = true;
        },
      );
      for (var i = 0; i < 200 && !done; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (error != null) throw error!;
      return result as T;
    }

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<Map<String, Object?>> definition(String id) async =>
        (await pumped(
              profile.call<Map<String, Object?>>('store revision', {
                'templateId': id,
              }),
            ))['definition']!
            as Map<String, Object?>;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-workouts-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      final advanced = jsonDecode(
        File('../examples/structures-practice.json').readAsStringSync(),
      ) as Map<String, Object?>;
      await profile.write('store publish', {
        'definition': advanced['definition'],
        'expectedRevision': 0,
      });
    });
    try {
      final before = await definition('upper-a');
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Upper A'));
      await settle();
      expect(find.text('YOUR WORKOUTS'), findsOneWidget);

      // An advanced workout is not opened.
      await tester.ensureVisible(
        find.text('Superset, drop set, circuit, cluster and rest-pause'),
      );
      await tester.tap(
        find.text('Superset, drop set, circuit, cluster and rest-pause'),
      );
      await settle();
      expect(find.text('Not editable in the app'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle();

      // Edit Upper A: five bench sets become four.
      await tester.ensureVisible(find.text('Upper A').last);
      await tester.tap(find.text('Upper A').last);
      await waitFor(tester, find.textContaining('Work · 5 ×'));
      await settle();
      await tester.tap(find.textContaining('Work · 5 ×'));
      await settle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Number of sets'),
        '4',
      );
      await tester.tap(find.text('Done'));
      await settle();
      expect(find.textContaining('Work · 4 ×'), findsOneWidget);
      await tester.tap(find.text('Save workout'));
      await waitFor(tester, find.text('Workout saved (revision 2)'));
      final after = await definition('upper-a');
      expect(after['slots'], before['slots']);
      final bench = ((after['plan']! as Map)['children']! as List).first as Map;
      expect(bench['count'], 4);
      expect(
        ((before['plan']! as Map)['children']! as List).skip(1),
        ((after['plan']! as Map)['children']! as List).skip(1),
      );
      await settle();

      // A new workout with a new exercise and a warm-up.
      await tester.ensureVisible(find.text('New workout'));
      await tester.tap(find.text('New workout'));
      await waitFor(tester, find.text('No exercises yet.'));
      await settle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Arms');
      await tester.tap(find.text('Add exercise'));
      await settle();
      await tester.tap(find.text('Tap to choose'));
      await settle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Cable curl',
      );
      await settle();
      await tester.tap(find.text('New exercise: Cable curl'));
      await settle();
      await tester.enterText(find.widgetWithText(TextField, 'Reps'), '12');
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '15');
      await tester.tap(find.text('Done'));
      await settle();
      expect(find.text('CABLE CURL'), findsOneWidget);
      await tester.tap(find.text('Add sets'));
      await settle();
      await tester.tap(find.text('Work').last);
      await settle();
      await tester.tap(find.text('Warm-up').last);
      await settle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Number of sets'),
        '1',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '7.5');
      await tester.tap(find.text('Done'));
      await settle();
      expect(find.textContaining('Warm-up · 1 ×'), findsOneWidget);

      // Work sets: 8–12 reps, each side, 90–120 s between them.
      await tester.tap(find.textContaining('Work · 3 ×'));
      await settle();
      await tester.tap(find.text('Range'));
      await settle();
      await tester.enterText(find.widgetWithText(TextField, 'From'), '8');
      await tester.enterText(find.widgetWithText(TextField, 'To'), '12');
      await tester.tap(find.text('Each side'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Rest between sets (seconds)'),
        '90',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Up to (s)').first,
        '120',
      );
      await tester.tap(find.text('Done'));
      await settle();
      expect(
        find.textContaining(
          '8–12 reps · 15 kg · each side · rest 1 min 30 s–2 min',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Save workout'));
      await waitFor(tester, find.text('Workout saved (revision 1)'));

      final arms = await definition('arms');
      expect(arms['name'], 'Arms');
      final slot = (arms['slots']! as List).single as Map;
      expect(slot['exercise'], 'cable-curl');
      expect(slot['targets'], {
        'reps': {
          'value': '12',
          'unit': 'rep',
          'entered': {'value': '12', 'unit': 'rep'},
        },
        'mass': {
          'value': '15',
          'unit': 'kg',
          'entered': {'value': '15', 'unit': 'kg'},
        },
      });
      final groups =
          (((arms['plan']! as Map)['children']! as List).single
                  as Map)['children']!
              as List;
      expect(groups.length, 3); // work, rest, warm-up
      final work = groups.first as Map;
      expect(work['restBetweenMaxSeconds'], 120);
      final sides = ((work['child'] as Map)['children'] as List)
          .map((e) => (e as Map)['side'])
          .toList();
      expect(sides, ['left', 'right']);
      expect(
        ((((work['child'] as Map)['children'] as List).first
                as Map)['objectives']
            as Map)['reps'],
        containsPair('mode', 'range'),
      );
      expect(
        (((groups.last as Map)['child'] as Map)['targets'] as Map)['mass'],
        containsPair('value', '7.5'),
      );
      final exercises = await pumped(
        profile.call<List<Object?>>('exercise list'),
      );
      expect(
        exercises.any(
          (r) => ((r! as Map)['exercise'] as Map)['id'] == 'cable-curl',
        ),
        isTrue,
      );
    } finally {
      await pumped(profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('Swedish editor sheets fit at 360 px', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-workouts-sv-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await settle();
      await tester.ensureVisible(find.text('Upper A').last);
      await tester.tap(find.text('Upper A').last);
      await settle();
      expect(find.text('Redigera pass'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.textContaining('Arbetsset · 5 ×').first);
      await settle();
      expect(find.text('Antal set'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Klar'));
      await settle();
      await tester.ensureVisible(find.text('Lägg till övning'));
      await tester.tap(find.text('Lägg till övning'));
      await settle();
      expect(find.text('Reps och vikt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      appLanguage.value = AppLanguage.phone;
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await profile.close();
        await dir.delete(recursive: true);
      });
    }
  });
}
