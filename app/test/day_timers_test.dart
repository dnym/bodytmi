import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/day_timers.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'reminders_test.dart' show FakeNotifier;

final class FakeChimer implements Chimer {
  List<Chime> chimes = const [];
  @override
  Future<void> replaceChimes(List<Chime> next) async => chimes = next;
  String get summary => [
    for (final c in chimes)
      '${c.at.toLocal().hour}:${'${c.at.toLocal().minute}'.padLeft(2, '0')} '
          '${c.title} ${c.sound}',
  ].join(', ');
}

void main() {
  var now = DateTime(2026, 12, 28, 8);
  testWidgets('day timers: build, start, skip, pause and mute', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    final chimes = FakeChimer();
    final (oldNotifier, oldChimer) = (notifier, chimer);
    notifier = FakeNotifier();
    chimer = chimes;
    dayTimerClock = () => now;

    Future<void> realTime(int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 100) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-day-timers-');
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
      openDayTimers(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Start from a work day example'));
      await realTime(300);

      // The example, with a coffee break added to the end of the day.
      await tester.tap(find.text('Start from a work day example'));
      await waitFor(tester, find.text('Ends at 17:00'));
      await realTime(300);
      expect(find.text('12:00–13:00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('add-timer-0-0')));
      await waitFor(tester, find.byKey(const ValueKey('part-name')));
      await realTime(300);
      await tester.enterText(find.byKey(const ValueKey('part-name')), 'Coffee');
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('part-minutes')),
          matching: find.byType(TextField),
        ),
        '15',
      );
      await tester.pump();
      await tester.tap(find.text('Done'));
      await waitFor(tester, find.text('Ends at 17:15'));
      await realTime(300);
      await tester.tap(find.byKey(const ValueKey('save-day-timer')));
      await waitFor(tester, find.text('Start'));
      await realTime(400);
      expect(
        find.text(
          '(Sit 45 min, Stand 15 min) for 4 h, Lunch 1 h, '
          '(Sit 45 min, Stand 15 min) for 4 h, Coffee 15 min',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Start'));
      await waitFor(tester, find.text('45:00'));
      await realTime(300);
      expect(chimes.chimes, hasLength(19));
      expect(
        chimes.summary,
        startsWith('8:00 Sit none, 8:45 Stand bell, 9:00 Sit bell'),
      );
      expect(chimes.summary, endsWith('17:15 Work day is over bell'));
      expect(chimes.chimes.first.body, 'until 08:45 · then Stand');

      // Lunch now: the rest of the morning goes, the day ends earlier.
      now = DateTime(2026, 12, 28, 11, 30);
      await realTime(1500);
      expect(find.text('Skip rest of Morning'), findsOneWidget);
      await tester.tap(find.text('Skip rest of Morning'));
      await waitFor(tester, find.text('1:00:00'));
      await realTime(300);
      expect(chimes.summary, startsWith('11:30 Lunch none, 12:30 Sit bell'));
      expect(chimes.summary, contains('16:45 Work day is over'));

      // Paused: no chimes; resumed later, everything has moved.
      await tester.tap(find.text('Pause'));
      await waitFor(tester, find.text('Resume'));
      await realTime(300);
      expect(chimes.chimes, isEmpty);
      now = DateTime(2026, 12, 28, 11, 40);
      await tester.tap(find.text('Resume'));
      await waitFor(tester, find.text('Pause'));
      await realTime(300);
      expect(chimes.summary, startsWith('11:40 Lunch none, 12:40 Sit bell'));

      await tester.tap(find.text('Mute'));
      await waitFor(tester, find.text('Unmute'));
      await realTime(300);
      expect(chimes.summary, isNot(contains('bell')));

      // Shown on Today while it runs.
      await tester.tap(find.byType(BackButton));
      await waitFor(tester, find.text('WORK DAY'));
      await realTime(1500);
      expect(
        find.descendant(
          of: find.byType(DayTimerCard),
          matching: find.text('Lunch'),
        ),
        findsOneWidget,
      );

      openDayTimers(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Stop'));
      await realTime(400);
      await tester.tap(find.text('Stop'));
      await realTime(800);
      expect(find.text('Stop'), findsNothing);
      expect(chimes.chimes, isEmpty);
    } finally {
      notifier = oldNotifier;
      chimer = oldChimer;
      dayTimerClock = DateTime.now;
      var closed = false;
      profile.close().then((_) => closed = true);
      for (var i = 0; i < 50 && !closed; i++) {
        await realTime(100);
      }
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
