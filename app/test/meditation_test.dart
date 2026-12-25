import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/meditation_audio.dart';
import 'package:bodytmi_app/src/practice.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;

/// Records what would play; a linked file is readable unless [missing].
final class FakeAudio extends SilentAudio {
  final calls = <String>[];
  final missing = <String>{};
  LinkedAudio? next;
  bool screenOn = false;

  @override
  Future<LinkedAudio?> pick() async => next;
  @override
  Future<int?> probe(String file) async =>
      missing.contains(file) ? null : 1532000;
  @override
  Future<bool> play(
    String player,
    String file, {
    int positionMilliseconds = 0,
  }) async {
    calls.add('play $player ${file.split('/').last} $positionMilliseconds');
    return true;
  }

  @override
  Future<void> pause(String player) async => calls.add('pause $player');
  @override
  Future<void> stop(String player) async => calls.add('stop $player');

  /// The long file; tests move its position and state by hand.
  LongAudio? long;
  void setLong(String state, {int? position}) => long = (
    tag: long!.tag,
    title: long!.title,
    state: state,
    positionMilliseconds: position ?? long!.positionMilliseconds,
    remainingMilliseconds: long!.remainingMilliseconds,
  );

  @override
  Future<bool> startLong(
    String tag,
    String file, {
    required String title,
    int positionMilliseconds = 0,
    int delayMilliseconds = 0,
    int? stopAfterMilliseconds,
  }) async {
    calls.add(
      'long ${file.split('/').last} at $positionMilliseconds '
      'delay $delayMilliseconds stop $stopAfterMilliseconds',
    );
    long = (
      tag: tag,
      title: title,
      state: 'playing',
      positionMilliseconds: delayMilliseconds > 0
          ? -delayMilliseconds
          : positionMilliseconds,
      remainingMilliseconds: stopAfterMilliseconds,
    );
    return true;
  }

  @override
  Future<LongAudio?> longStatus() async => long;
  @override
  Future<void> pauseLong(String tag) async {
    if (long?.tag == tag && long?.state == 'playing') setLong('paused');
  }

  @override
  Future<void> resumeLong(String tag) async {
    if (long?.tag == tag && long?.state == 'paused') setLong('playing');
  }

  @override
  Future<void> stopLong(String tag) async {
    if (long?.tag == tag) setLong('stopped');
  }

  @override
  Future<void> keepScreenOn(bool on) async => screenOn = on;
}

