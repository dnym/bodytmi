import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'cli_test.dart';

import 'support.dart';

void practiceTests() {
  test('practices validate ratings, phases and plans', () {
    final p = PracticeDefinition.fromJson({
      'id': 'rest',
      'name': 'Quiet rest',
      'ratings': [
        {
          'id': 'tired',
          'label': 'Tired',
          'minimum': 1,
          'maximum': 5,
          'when': 'before',
        },
      ],
    });
    // Without a duration the clock is open-ended and ends when you end it.
    check(p.plan.openEnded);
    jsonEqual(p.checkRatings({'tired': 3}, 'before'), {'tired': 3});
    rejects(() => p.checkRatings({'tired': 3}, 'after'));
    rejects(() => p.checkRatings({'tired': 6}, 'before'));
    rejects(() => p.checkRatings({'calm': 3}, 'before'));
    rejects(
      () => PracticeDefinition.fromJson({
        'id': 'x',
        'name': 'X',
        'durationSeconds': 0,
      }),
    );
    rejects(
      () => PracticeDefinition.fromJson({
        'id': 'x',
        'name': 'X',
        'ratings': [
          {'id': 'a', 'label': 'A', 'minimum': 5, 'maximum': 5},
        ],
      }),
    );
    final timed = PracticeDefinition.fromJson({
      'id': 'breathe',
      'name': 'Breathe',
      'durationSeconds': 60,
      'preparationSeconds': 5,
      'phases': {
        'phases': [
          {'id': 'in', 'milliseconds': 4000},
          {'id': 'out', 'milliseconds': 6000},
        ],
      },
    });
    equal(timed.plan.effortMilliseconds, 60000);
    equal(timed.plan.preparationMilliseconds, 5000);
    equal(timed.plan.tempo!.toJson()['phases'] is List, true);
  });

  test('practice clocks belong to their sessions', () {
    final revision = PracticeRevision.publish(
      PracticeDefinition.fromJson({
        'id': 'breathe',
        'name': 'Breathe',
        'durationSeconds': 60,
      }),
    );
    TimingActivity clock(String session) => TimingActivity.create(
      id: 'practice-$session',
      sessionId: 'practice:$session',
      setId: 'practice',
      metric: 'duration',
      plan: revision.practice.plan,
      at: DateTime.utc(2026, 11, 18, 7),
      owner: 'practice',
    );
    PracticeSession session(String id) => PracticeSession.fromJson({
      'schemaVersion': 1,
      'id': id,
      'version': 1,
      'practice': {'id': 'breathe', 'revision': 1},
      'startedAt': '2026-11-18T08:00:00+01:00',
      'clockId': 'practice-$id',
      'status': 'active',
    });
    validatePractices([revision], [session('a')], [clock('a')]);
    // A practice clock must name practice:<session>, not a training id.
    rejects(
      () => TimingActivity.create(
        id: 'x',
        sessionId: 'a',
        setId: 'practice',
        metric: 'duration',
        plan: revision.practice.plan,
        at: DateTime.utc(2026, 11, 18, 7),
        owner: 'practice',
      ),
    );
    // A clock pointing at another session, or an orphan clock, is rejected.
    final forged = TimingActivity.fromJson({
      ...clock('b').toJson(),
      'id': 'practice-a',
    });
    rejects(() => validatePractices([revision], [session('a')], [forged]));
    rejects(
      () => validatePractices([revision], [session('a')], [
        clock('a'),
        clock('b'),
      ]),
    );
    rejects(() => validatePractices([], [session('a')], [clock('a')]));
    // Confirmation needs an ended clock.
    rejects(() => clock('a').confirmPractice(DateTime.utc(2026, 11, 18, 8), 2));
  });

  test('box breathing and guided playlists', () {
    final box = boxBreathingPractice(secondsPerSide: 10);
    final phases = box.plan.tempo!.toJson()['phases']! as List;
    equal(phases.length, 4);
    check(phases.every((p) => (p as Map)['milliseconds'] == 10000));
    equal(box.plan.effortMilliseconds, 300000);
    check((box.json['source']! as String).contains('PMC9873947'));
    rejects(() => boxBreathingPractice(secondsPerSide: 30));
    final guided = PracticeDefinition.fromJson({
      'id': 'body-scan',
      'name': 'Body scan',
      'kind': 'meditation',
      'playlist': [
        {
          'id': 'scan-20',
          'title': 'Body scan, 20 min',
          'file': 'meditation/body-scan-20.mp3',
          'sha256': '0' * 64,
          'durationSeconds': 1200,
        },
      ],
    });
    equal(guided.playlist.single['id'], 'scan-20');
    rejects(
      () => PracticeDefinition.fromJson({
        'id': 'x',
        'name': 'X',
        'playlist': [
          {'id': 'a', 'title': 'A', 'file': 'a.mp3', 'sha256': 'abc'},
        ],
      }),
    );
    final revision = PracticeRevision.publish(guided);
    PracticeSession session(String track) => PracticeSession.fromJson({
      'schemaVersion': 1,
      'id': 's',
      'version': 1,
      'practice': {'id': 'body-scan', 'revision': 1},
      'startedAt': '2026-11-18T21:00:00+01:00',
      'status': 'confirmed',
      'confirmedAt': '2026-11-18T21:20:00+01:00',
      'actual': {'milliseconds': 1200000, 'source': 'manual'},
      'trackId': track,
    });
    validatePractices([revision], [session('scan-20')], []);
    rejects(() => validatePractices([revision], [session('other')], []));
  });

  test('meditation presets, bells and chosen durations', () {
    final m = PracticeDefinition.fromJson({
      'id': 'meditation',
      'name': 'Meditation',
      'kind': 'meditation',
      'presets': [300, 900, 1500],
      'sounds': {
        'start': {'builtIn': 'bell'},
        'end': {'title': 'gong.ogg', 'file': 'content://x/gong.ogg'},
        'interval': {
          'everySeconds': 300,
          'sound': {'builtIn': 'bell'},
        },
      },
      'playlist': [
        {
          'id': 'scan',
          'title': 'scan.mp3',
          'file': 'content://x/scan.mp3',
          'durationSeconds': 1532,
        },
        {'id': 'unknown', 'title': 'u.mp3', 'file': 'content://x/u.mp3'},
      ],
    });
    jsonEqual(m.presets, [300, 900, 1500]);
    // Choice, then track length, then the practice's own (open-ended).
    equal(m.sessionSeconds(durationSeconds: 600, trackId: 'scan'), 600);
    equal(m.sessionSeconds(trackId: 'scan'), 1532);
    equal(m.sessionSeconds(trackId: 'unknown'), null);
    equal(m.sessionSeconds(), null);
    rejects(() => m.sessionSeconds(trackId: 'other'));
    equal(m.planFor(900).effortMilliseconds, 900000);
    check(m.planFor(null).openEnded);
    for (final bad in <Map<String, Object?>>[
      {'presets': <int>[]},
      {
        'presets': [300, 300],
      },
      {
        'presets': [0],
      },
      {'sounds': <String, Object?>{}},
      {
        'sounds': {
          'end': {'builtIn': 'Gong!'},
        },
      },
      {
        'sounds': {
          'end': {'title': 'a', 'file': 'a', 'sha256': 'x'},
        },
      },
      {
        'sounds': {
          'interval': {
            'everySeconds': 5,
            'sound': {'builtIn': 'bell'},
          },
        },
      },
      {
        'sounds': {
          'stop': {'builtIn': 'bell'},
        },
      },
    ]) {
      rejects(
        () => PracticeDefinition.fromJson({'id': 'x', 'name': 'X', ...bad}),
      );
    }
    // A session clock must follow the session's chosen duration.
    final revision = PracticeRevision.publish(m);
    TimingActivity clock(int? seconds) => TimingActivity.create(
      id: 'practice-a',
      sessionId: 'practice:a',
      setId: 'practice',
      metric: 'duration',
      plan: m.planFor(seconds),
      at: DateTime.utc(2026, 12, 9, 7),
      owner: 'practice',
    );
    final session = PracticeSession.fromJson({
      'schemaVersion': 1,
      'id': 'a',
      'version': 1,
      'practice': {'id': 'meditation', 'revision': 1},
      'startedAt': '2026-12-09T08:00:00+01:00',
      'clockId': 'practice-a',
      'status': 'active',
      'durationSeconds': 900,
    });
    validatePractices([revision], [session], [clock(900)]);
    rejects(() => validatePractices([revision], [session], [clock(300)]));
    rejects(() => validatePractices([revision], [session], [clock(null)]));
  });

  test('practice start takes a duration or a track length (CLI)', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-meditation-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<Map<String, Object?>> ok(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await invoke(
          name.split(' '),
          jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
        );
        check(r.code == 0, '$name: ${r.error}');
        return (jsonDecode(r.output) as Map)['data'] as Map<String, Object?>;
      }

      await ok('practice define', {
        'practice': {
          'id': 'meditation',
          'name': 'Meditation',
          'kind': 'meditation',
          'presets': [300, 900],
          'sounds': {
            'end': {'builtIn': 'gong'},
          },
          'playlist': [
            {
              'id': 'scan',
              'title': 'scan.mp3',
              'file': 'content://x/scan.mp3',
              'durationSeconds': 1532,
            },
          ],
        },
        'expectedRevision': 0,
      });
      var s = await ok('practice start', {
        'id': 'm1',
        'practiceId': 'meditation',
        'at': '2026-12-09T07:00:00+01:00',
        'durationSeconds': 900,
      });
      equal(s['durationSeconds'], 900);
      equal((s['clock']! as Map)['plan'] is Map, true);
      equal(
        ((s['clock']! as Map)['plan'] as Map)['effortMilliseconds'],
        900000,
      );
      // A retry with another duration is a different session.
      final retry = await invoke(
        ['practice', 'start'],
        jsonEncode({
          'schemaVersion': 1,
          'database': db,
          'id': 'm1',
          'practiceId': 'meditation',
          'at': '2026-12-09T07:00:00+01:00',
          'durationSeconds': 300,
        }),
      );
      equal(retry.code, 5);
      await ok('practice abandon', {
        'id': 'm1',
        'expectedVersion': 1,
        'confirm': true,
      });
      s = await ok('practice start', {
        'id': 'm2',
        'practiceId': 'meditation',
        'at': '2026-12-09T08:00:00+01:00',
        'trackId': 'scan',
      });
      equal(
        ((s['clock']! as Map)['plan'] as Map)['effortMilliseconds'],
        1532000,
      );
      await ok('practice abandon', {
        'id': 'm2',
        'expectedVersion': 1,
        'confirm': true,
      });
      // Open-ended even though the track has a length; never together
      // with a duration.
      final both = await invoke(
        ['practice', 'start'],
        jsonEncode({
          'schemaVersion': 1,
          'database': db,
          'id': 'm3',
          'practiceId': 'meditation',
          'at': '2026-12-09T09:00:00+01:00',
          'durationSeconds': 300,
          'openEnded': true,
        }),
      );
      equal(both.code, 2);
      s = await ok('practice start', {
        'id': 'm3',
        'practiceId': 'meditation',
        'at': '2026-12-09T09:00:00+01:00',
        'trackId': 'scan',
        'openEnded': true,
      });
      equal(s['openEnded'], true);
      final plan = (s['clock']! as Map)['plan'] as Map;
      equal(plan['openEnded'], true);
      equal(plan['effortMilliseconds'], null);
      await ok('practice abandon', {
        'id': 'm3',
        'expectedVersion': s['version'],
        'confirm': true,
      });

      // Deep rest: saved by itself at the planned time, rated afterwards.
      await ok('practice define', {
        'practice': {
          'id': 'deep-rest',
          'name': 'Deep rest',
          'saveWhenDone': true,
          'ratings': [
            {
              'id': 'calm',
              'label': 'Calm',
              'minimum': 0,
              'maximum': 10,
              'when': 'after',
            },
          ],
        },
        'expectedRevision': 0,
      });
      s = await ok('practice start', {
        'id': 'd1',
        'practiceId': 'deep-rest',
        'at': '2026-12-09T13:00:00+01:00',
        'durationSeconds': 1,
      });
      const done = {'id': 'd1', 'at': '2026-12-09T13:00:05+01:00'};
      equal((await ok('practice save-if-done', done))['status'], 'active');
      await ok('practice run', {'id': 'd1'});
      s = await ok('practice save-if-done', done);
      equal(s['status'], 'confirmed');
      equal((s['actual']! as Map)['milliseconds'], 1000);
      equal((await ok('practice save-if-done', done))['version'], s['version']);
      s = await ok('practice rate', {
        'id': 'd1',
        'expectedVersion': s['version'],
        'after': {'calm': 7},
      });
      equal((s['after']! as Map)['calm'], 7);
      // The profile still validates as a whole.
      await ok('archive export', {'destination': '${dir.path}/export.json'});
      final validated = await invoke([
        'archive',
        'validate',
      ], jsonEncode({'schemaVersion': 1, 'source': '${dir.path}/export.json'}));
      equal(validated.code, 0);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
