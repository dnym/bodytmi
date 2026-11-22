import 'dart:convert';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'cli_test.dart';
import 'support.dart';

void activityLevelTests() {
  test('NIDDK Body Weight Planner activity level table', () {
    // The planner's full table, leisure rows by work columns.
    const expected = {
      'very-light': ['1.4', '1.5', '1.6', '1.7'],
      'light': ['1.5', '1.6', '1.7', '1.8'],
      'moderate': ['1.6', '1.7', '1.8', '1.9'],
      'active': ['1.7', '1.8', '1.9', '2.1'],
      'very-active': ['1.9', '2.0', '2.2', '2.3'],
    };
    for (final MapEntry(key: leisure, value: row) in expected.entries) {
      final work = bwpWorkLevels.keys.toList();
      for (var i = 0; i < work.length; i++) {
        equal(bwpActivityLevel(work: work[i], leisure: leisure), row[i]);
      }
    }
    // The planner's default 1.6: very light work, moderate leisure.
    equal(bwpActivityLevel(work: 'very-light', leisure: 'moderate'), '1.6');
    rejects(() => bwpActivityLevel(work: 'sitting', leisure: 'light'));
    rejects(() => bwpActivityLevel(work: 'light', leisure: 'heavy'));
    // Every value is a valid Mifflin activity factor.
    for (final row in expected.values) {
      for (final pal in row) {
        MaintenanceMethod.fromJson({'formula': 'mifflin-st-jeor', 'pal': pal});
      }
    }
  });

  test('CLI energy activity-level', () async {
    final r = await invoke([
      'energy',
      'activity-level',
    ], jsonEncode({'schemaVersion': 1, 'work': 'light', 'leisure': 'active'}));
    check(r.code == 0, r.error);
    final data = jsonDecode(r.output)['data'] as Map;
    equal(data['pal'], '1.8');
    equal(data['policy'], 'niddk-bwp-activity-level/1');
    equal(
      (await invoke([
        'energy',
        'activity-level',
      ], jsonEncode({'schemaVersion': 1, 'work': 'light'}))).code,
      2,
    );
  });
}
