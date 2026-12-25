import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart';
import 'package:bodytmi_app/src/goals.dart';
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/l10n/strings_en.dart';
import 'package:bodytmi_app/src/l10n/strings_sv.dart';
import 'package:bodytmi_app/src/measure_reminder.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'reminders_test.dart' show FakeNotifier;

void main() {
  test('schedules read as words in both languages', () {
    final en = StringsEn(), sv = StringsSv();
    final weekly = {
      'weekdays': [7],
      'at': '08:00',
    };
    expect(scheduleText(en, weekly), 'Sundays · 08:00');
    expect(scheduleText(sv, weekly), 'Söndagar · 08:00');
    final interval = {
      'weekdays': [7],
      'every': {'count': 4, 'unit': 'week'},
      'relative': {'anchor': 'wake', 'offsetMinutes': 30},
    };
    expect(
      scheduleText(en, interval),
      'Every 4 weeks, Sunday · 30 min after waking',
    );
    expect(sv.everyInterval(2, 'month'), 'Varannan månad');
    expect(sv.everyInterval(3, 'week'), 'Var 3:e vecka');
    expect(sv.everyInterval(12, 'month'), 'Var 12:e månad');
    expect(sv.everyInterval(22, 'week'), 'Var 22:a vecka');
  });

  test('a schedule survives editing', () {
    for (final schedule in <Map<String, Object?>>[
      {'at': '08:00'},
      {
        'weekdays': [1, 4],
        'at': '07:30',
        'windowMinutes': 60,
      },
      {
        'every': {'count': 3, 'unit': 'month'},
        'at': '08:00',
      },
      {
        'relative': {'anchor': 'bedtime', 'offsetMinutes': -30},
      },
      {},
    ]) {
      final draft = ScheduleDraft.of(schedule);
      expect(draft.read(StringsEn()).schedule, schedule);
      draft.dispose();
    }
  });

  testWidgets('a waist reminder is set, stays due and is logged from a tap', (
    tester,
  ) async {
    // Tuesday 17 November; the reminder starts then, due on Sundays.
    final set = DateTime(2026, 11, 17, 7);
    final monday = DateTime(2026, 11, 23, 7);
    late Directory dir;
    late ProfileClient profile;
    final fake = FakeNotifier();
    notifier = fake;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-measure-remind-');
      await buildDemoProfile(
        '${dir.path}/p.sqlite',
        now: DateTime(2026, 11, 18, 9, 30),
      );
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      await ReminderSettings.setEnabled(profile.path, true);
    });
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<List<Object?>> routines() async => (await pumped(
      tester,
      profile.call<List<Object?>>('routine list'),
    )).where((r) => at(r, ['action', 'measure']) == 'circumference').toList();
    try {
      await tester.binding.setSurfaceSize(const Size(400, 1400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: set));
      await settle();
      await tester.tap(find.text('Body').last);
      await settle();
      await tester.tap(find.byTooltip('Log body'));
      await settle();
      await tester.tap(find.text('Measurements'));
      await settle();
      final bell = find.byKey(
        const ValueKey('remind-circumference;site=waist'),
      );
      await tester.ensureVisible(bell);
      await tester.tap(bell);
      await settle();
      // Sundays at 08:00 unless changed.
      expect(find.text('Stays due until you log it or skip it.'), findsOne);
      await tester.tap(find.text('Save').last);
      await settle();
      expect(find.text('Sundays · 08:00 · next 22 Nov'), findsOneWidget);
      expect(at((await routines()).single, ['action', 'attributes']), {
        'site': 'waist',
      });

      // Sunday passed unlogged: due again on Monday, with the weigh-in at
      // the same time in one reminder.
      await pumped(
        tester,
        profile.write<Object?>('routine save', {
          'routine': {
            'id': 'hip',
            'name': 'Log hip',
            'action': {
              'kind': 'observation',
              'measure': 'circumference',
              'attributes': {'site': 'hip'},
            },
            'schedule': {
              'every': {'count': 4, 'unit': 'week'},
              'at': '08:00',
            },
            'from': '2026-11-23',
          },
          'expectedVersion': 0,
        }),
      );
      await pumped(tester, rescheduleReminders(profile, now: monday));
      final i = fake.scheduled.indexWhere((x) => x.$2 == 'Time to measure');
      expect(fake.scheduled[i].$1, DateTime(2026, 11, 23, 8));
      expect(fake.scheduled[i].$3, contains('Log waist'));
      expect(fake.scheduled[i].$3, contains('Log hip'));

      // Tapping it opens one sheet; the waist is logged, the hip skipped.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: monday));
      await settle();
      tappedReminder.value = fake.payloads[i];
      await waitFor(tester, find.text('Time to measure'));
      await settle();
      await tester.tap(
        find.byKey(const ValueKey('skip-circumference;site=hip')),
      );
      await settle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('due-circumference;site=waist')),
          matching: find.byType(TextField),
        ),
        '84.5',
      );
      await tester.tap(find.text('Save'));
      await settle();
      expect(find.text('Time to measure'), findsNothing);
      final next = await pumped(
        tester,
        profile.call<Map<String, Object?>>('routine next', {
          'date': '2026-11-23',
        }),
      );
      expect({
        for (final r in next['routines']! as List)
          (r as Map)['routineId']: r['next'],
      }, containsPair('hip', '2026-12-21'));

      // Next month's hip reminder is already set, beyond the week.
      await pumped(tester, rescheduleReminders(profile, now: monday));
      expect(
        fake.scheduled,
        contains((DateTime(2026, 12, 21, 8), 'Log hip', 'Due 08:00')),
      );
      // The waist is done today and asked for again on Sunday.
      expect(
        [
          for (final x in fake.scheduled)
            if (x.$2 == 'Log waist') x.$1,
        ],
        [DateTime(2026, 11, 29, 8)],
      );
      await settle();
    } finally {
      await tester.pumpWidget(const SizedBox());
      await settle();
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  testWidgets('a measurement routine is added in Swedish on a small phone', (
    tester,
  ) async {
    final clock = DateTime(2026, 11, 18, 9, 30);
    late Directory dir;
    late ProfileClient profile;
    notifier = FakeNotifier();
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-measure-sv-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
    }

    appLanguage.value = AppLanguage.swedish;
    try {
      await tester.binding.setSurfaceSize(const Size(360, 1600));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openGoals(tester.element(find.byType(Scaffold).first), clock: clock);
      await settle();
      await tester.tap(find.text('Rutiner').last);
      await settle();
      await tester.tap(find.text('Lägg till rutin'));
      await settle();
      await tester.tap(find.byKey(const ValueKey('routine-observation')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('routine-item')));
      await settle();
      await tester.tap(find.text('Kroppsfett').last);
      await settle();
      await tester.tap(find.byKey(const ValueKey('repeat-month')));
      await settle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('interval')),
          matching: find.byType(TextField),
        ),
        '2',
      );
      await tester.tap(find.byKey(const ValueKey('weekday-7')));
      await settle();
      await tester.tap(find.text('Spara').last);
      await settle();
      final routine =
          (await pumped(tester, profile.call<List<Object?>>('routine list')))
              .cast<Map<String, Object?>>()
              .singleWhere((r) => r['name'] == 'Logga kroppsfett');
      expect(routine['schedule'], {
        'weekdays': [7],
        'every': {'count': 2, 'unit': 'month'},
        'at': '08:00',
      });
      await waitFor(tester, find.textContaining('Varannan månad, söndag'));
    } finally {
      appLanguage.value = AppLanguage.phone;
      await tester.pumpWidget(const SizedBox());
      await settle();
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
