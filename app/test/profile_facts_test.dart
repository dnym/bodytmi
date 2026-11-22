import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/diet_plan.dart';
import 'package:bodytmi_app/src/practice.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/profile_facts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  final clock = DateTime(2026, 11, 22, 9, 30);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<(Directory, ProfileClient)> open(
    WidgetTester tester, {
    required bool demo,
  }) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-facts-');
      if (demo) await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    await tester.binding.setSurfaceSize(const Size(480, 3000));
    await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
    await tester.pump(const Duration(milliseconds: 300));
    return (dir, profile);
  }

  Future<void> close(
    WidgetTester tester,
    Directory dir,
    ProfileClient profile,
  ) async {
    await settle(tester);
    await pumped(tester, profile.close());
    await tester.runAsync(() => dir.delete(recursive: true));
  }

  testWidgets('enter sex, birth date, height and location', (tester) async {
    final (dir, profile) = await open(tester, demo: false);
    try {
      openProfileFacts(
        tester.element(find.byType(Scaffold).first),
        clock: clock,
      );
      await waitFor(tester, find.text('Choose birth date'));
      await tester.tap(find.text('Male'));
      await tester.tap(find.text('Choose birth date'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, '04/02/1988');
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('2 April 1988 · 38 years'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Height'), '181,5');
      await tester.enterText(
        find.widgetWithText(TextField, 'Latitude'),
        '59,3293',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Longitude'),
        '18.0686',
      );
      // The time zone is picked from the zone database by searching.
      await tester.enterText(
        find.widgetWithText(TextField, 'Time zone'),
        'stockh',
      );
      await settle(tester);
      await tester.tap(find.text('Europe/Stockholm'));
      await settle(tester);
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.text('Saved.'));

      final shown = await pumped(
        tester,
        profile.call<Map<String, Object?>>('profile show'),
      );
      expect(shown['profile'], {
        'sex': 'male',
        'birthDate': '1988-04-02',
        'location': {
          'latitude': '59.3293',
          'longitude': '18.0686',
          'timeZone': 'Europe/Stockholm',
        },
      });
      final height = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {'measure': 'height'}),
      );
      expect((height.single! as Map)['observation'], {
        'id': 'height-2026-11-22',
        'measure': 'height',
        'value': {'value': '181.5', 'unit': 'cm'},
        'date': '2026-11-22',
        'contentVersion': 1,
      });

      // Saving again unchanged records no second height.
      await waitFor(tester, find.textContaining('Recorded 22 November 2026'));
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(
        await pumped(
          tester,
          profile.call<List<Object?>>('observation list', {
            'measure': 'height',
          }),
        ),
        hasLength(1),
      );
    } finally {
      await close(tester, dir, profile);
    }
  });

  testWidgets('estimate the activity factor from work and leisure', (
    tester,
  ) async {
    final (dir, profile) = await open(tester, demo: false);
    try {
      showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold).first),
        isScrollControlled: true,
        builder: (_) => MethodSheet(today: clock),
      );
      await waitFor(tester, find.text('Estimate from work and leisure'));
      await settle(tester);
      await tester.tap(find.text('Estimate from work and leisure'));
      await waitFor(tester, find.text('At work or school'));
      FilledButton use() =>
          tester.widget(find.widgetWithText(FilledButton, 'Use'));
      expect(use().onPressed, isNull);
      await tester.tap(
        find.byKey(const ValueKey('At work or school/very-light')),
      );
      await tester.tap(find.byKey(const ValueKey('In leisure time/active')));
      await waitFor(tester, find.text('1.7'));
      await tester.tap(find.widgetWithText(FilledButton, 'Use'));
      await settle(tester);
      expect(
        find.widgetWithText(TextField, 'Activity factor (1–3)'),
        findsOneWidget,
      );
      expect(find.text('1.7'), findsOneWidget);
    } finally {
      await close(tester, dir, profile);
    }
  });

  testWidgets('change box breathing timing', (tester) async {
    final (dir, profile) = await open(tester, demo: true);
    try {
      openPractices(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('Change timing'));
      await tester.tap(find.text('Change timing'));
      await waitFor(tester, find.text('4 s per side · one breath 16 s'));
      final slider = tester.getRect(find.byKey(const ValueKey('box-seconds')));
      // 2–20 s over the slider width: the far right end is 20 s.
      await tester.tapAt(Offset(slider.right - 2, slider.center.dy));
      await settle(tester);
      expect(find.text('20 s per side · one breath 80 s'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await waitFor(tester, find.text('Box breathing (20 s per side)'));
      final revisions = await pumped(
        tester,
        profile.call<List<Object?>>('practice list'),
      );
      final box = revisions.cast<Map>().singleWhere(
        (r) => (r['practice'] as Map)['id'] == 'box-breathing',
      );
      expect(box['revision'], 2);
    } finally {
      await close(tester, dir, profile);
    }
  });

  testWidgets('hidden screens reload only when they show again', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-loader-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    final loads = [0, 0];
    var index = 0;
    late StateSetter setIndex;
    Widget loader(int i) => ProfileLoader<int>(
      load: (p) async => ++loads[i],
      builder: (_, n) => Text('$i:$n'),
    );
    try {
      await tester.pumpWidget(
        ProfileScope(
          profile: profile,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (context, set) {
                setIndex = set;
                return IndexedStack(
                  index: index,
                  children: [loader(0), loader(1)],
                );
              },
            ),
          ),
        ),
      );
      await settle(tester);
      expect(loads, [1, 1]);
      await pumped(
        tester,
        profile.write('sleep mark', {
          'date': '2026-11-20',
          'status': 'complete',
        }),
      );
      await settle(tester);
      expect(loads, [2, 1]);
      setIndex(() => index = 1);
      await settle(tester);
      expect(loads, [2, 2]);
    } finally {
      await close(tester, dir, profile);
    }
  });
}
