import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

void periodDigestTests() {
  test('period digest summarises every domain against a baseline', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-digest-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> digest(Map<String, Object?> f) async =>
          (await executeCommand('digest period', {
                'schemaVersion': 1,
                'database': db,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      final before = await File(db).readAsBytes();
      final d = await digest({'from': '2026-11-26', 'until': '2026-12-10'});
      if (Platform.environment['BODYTMI_SHOW_DIGEST'] == '1')
        print(const JsonEncoder.withIndent('  ').convert(d));
      equal(d['policy'], 'bodytmi-period-digest/1');
      equal(d['days'], 14);
      final baseline = d['baseline']! as Map;
      equal(baseline['from'], '2026-11-12');
      equal(baseline['until'], '2026-11-26');
      final series = {
        for (final s in d['series']! as List)
          (s as Map)['name']: s as Map<String, Object?>,
      };
      final mass = series['measure:body-mass;context=health']!;
      equal(mass['unit'], 'kg');
      check((mass['known']! as int) >= 7, '$mass');
      check(mass.containsKey('trendPerWeek'), '$mass');
      check(!mass.containsKey('sum'), 'mass has no sum');
      check(((mass['baseline']! as Map)['known']! as int) > 0, '$mass');
      check(series.containsKey('sleep:sleepPeriodMinutes'), '${series.keys}');
      final sessions = series['training:sessions']!;
      check(sessions.containsKey('sum'), '$sessions');
      // Food without complete days has no data in either period.
      check((d['noData']! as List).contains('food:energy'), '${d['noData']}');
      final changes = d['changes']! as List;
      check(changes.length <= 5, '$changes');
      for (final c in changes) {
        final name = (c as Map)['name'] as String;
        check(!name.startsWith('plan:'), name);
        check(!name.contains('Clock'), name);
      }
      // Read-only.
      equal(base64Encode(await File(db).readAsBytes()), base64Encode(before));

      final explicit = await digest({
        'from': '2026-11-26',
        'until': '2026-12-10',
        'baseline': {'from': '2026-10-01', 'until': '2026-11-01'},
      });
      equal((explicit['baseline']! as Map)['days'], 31);
      for (final bad in [
        {'from': '2026-01-01', 'until': '2027-06-01'},
        {
          'from': '2026-11-26',
          'until': '2026-12-10',
          'baseline': {'from': '2026-10-01'},
        },
        {'from': '2026-12-10', 'until': '2026-11-26'},
      ]) {
        try {
          await digest(bad);
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('day and change digests', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-digest2-');
    final db = '${dir.path}/db.sqlite';
    try {
      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      Future<Map<String, Object?>> run(
        String command,
        Map<String, Object?> f,
      ) async =>
          (await executeCommand(command, {
                'schemaVersion': 1,
                'database': db,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      final before = await File(db).readAsBytes();
      final day = await run('digest day', {'date': '2026-12-08'});
      final changes = await run('digest changes', {
        'from': '2026-11-26',
        'until': '2026-12-10',
        'limit': 20,
      });
      if (Platform.environment['BODYTMI_SHOW_DIGEST'] == '1') {
        print(const JsonEncoder.withIndent('  ').convert(day));
        print(const JsonEncoder.withIndent('  ').convert(changes));
      }
      equal(day['policy'], 'bodytmi-day-digest/1');
      final series = {
        for (final s in day['series']! as List)
          (s as Map)['name']: s as Map<String, Object?>,
      };
      final mass = series['measure:body-mass;context=health']!;
      check(mass['value'] is double, '$mass');
      final usual = mass['usual']! as Map;
      equal(usual['from'], '2026-11-10');
      equal(usual['until'], '2026-12-08');
      check((usual['known']! as int) > 7, '$usual');
      check(mass.containsKey('differenceInSd'), '$mass');
      for (final s in series.values) {
        check(s['value'] != null, '$s');
      }
      check((day['noValue']! as List).contains('food:energy'), '$day');

      equal(changes['policy'], 'bodytmi-change-digest/1');
      final list = [for (final c in changes['changes']! as List) c as Map];
      check(list.isNotEmpty, '$changes');
      equal(changes['compared'], list.length);
      for (var i = 0; i < list.length; i++) {
        check((list[i]['known']! as int) >= 3, '${list[i]}');
        check((list[i]['baselineKnown']! as int) >= 3, '${list[i]}');
        if (i > 0)
          check(
            (list[i - 1]['differenceInSd']! as double).abs() >=
                (list[i]['differenceInSd']! as double).abs(),
            'order',
          );
        if ((list[i]['unit']! as String).contains('after midnight'))
          check(!list[i].containsKey('percentChange'), '${list[i]}');
      }
      final strict = await run('digest changes', {
        'from': '2026-11-26',
        'until': '2026-12-10',
        'minKnown': 366,
      });
      equal(strict['compared'], 0);
      check((strict['tooFewDays']! as int) > 0, '$strict');
      equal(base64Encode(await File(db).readAsBytes()), base64Encode(before));

      for (final (command, bad) in [
        ('digest day', <String, Object?>{'date': '2026-12-08', 'usualDays': 3}),
        ('digest day', <String, Object?>{'date': 'yesterday'}),
        (
          'digest changes',
          <String, Object?>{
            'from': '2026-11-26',
            'until': '2026-12-10',
            'limit': 0,
          },
        ),
        (
          'digest changes',
          <String, Object?>{
            'from': '2026-11-26',
            'until': '2026-12-10',
            'baseline': {'until': '2026-11-01'},
          },
        ),
      ]) {
        try {
          await run(command, bad);
          throw StateError('Expected $bad to be refused.');
        } on BodyTmiException catch (e) {
          check(e.code == 'validation', '$bad: ${e.code} ${e.message}');
        }
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
