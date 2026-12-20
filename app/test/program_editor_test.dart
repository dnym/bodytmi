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
  late Directory dir;
  late ProfileClient profile;

  Future<void> open(WidgetTester tester) async {
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-programs-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
  }

  Future<void> close(WidgetTester tester) async {
    // Let commands started by the screens finish before closing.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
      await profile.close();
      await dir.delete(recursive: true);
    });
  }

  Future<T> pumped<T>(WidgetTester tester, Future<T> future) async {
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

  Future<void> realSettle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('update a program to new workout revisions and its run, then '
      'make a new program', (tester) async {
    await open(tester);
    try {
      // Upper A gets a revision 2 (four bench sets).
      await tester.runAsync(() async {
        final upper = await profile.call<Map<String, Object?>>(
          'store revision',
          {'templateId': 'upper-a'},
        );
        final def = upper['definition']! as Map<String, Object?>;
        final plan = def['plan']! as Map<String, Object?>;
        final children = [...plan['children']! as List];
        children[0] = <String, Object?>{
          ...(children[0] as Map).cast<String, Object?>(),
          'count': 4,
        };
        await profile.write('store publish', {
          'definition': {
            ...def,
            'plan': {...plan, 'children': children},
          },
          'expectedRevision': 1,
        });
      });
      await tester.binding.setSurfaceSize(const Size(480, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(
        tester.element(find.byType(Scaffold).first),
        clock: clock,
      );
      await waitFor(tester, find.text('Upper/Lower'));
      await settle(tester);

      await tester.tap(find.text('Upper/Lower'));
      await waitFor(
        tester,
        find.textContaining('The workout has changed since'),
      );
      await settle(tester);
      await tester.tap(find.text('Use the latest workout revisions (1 day)'));
      await settle(tester);
      expect(
        find.textContaining('The workout has changed since'),
        findsNothing,
      );
      await tester.tap(find.text('Save program'));
      await waitFor(tester, find.text('Update running programs?'));
      await tester.tap(find.text('Update'));
      await waitFor(tester, find.text('Program saved (revision 2)'));
      final run = await pumped(
        tester,
        profile.call<Map<String, Object?>>('run show', {'runId': 'strength'}),
      );
      expect((run['program']! as Map)['revision'], 2);
      final days =
          (((run['program']! as Map)['definition'] as Map)['plan']
                  as Map)['children']
              as List;
      expect([for (final d in days) (d as Map)['revision']], [2, 1]);
      expect((days.first as Map)['label'], 'Upper A');
      await settle(tester);

      // A new two-day program.
      await tester.ensureVisible(find.text('New program'));
      await tester.tap(find.text('New program'));
      await waitFor(tester, find.text('No days yet.'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Full body',
      );
      for (final (workout, label) in [('Upper A', ''), ('Lower A', 'Legs')]) {
        await tester.tap(find.text('Add day'));
        await settle(tester);
        await tester.tap(find.widgetWithText(InputDecorator, 'Workout'));
        await settle(tester);
        await tester.tap(find.text(workout).last);
        await settle(tester);
        if (label.isNotEmpty) {
          await tester.enterText(
            find.widgetWithText(TextField, 'Day name (optional)'),
            label,
          );
        }
        await tester.tap(find.text('Done'));
        await settle(tester);
      }
      expect(find.text('Legs'), findsOneWidget);
      await tester.tap(find.text('Save program'));
      await waitFor(tester, find.text('Program saved (revision 1)'));
      final shown = await pumped(
        tester,
        profile.call<Map<String, Object?>>('program show', {
          'programId': 'full-body',
        }),
      );
      final plan = (shown['definition']! as Map)['plan']! as Map;
      expect(plan['children'], [
        {
          'id': 'upper-a',
          'type': 'day',
          'templateId': 'upper-a',
          'revision': 2,
        },
        {
          'id': 'legs',
          'type': 'day',
          'label': 'Legs',
          'templateId': 'lower-a',
          'revision': 1,
        },
      ]);
    } finally {
      await close(tester);
    }
  });

  testWidgets('a day made with a new workout, written from the program', (
    tester,
  ) async {
    await open(tester);
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(
        tester.element(find.byType(Scaffold).first),
        clock: clock,
      );
      await waitFor(tester, find.text('New program'));
      await realSettle(tester);
      await tester.ensureVisible(find.text('New program'));
      await tester.tap(find.text('New program'));
      await waitFor(tester, find.text('No days yet.'));
      await realSettle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Pulls');
      // The workout is written without leaving the program.
      await tester.tap(find.byKey(const ValueKey('day-new-workout')));
      await waitFor(tester, find.text('No exercises yet.'));
      await realSettle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Pull day',
      );
      await tester.tap(find.text('Add exercise'));
      await realSettle(tester);
      await tester.tap(find.text('Tap to choose'));
      await realSettle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search or name a new exercise'),
        'Rope row',
      );
      await realSettle(tester);
      await tester.tap(find.text('New exercise: Rope row'));
      await realSettle(tester);
      await tester.enterText(find.byKey(const ValueKey('reps')), '8');
      await tester.enterText(find.widgetWithText(TextField, 'Weight'), '40');
      await tester.tap(find.text('Done').last);
      await realSettle(tester);
      await tester.tap(find.text('Save workout'));
      await waitFor(tester, find.text('Save program'));
      await realSettle(tester);
      // Saved, it is the program's next day.
      expect(find.text('Pull day'), findsOneWidget);
      await tester.tap(find.text('Save program'));
      await waitFor(tester, find.text('Program saved (revision 1)'));
      final shown = await pumped(
        tester,
        profile.call<Map<String, Object?>>('program show', {
          'programId': 'pulls',
        }),
      );
      final plan = (shown['definition']! as Map)['plan']! as Map;
      expect(
        [
          for (final d in plan['children']! as List)
            ((d as Map)['templateId'], d['revision']),
        ],
        [('pull-day', 1)],
      );
    } finally {
      await close(tester);
    }
  });

  testWidgets('Swedish program editor fits at 360 px', (tester) async {
    await open(tester);
    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(
        tester.element(find.byType(Scaffold).first),
        clock: clock,
      );
      await waitFor(tester, find.text('Upper/Lower'));
      await realSettle(tester);
      await tester.tap(find.text('Upper/Lower'));
      await waitFor(tester, find.text('DAGAR'));
      await realSettle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Upper A').first);
      await realSettle(tester);
      expect(find.text('Dagens namn (valfritt)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await close(tester);
      appLanguage.value = AppLanguage.phone;
    }
  });
}
