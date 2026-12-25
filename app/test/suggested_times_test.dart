import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/practice.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'reminders_test.dart' show FakeNotifier;

void main() {
  testWidgets('a reminder follows bedtime or the sun', (tester) async {
    final now = DateTime.now();
    late Directory dir;
    late ProfileClient profile;

    Future<void> realTime(int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 100) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<T> pumped<T>(Future<T> future) async {
      T? result;
      var done = false;
      future.then((v) {
        result = v;
        done = true;
      });
      for (var i = 0; i < 100 && !done; i++) {
        await realTime(100);
      }
      return result as T;
    }

    Future<Map<String, Object?>> routine() async =>
        (await pumped(profile.call<List<Object?>>('routine list')))
            .cast<Map<String, Object?>>()
            .singleWhere(
              (r) => (r['action']! as Map)['practiceId'] == 'deep-rest',
            );

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-times-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: now);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(360, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: now));
      await tester.pump(const Duration(milliseconds: 300));
      openPractices(tester.element(find.byType(Scaffold).first), clock: now);
      await waitFor(tester, find.text('Add deep rest'));
      await realTime(300);
      await tester.tap(find.text('Add deep rest'));
      await waitFor(tester, find.byTooltip('Remind me'));
      await realTime(300);

      // Deep rest: an hour before the bedtime of the sleep schedule.
      await tester.tap(find.byTooltip('Remind me'));
      await waitFor(tester, find.text('1 h before bedtime · 22:00'));
      await realTime(300);
      expect(
        find.text('Today 22:00. Bedtime is 23:00, from your sleep schedule.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await realTime(800);
      expect((await routine())['schedule'], {
        'relative': {'anchor': 'bedtime', 'offsetMinutes': -60},
      });

      // Changed to follow the sun, 20 minutes after sunrise.
      await tester.tap(find.byTooltip('Remind me'));
      await waitFor(tester, find.byKey(const ValueKey('when-sunrise')));
      await realTime(500);
      await tester.tap(find.byKey(const ValueKey('when-sunrise')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('anchor-minutes')),
        '20',
      );
      await tester.pump();
      expect(find.textContaining('it moves with the seasons'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await realTime(800);
      expect((await routine())['schedule'], {
        'relative': {'anchor': 'sunrise', 'offsetMinutes': 20},
      });

      // A bedtime past midnight is reminded of that night, not a day early,
      // and still after midnight has passed.
      final r = await routine();
      await pumped(
        profile.write<Object?>('routine save', {
          'routine': {
            for (final e in r.entries)
              if (e.key != 'version') e.key: e.value,
            'schedule': {
              'relative': {'anchor': 'bedtime'},
            },
            'from': '2027-01-01',
          },
          'expectedVersion': r['version'],
        }),
      );
      await pumped(
        profile.write<Object?>('sleep schedule', {
          'schedule': {
            'from': '2027-01-01',
            'sleepAt': '00:30',
            'wakeAt': '08:00',
          },
          'expectedRevision': 1,
        }),
      );
      await tester.runAsync(
        () => ReminderSettings.setEnabled(profile.path, true),
      );
      for (final clock in [
        DateTime(2027, 1, 10, 20),
        DateTime(2027, 1, 11, 0, 10),
      ]) {
        final fake = FakeNotifier();
        await pumped(
          rescheduleReminders(profile, now: clock, days: 2, using: fake),
        );
        expect(
          fake.scheduled
              .where((s) => s.$2 == 'Deep rest')
              .map((s) => s.$1)
              .reduce((a, b) => a.isBefore(b) ? a : b),
          DateTime(2027, 1, 11, 0, 30),
        );
      }
    } finally {
      var closed = false;
      profile.close().then((_) => closed = true);
      for (var i = 0; i < 50 && !closed; i++) {
        await realTime(100);
      }
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