void main() {
  final clock = DateTime(2026, 12, 9, 7, 30);

  testWidgets('meditation: durations, bells and linked guided audio', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    final audio = FakeAudio();
    meditationAudio = audio;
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

    Future<void> realTime(int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 100) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<List<Map<String, Object?>>> sessions() async =>
        (await pumped(profile.call<List<Object?>>('practice sessions')))
            .cast<Map<String, Object?>>();

    Future<Map<String, Object?>> meditation() async =>
        (await pumped(
              profile.call<Map<String, Object?>>('practice show', {
                'practiceId': 'meditation',
              }),
            ))['practice']!
            as Map<String, Object?>;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-meditation-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(640, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openPractices(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('Add meditation'));
      await realTime(300);
      await tester.tap(find.text('Add meditation'));
      await waitFor(tester, find.text('25 min'));
      expect(find.text('5 min'), findsOneWidget);
      expect(find.text('15 min'), findsOneWidget);
      expect(
        find.textContaining('Bell at the start · Gong at the end'),
        findsOneWidget,
      );

      // + adds a duration button.
      await tester.tap(find.byKey(const ValueKey('add-preset')));
      await waitFor(tester, find.text('Add a duration'));
      await realTime(300);
      await tester.enterText(
        find.byKey(const ValueKey('duration-minutes')),
        '10',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await waitFor(tester, find.text('10 min'));
      expect(
        await meditation(),
        containsPair('presets', [300, 900, 1500, 600]),
      );

      // Linking audio reads its length into a wide button.
      audio.next = (
        file: 'content://fake/scan.mp3',
        name: 'scan.mp3',
        durationMilliseconds: 1532000,
        sha256: 'a' * 64,
      );
      await tester.tap(find.byKey(const ValueKey('add-audio')));
      await waitFor(tester, find.text('25:32'));
      expect(find.text('scan.mp3'), findsOneWidget);
      expect((await meditation())['playlist'], [
        {
          'id': 'scan',
          'title': 'scan.mp3',
          'file': 'content://fake/scan.mp3',
          'sha256': 'a' * 64,
          'durationSeconds': 1532,
        },
      ]);

      // Bells: no settling in, so the start bell rings at once.
      await tester.tap(find.byTooltip('Bells, ratings and saving'));
      await waitFor(
        tester,
        find.text('Quiet time before the timer starts, to get comfortable.'),
      );
      await realTime(300);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Off').first);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-bells')));
      await realTime(600);
      expect((await meditation())['preparationSeconds'], isNull);

      // A duration button starts at once with that length.
      await tester.tap(find.text('5 min'));
      await waitFor(tester, find.text('End now'));
      await realTime(1500);
      expect(audio.calls, contains('play bell bell.ogg 0'));
      expect(audio.screenOn, isTrue);
      var s = (await sessions()).last;
      expect(s['durationSeconds'], 300);
      await tester.tap(find.text('End now'));
      await waitFor(tester, find.text('Done'));
      expect(audio.screenOn, isFalse);
      // Ended early: no end gong.
      expect(audio.calls.where((c) => c.contains('gong')), isEmpty);
      await tester.tap(find.textContaining('Save '));
      await waitFor(tester, find.text('25:32'));
      await realTime(300);
      expect((await sessions()).last['status'], 'confirmed');

      // Open-ended: the clock counts up until ended, so no end gong.
      audio.calls.clear();
      await realTime(600);
      await tester.tap(find.byKey(const ValueKey('open-ended')));
      await waitFor(tester, find.text('End now'));
      await realTime(1500);
      s = (await sessions()).last;
      expect(s['openEnded'], isTrue);
      expect(s['durationSeconds'], isNull);
      expect(audio.calls, contains('play bell bell.ogg 0'));
      await tester.tap(find.text('End now'));
      await waitFor(tester, find.text('Done'));
      expect(audio.calls.where((c) => c.contains('gong')), isEmpty);
      await tester.tap(find.textContaining('Save '));
      await waitFor(tester, find.text('25:32'));
      await realTime(300);
      expect((await sessions()).last['status'], 'confirmed');

      // A guided track plays with the clock and pauses with it; no bells.
      audio.calls.clear();
      await realTime(600);
      await tester.tap(find.byKey(const ValueKey('track-scan')));
      await waitFor(tester, find.text('End now'));
      await realTime(1200);
      expect(audio.calls, contains('long scan.mp3 at 0 delay 0 stop null'));
      expect(audio.calls.where((c) => c.contains('bell')), isEmpty);
      // The track goes on with the screen off, so nothing keeps it on.
      expect(audio.screenOn, isFalse);
      s = (await sessions()).last;
      expect(s['trackId'], 'scan');
      Future<Map<String, Object?>> clockNow() async =>
          (await pumped(
                profile.call<Map<String, Object?>>('practice session', {
                  'id': s['id'],
                }),
              ))['clock']!
              as Map<String, Object?>;

      // Screen off: the track plays on and nothing is written; back in the
      // app the clock follows the track.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      audio.setLong('playing', position: 600000);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1500)),
      );
      expect(audio.long!.state, 'playing');
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await realTime(1500);
      var c = await clockNow();
      expect(c['status'], 'running');
      expect(c['effortElapsedMilliseconds'], 600000);

      // Paused and resumed from the lock screen: the clock does the same.
      audio.setLong('paused', position: 610000);
      await realTime(1800);
      c = await clockNow();
      expect(c['status'], 'paused');
      expect(c['effortElapsedMilliseconds'], 610000);
      audio.setLong('playing', position: 615000);
      await realTime(3000);
      c = await clockNow();
      expect(c['status'], 'running');
      expect(c['effortElapsedMilliseconds'], 615000);

      await tester.tap(find.text('Pause'));
      await realTime(500);
      expect(audio.long!.state, 'paused');
      audio.calls.clear();
      await tester.tap(find.text('Resume'));
      await realTime(500);
      expect(
        audio.calls,
        contains('long scan.mp3 at 615000 delay 0 stop null'),
      );
      // The end of the file ends the session.
      audio.setLong('ended', position: 1531800);
      await waitFor(tester, find.text('Done'));
      c = await clockNow();
      expect(c['effortElapsedMilliseconds'], 1532000);
      await tester.tap(find.textContaining('Save '));
      await waitFor(tester, find.text('25:32'));
      await realTime(600);
      expect((await sessions()).last['status'], 'confirmed');

      // Leaving a session stops its track.
      await tester.tap(find.byKey(const ValueKey('track-scan')));
      await waitFor(tester, find.text('End now'));
      await realTime(1200);
      await tester.tap(find.text('Abandon'));
      await waitFor(tester, find.text('Abandon this practice?'));
      await realTime(300);
      await tester.tap(find.widgetWithText(FilledButton, 'Abandon'));
      await waitFor(tester, find.text('25:32'));
      await realTime(300);
      expect(audio.long!.state, 'stopped');

      // A moved file offers relinking instead of a silent session.
      audio.missing.add('content://fake/scan.mp3');
      await realTime(600);
      await tester.tap(find.byKey(const ValueKey('track-scan')));
      await waitFor(tester, find.textContaining("Can't open scan.mp3"));
      audio.next = (
        file: 'content://fake/moved.mp3',
        name: 'scan.mp3',
        durationMilliseconds: 1532000,
        sha256: 'a' * 64,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Relink'));
      await realTime(800);
      expect(
        ((await meditation())['playlist']! as List).single,
        containsPair('file', 'content://fake/moved.mp3'),
      );

      // Long-press removes a duration button.
      await tester.longPress(find.text('10 min'));
      await waitFor(tester, find.text('Remove the 10 min button?'));
      await realTime(300);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await realTime(800);
      expect(find.text('10 min'), findsNothing);
      expect(await meditation(), containsPair('presets', [300, 900, 1500]));
    } finally {
      meditationAudio = SilentAudio();
      await pumped(profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
