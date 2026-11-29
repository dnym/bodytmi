import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/health_connect.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

final class FakeSteps implements StepsSource {
  bool allowed = false;
  final totals = <String, int>{};
  int asked = 0;

  @override
  Future<bool> available() async => true;
  @override
  Future<bool> permitted() async => allowed;
  @override
  Future<bool> authorize() async {
    asked++;
    return allowed = true;
  }

  @override
  Future<int?> total(DateTime start, DateTime end) async {
    final key =
        '${start.year}-${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')}';
    return totals[key];
  }

  /// Individual records, as several apps wrote them.
  final stepRecords = <StepRecord>[];
  final labels = <String, String>{};

  @override
  Future<List<StepRecord>> records(DateTime start, DateTime end) async => [
    for (final r in stepRecords)
      if (r.to.isAfter(start) && r.from.isBefore(end)) r,
  ];

  @override
  Future<String?> label(String origin) async => labels[origin];
}

void main() {
  testWidgets('connect, import daily totals, update a growing day', (
    tester,
  ) async {
    final today = DateTime.now();
    String day(int back) {
      final d = DateTime(today.year, today.month, today.day - back);
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }

    final fake = FakeSteps()
      ..totals.addAll({day(0): 3200, day(1): 9000, day(3): 12000});
    stepsSource = fake;
    late Directory dir;
    late ProfileClient profile;
    Future<List<Map>> steps() async => [
      for (final r in await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {'measure': 'steps'}),
      ))
        (r! as Map)['observation'] as Map,
    ];

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-hc-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openHealthConnect(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Connect Health Connect'));
      await tester.tap(find.text('Connect Health Connect'));
      await waitFor(tester, find.text('Imported 3 days of steps.'));
      expect(fake.asked, 1);
      var list = await steps();
      expect(
        {for (final o in list) '${o['date']}': o['value']},
        {
          day(0): {'unit': 'step', 'value': '3200'},
          day(1): {'unit': 'step', 'value': '9000'},
          day(3): {'unit': 'step', 'value': '12000'},
        },
      );
      expect(list.map((o) => o['source']).toSet(), {'Health Connect'});

      // Later the same day: only today's total changed.
      fake.totals[day(0)] = 6100;
      await tester.tap(find.text('Import the last 30 days'));
      await waitFor(tester, find.text('Imported 1 day of steps.'));
      list = await steps();
      expect(list, hasLength(3));
      expect(list.firstWhere((o) => o['date'] == day(0))['value'], {
        'unit': 'step',
        'value': '6100',
      });
      await tester.tap(find.text('Import the last 30 days'));
      await waitFor(tester, find.text('Up to date.'));
      expect(find.text('6,100'), findsOneWidget);
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });

  test('per-source daily totals split records crossing midnight', () {
    final d1 = DateTime(2026, 11, 27), d2 = DateTime(2026, 11, 28);
    final days = [
      ('2026-11-27', d1, d2),
      ('2026-11-28', d2, DateTime(2026, 11, 29)),
    ];
    final records = [
      StepRecord(
        'band',
        d1.add(const Duration(hours: 9)),
        d1.add(const Duration(hours: 10)),
        3000,
      ),
      // 23:00–01:00: half on each day.
      StepRecord(
        'band',
        d1.add(const Duration(hours: 23)),
        d2.add(const Duration(hours: 1)),
        1000,
      ),
      StepRecord(
        'phone',
        d1.add(const Duration(hours: 9)),
        d1.add(const Duration(hours: 10)),
        2500,
      ),
      // An instant record counts on the day it falls in.
      StepRecord(
        'band',
        d2.add(const Duration(hours: 8)),
        d2.add(const Duration(hours: 8)),
        40,
      ),
    ];
    expect(dailyStepTotals(records, 'band', days), {
      '2026-11-27': 3500,
      '2026-11-28': 540,
    });
    expect(dailyStepTotals(records, 'phone', days), {'2026-11-27': 2500});
    expect(stepsByOrigin(records), {'band': 4040, 'phone': 2500});
  });

  testWidgets('count steps from one source instead of the merged total', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final fake = FakeSteps()
      ..allowed = true
      ..totals[iso(yesterday)] = 8312
      ..labels['com.example.band'] = 'Band app'
      ..stepRecords.addAll([
        StepRecord(
          'com.example.band',
          yesterday.add(const Duration(hours: 9)),
          yesterday.add(const Duration(hours: 10)),
          6456,
        ),
        StepRecord(
          'com.example.phone',
          yesterday.add(const Duration(hours: 12)),
          yesterday.add(const Duration(hours: 13)),
          1856,
        ),
      ]);
    stepsSource = fake;
    late Directory dir;
    late ProfileClient profile;
    Future<Map<String, Object?>> stored() async {
      final rows = await pumped(
        tester,
        profile.call<List<Object?>>('observation list', {'measure': 'steps'}),
      );
      final observations = [
        for (final r in rows) (r! as Map)['observation'] as Map,
      ];
      return {
        for (final o in observations)
          '${o['date']}': (o['value'] as Map)['value'],
        'source': observations.first['source'],
      };
    }

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-hc-src-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openHealthConnect(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('COUNT STEPS FROM'));
      expect(find.text("All sources (Health Connect's total)"), findsOneWidget);
      expect(find.text('Band app'), findsOneWidget);
      expect(find.text('com.example.phone'), findsOneWidget);
      expect(find.text('6,456 steps in the last 7 days'), findsOneWidget);

      await tester.tap(find.text('Import the last 30 days'));
      await waitFor(tester, find.text('Imported 1 day of steps.'));
      expect(await stored(), {
        iso(yesterday): '8312',
        'source': 'Health Connect',
      });

      // Only the band: the same day is rewritten with its own count.
      await tester.tap(find.text('Band app'));
      await waitFor(tester, find.text('Health Connect: Band app'));
      expect(await stored(), {
        iso(yesterday): '6456',
        'source': 'Health Connect: Band app',
      });
      expect(
        File('${dir.path}/p.sqlite.steps.json').readAsStringSync(),
        contains('com.example.band'),
      );
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
