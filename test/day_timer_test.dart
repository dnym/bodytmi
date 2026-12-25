import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'cli_test.dart';
import 'support.dart';

Map<String, Object?> _t(String name, int minutes) => {
  'type': 'timer',
  'name': name,
  'seconds': minutes * 60,
};
Map<String, Object?> _c(
  List<Object?> items, {
  int? rounds,
  int? minutes,
  String? name,
}) => {
  'type': 'circuit',
  'name': ?name,
  'items': items,
  'rounds': ?rounds,
  if (minutes != null) 'untilSeconds': minutes * 60,
};
Map<String, Object?> _timer(Map<String, Object?> plan) => {
  'id': 'work',
  'name': 'Work day',
  'plan': plan,
};

/// The owner's 9-hour day.
final _workDay = _timer(
  _c([
    _c([_t('Sit', 45), _t('Stand', 15)], minutes: 240, name: 'Morning'),
    _t('Lunch', 60),
    _c([_t('Sit', 45), _t('Stand', 15)], minutes: 240, name: 'Afternoon'),
  ], rounds: 1),
);

const _start = '2026-12-28T08:00:00.000+01:00';
String _at(String clock) => '2026-12-28T$clock:00.000+01:00';

/// `name HH:MM ending` of every timer, done and to come, at [at].
List<String> _day(
  Map<String, Object?> timer,
  List<Map<String, Object?>> events,
  String at,
) {
  final run = DayTimerRun.fromJson({
    'schemaVersion': 1,
    'id': 'r',
    'version': events.length + 1,
    'timer': {'id': 'work', 'revision': 1},
    'startedAt': _start,
    'events': events,
  });
  final s = dayTimerState(run, DayTimer.fromJson(timer), DateTime.parse(at));
  return [
    for (final r in [
      ...s['done']! as List,
      ?s['current'],
      ...?(s['upcoming'] as List?),
    ])
      '${(r as Map)['name']} '
          '${(r['endsAt'] as String).substring(11, 16)}'
          '${r['ending'] == 'full' ? '' : ' ${r['ending']}'}',
  ];
}

