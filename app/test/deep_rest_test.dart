import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/meditation_audio.dart';
import 'package:bodytmi_app/src/practice.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'meditation_test.dart' show FakeAudio;

void main() {
  final clock = DateTime(2026, 12, 9, 13);

  testWidgets('deep rest: a recording that ends saves itself', (tester) async {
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

    Future<Map<String, Object?>> last() async =>
        (await pumped(profile.call<List<Object?>>('practice sessions'))).last!
            as Map<String, Object?>;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-rest-');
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
      openPractices(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('Add deep rest'));
      await realTime(300);
      await tester.tap(find.text('Add deep rest'));
      await waitFor(tester, find.text('20 min'));
      audio.next = (
        file: 'content://fake/nidra.mp3',
        name: 'nidra.mp3',
        durationMilliseconds: 1200000,
        sha256: null,
      );
      await realTime(300);
      await tester.tap(find.byKey(const ValueKey('add-audio')));
      await waitFor(tester, find.byKey(const ValueKey('track-nidra')));
      await realTime(300);

      // Played to its end: saved with nothing answered, then rated.
      await tester.tap(find.byKey(const ValueKey('track-nidra')));
      await waitFor(tester, find.text('End now'));
      await realTime(1200);
      expect(audio.long!.positionMilliseconds, 0);
      audio.setLong('ended', position: 1200000);
      await waitFor(tester, find.text('Saved. Ratings are optional.'));
      await realTime(300);
      var s = await last();
      expect(s['status'], 'confirmed');
      expect((s['actual']! as Map)['milliseconds'], 1200000);
      expect(s['after'], isNull);
      expect(audio.calls.where((c) => c.startsWith('play')), isEmpty);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('Sleepy'), findsOneWidget);
      await tester.tap(find.text('7').first);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.byKey(const ValueKey('track-nidra')));
      await realTime(300);
      s = await last();
      expect(s['after'], {'calm': 7});

      // Ending early still asks.
      await tester.tap(find.byKey(const ValueKey('track-nidra')));
      await waitFor(tester, find.text('End now'));
      await realTime(1200);
      await realTime(1200);
      audio.setLong('playing', position: 60000);
      await realTime(1500);
      await tester.tap(find.text('End now'));
      await waitFor(tester, find.text('Save 1:00'));
      expect((await last())['status'], 'active');
      await tester.tap(find.text('Save 1:00'));
      await waitFor(tester, find.byKey(const ValueKey('track-nidra')));
      await realTime(300);

      // The phone closed the app while the recording played out: its clock
      // is still marked running, and the player knows it reached the end.
      final c = await pumped(
        profile.call<Map<String, Object?>>('practice start', {
          'id': 'closed',
          'practiceId': 'deep-rest',
          'at': '2027-01-09T14:00:00+01:00',
          'trackId': 'nidra',
        }),
      );
      final timer = c['clock']! as Map;
      await pumped(
        profile.call<Map<String, Object?>>('timer resume', {
          'id': timer['id'],
          'expectedVersion': timer['version'],
          'ownerId': 'gone',
          'at': '2027-01-09T14:00:00+01:00',
        }),
      );
      audio.long = (
        tag: 'practice:closed',
        title: '',
        state: 'ended',
        positionMilliseconds: 1200000,
        remainingMilliseconds: null,
      );
      openPracticeRun(tester.element(find.byType(Scaffold).last), 'closed');
      await waitFor(tester, find.text('Saved. Ratings are optional.'));
      s = await last();
      expect(s['status'], 'confirmed');
      expect((s['actual']! as Map)['milliseconds'], 1200000);
      await realTime(300);
      await tester.tap(find.text('Close'));
      await waitFor(tester, find.byKey(const ValueKey('track-nidra')));
      await realTime(600);

      // What is asked and saved is a choice.
      await tester.tap(find.byTooltip('Bells, ratings and saving').last);
      await waitFor(tester, find.byKey(const ValueKey('save-when-done')));
      await realTime(400);
      await tester.tap(find.byKey(const ValueKey('ask-never')));
      await tester.tap(find.byKey(const ValueKey('save-when-done')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-bells')));
      await realTime(800);
      final p =
          (await pumped(
                profile.call<Map<String, Object?>>('practice show', {
                  'practiceId': 'deep-rest',
                }),
              ))['practice']!
              as Map;
      expect(p['ratings'], isNull);
      expect(p['saveWhenDone'], isNull);
    } finally {
      meditationAudio = SilentAudio();
      await pumped(profile.close().then((_) => true));
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
