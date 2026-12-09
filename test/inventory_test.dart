import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'support.dart';

void inventoryTests() {
  test('inventory lists what the profile holds', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-inventory-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<Map<String, Object?>> show(Map<String, Object?> f) async =>
          (await executeCommand('inventory show', {
                'schemaVersion': 1,
                'database': db,
                ...f,
              }))['data']!
              as Map<String, Object?>;
      // An empty profile.
      final empty = await show({});
      equal(empty['policy'], 'bodytmi-inventory/1');
      equal(((empty['domains']! as Map)['sleep']! as Map)['records'], 0);
      equal(((empty['series']! as Map)['total']), 0);
      check(!(empty['profile']! as Map).containsKey('age'), '$empty');
      await File(db).delete();

      await buildDemoProfile(db, now: DateTime(2026, 12, 9, 12));
      final before = await File(db).readAsBytes();
      final inv = await show({'date': '2026-12-09'});
      if (Platform.environment['BODYTMI_SHOW_DIGEST'] == '1')
        print(const JsonEncoder.withIndent('  ').convert(inv));
      final domains = inv['domains']! as Map;
      final obs = domains['observations']! as Map;
      check((obs['records']! as int) > 20, '$obs');
      final measures = {
        for (final m in obs['measures']! as List) (m as Map)['measure']: m,
      };
      check(measures.containsKey('body-mass'), '$measures');
      equal(measures['body-mass']!['lastDate'], '2026-12-09');
      final training = domains['training']! as Map;
      check((training['records']! as int) >= 6, '$training');
      check((domains['diary']! as Map)['records'] != 0, '$domains');
      final profile = inv['profile']! as Map;
      check(profile['age'] is int, '$profile');
      equal(profile['timeZone'], 'Europe/Stockholm');
      final active = inv['active']! as Map;
      equal(
        ((active['programRuns']! as List).single as Map)['status'],
        'active',
      );
      equal(((active['dietPlans']! as List).single as Map)['id'], 'cut');
      check((active['routines']! as List).isNotEmpty, '$active');
      final series = inv['series']! as Map;
      check(((series['bySource']! as Map)['training']! as int) > 5, '$series');
      check((inv['commands']! as List).contains('digest period'), '$inv');
      equal(base64Encode(await File(db).readAsBytes()), base64Encode(before));
      try {
        await show({'date': 'today'});
        throw StateError('Expected a bad date to be refused.');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