void dayTimerTests() {
  test('day timers: rounds, time limits and nesting', () {
    equal(
      _day(_workDay, const [], _start).join(', '),
      'Sit 08:45, Stand 09:00, Sit 09:45, Stand 10:00, Sit 10:45, '
      'Stand 11:00, Sit 11:45, Stand 12:00, Lunch 13:00, '
      'Sit 13:45, Stand 14:00, Sit 14:45, Stand 15:00, Sit 15:45, '
      'Stand 16:00, Sit 16:45, Stand 17:00',
    );
    // A time limit cuts the last timer; the outer limit wins over an inner.
    equal(
      _day(
        _timer(
          _c([
            _c([_t('Sit', 45), _t('Stand', 15)], rounds: 5),
          ], minutes: 100),
        ),
        const [],
        _start,
      ).join(', '),
      'Sit 08:45, Stand 09:00, Sit 09:40 cut',
    );
    for (final bad in [
      _timer(_t('Sit', 45)),
      _timer(_c(const [], rounds: 1)),
      _timer(_c([_t('Sit', 45)])),
      _timer(_c([_t('Sit', 45)], rounds: 2, minutes: 60)),
      _timer(_c([_t('Sit', 0)], rounds: 2)),
      _timer(_c([_t('Sit', 60)], rounds: 25)),
    ]) {
      rejects(() => DayTimer.fromJson(bad));
    }
  });

  test('day timers: skip, pause, postpone and stop', () {
    Map<String, Object?> e(
      String clock,
      String action, [
      Map<String, Object?>? more,
    ]) => {'at': _at(clock), 'action': action, ...?more};
    // Skipping inside a time limit keeps its end; more rounds fit.
    equal(
      _day(_workDay, [
        e('08:30', 'skip', {'level': 0}),
      ], _at('08:30')).take(9).join(', '),
      'Sit 08:30 skipped, Stand 08:45, Sit 09:30, Stand 09:45, Sit 10:30, '
      'Stand 10:45, Sit 11:30, Stand 11:45, Sit 12:00 cut',
    );
    // Lunch now.
    equal(
      _day(_workDay, [
        e('11:30', 'skip', {'level': 1}),
      ], _at('11:30')).skip(6).take(2).join(', '),
      'Sit 11:30 skipped, Lunch 12:30',
    );
    // A pause moves everything after it; postponing inside a limit does not.
    equal(
      _day(_workDay, [
        e('08:30', 'pause'),
        e('09:00', 'resume'),
      ], _at('09:00')).last,
      'Stand 17:30',
    );
    final postponed = _day(_workDay, [
      e('08:40', 'postpone', {'seconds': 300}),
    ], _at('08:40'));
    equal(postponed.first, 'Sit 08:50');
    equal(postponed[7], 'Stand 12:00 cut');
    equal(
      _day(_workDay, [e('09:10', 'stop')], _at('15:00')).join(', '),
      'Sit 08:45, Stand 09:00, Sit 09:10 stopped',
    );
    rejects(() => _day(_workDay, [e('09:10', 'resume')], _at('09:10')));
    rejects(
      () => _day(_workDay, [
        e('09:10', 'skip', {'level': 3}),
      ], _at('09:10')),
    );
    rejects(() => _day(_workDay, [e('18:00', 'pause')], _at('18:00')));
  });

  test('day timers run on the wall clock (CLI)', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-daytimer-');
    var db = '${dir.path}/db.sqlite';
    Future<Object?> call(
      String name,
      Map<String, Object?> fields, [
      int code = 0,
    ]) async {
      final r = await invoke(
        name.split(' '),
        jsonEncode({
          'schemaVersion': 1,
          if (name != 'day-timer preview' && name != 'archive validate')
            'database': db,
          ...fields,
        }),
      );
      equal(r.code, code);
      return code == 0 ? (jsonDecode(r.output) as Map)['data'] : null;
    }

    try {
      final preview =
          await call('day-timer preview', {'timer': _workDay, 'at': _start})
              as Map;
      equal((preview['upcoming'] as List).length, 16);
      await call('day-timer define', {
        'timer': _workDay,
        'expectedRevision': 0,
      });
      await call('day-timer define', {
        'timer': _workDay,
        'expectedRevision': 0,
      }, 5);
      await call('day-timer start', {
        'id': 'r1',
        'timerId': 'work',
        'at': _start,
      });
      await call('day-timer start', {
        'id': 'r2',
        'timerId': 'work',
        'at': _at('08:01'),
      }, 5);
      // The user saw Sit (0) but Stand has begun.
      final skip = {
        'id': 'r1',
        'expectedVersion': 1,
        'at': _at('08:46'),
        'action': 'skip',
        'level': 0,
      };
      await call('day-timer act', {...skip, 'expectedIndex': 0}, 5);
      final v =
          await call('day-timer act', {...skip, 'expectedIndex': 1}) as Map;
      equal(((v['state'] as Map)['current'] as Map)['name'], 'Sit');
      final active = await call('day-timer active', {'at': _at('12:30')});
      equal(
        (((active! as Map)['state'] as Map)['current'] as Map)['name'],
        'Lunch',
      );
      equal(await call('day-timer active', {'at': _at('17:01')}), null);

      final export = '${dir.path}/e.json';
      await call('archive export', {'destination': export});
      db = '${dir.path}/restored.sqlite';
      await call('archive restore', {
        'source': export,
        'recoveryDestination': '${dir.path}/recovery',
        'confirm': true,
      });
      equal((await call('day-timer runs', {}) as List).length, 1);
      // Finished: another may start; history guards deletion.
      await call('day-timer start', {
        'id': 'r2',
        'timerId': 'work',
        'at': _at('17:30'),
      });
      await call('day-timer delete', {'timerId': 'work', 'confirm': true}, 5);
      await call('day-timer archive', {'timerId': 'work', 'at': _start});
      equal(
        ((await call('day-timer list', {}) as List).single as Map)['archived'],
        true,
      );
      final gone = await call('day-timer delete', {
        'timerId': 'work',
        'withHistory': true,
        'confirm': true,
      });
      equal((gone! as Map)['runs'], 2);
      equal((await call('day-timer runs', {}) as List).length, 0);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
