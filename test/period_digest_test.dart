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
}
