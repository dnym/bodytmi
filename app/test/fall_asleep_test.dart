import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/meditation_audio.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/sleep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'meditation_test.dart' show FakeAudio;

void main() {
  final clock = DateTime(2026, 12, 9, 22, 30);

  testWidgets('fall asleep: own audio, a sleep timer and the night it played', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    final audio = FakeAudio();
    meditationAudio = audio;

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

    Future<List<Object?>> plays() =>
        pumped(profile.call<List<Object?>>('sleep plays'));

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-asleep-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(360, 3200));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openSleep(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('FALL ASLEEP'));
      await realTime(400);
      // Nothing linked yet: no timer to choose.
      expect(find.text('Stop after'), findsNothing);

      audio.next = (
        file: 'content://fake/rain.mp3',
        name: 'rain.mp3',
        durationMilliseconds: 600000,
        sha256: null,
      );
      await tester.tap(find.byKey(const ValueKey('add-sleep-audio')));
      await waitFor(tester, find.text('10:00'));
      await realTime(300);
      await tester.tap(find.byKey(const ValueKey('sleep-timer-45')));
      await waitFor(tester, find.textContaining('Repeats if'));
      await realTime(300);

      await tester.tap(find.byKey(const ValueKey('track-rain')));
      await waitFor(tester, find.text('Stops in 45:00'));
      expect(audio.calls, ['long rain.mp3 at 0 delay 0 stop 2700000']);
      await realTime(600);
      final play = (await plays()).single! as Map<String, Object?>;
      expect(play['title'], 'rain.mp3');
      expect(play['timerMinutes'], 45);
      expect(play['night'], '2026-12-10');
      await waitFor(tester, find.textContaining('22:30: rain.mp3'));
      await realTime(300);

      await tester.tap(find.byTooltip('Pause'));
      await waitFor(tester, find.byTooltip('Resume'));
      await tester.tap(find.byTooltip('Resume'));
      await waitFor(tester, find.byTooltip('Pause'));

      // Leaving the screen does not stop it.
      await tester.tap(find.byType(BackButton));
      await realTime(600);
      expect(audio.long!.state, 'playing');
      openSleep(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.byTooltip('Stop'));
      await realTime(400);
      await tester.tap(find.byTooltip('Stop'));
      await realTime(300);
      expect(audio.long!.state, 'stopped');
      expect(find.byKey(const ValueKey('sleep-playing')), findsNothing);

      // A try-out can be taken back.
      await tester.tap(find.byTooltip('Remove'));
      await realTime(600);
      expect(await plays(), isEmpty);
    } finally {
      meditationAudio = SilentAudio();
      await pumped(profile.close().then((_) => true));
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
