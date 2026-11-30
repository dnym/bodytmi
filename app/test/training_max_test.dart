import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/session.dart';
import 'package:bodytmi_app/src/train.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;
import 'progression_test.dart' show isoInstantForTest;

void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);

  testWidgets('a finished nSuns day offers its training max step', (
    tester,
  ) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-tm-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await pumped(
        tester,
        profile.write('catalog apply', {
          'document': jsonDecode(
            File('../data/starter-catalog.json').readAsStringSync(),
          ),
          'onChanged': 'reject',
          'confirm': true,
        }),
      );
      Map<String, Object?> kg(String v) => {'value': v, 'unit': 'kg'};
      await pumped(
        tester,
        profile.write('blueprint instantiate', {
          'blueprintId': 'nsuns-lp-5-day',
          'revision': 1,
          'name': 'ns',
          'choices': {
            'squat-max': kg('100'),
            'bench-max': kg('100'),
            'deadlift-max': kg('100'),
            'press-max': kg('100'),
          },
          'expectedInstance': 0,
          'exerciseDataset': '../data/exercises/openexercisedb.json.gz',
        }),
      );
      final start = isoInstantForTest(DateTime.now());
      await pumped(
        tester,
        profile.write('run create', {
          'id': 'ns',
          'programId': 'ns',
          'revision': 1,
          'startedAt': start,
          'loop': true,
        }),
      );
      await pumped(
        tester,
        profile.write('run skip', {
          'runId': 'ns',
          'expectedVersion': 1,
          'requestId': 'monday',
          'skippedAt': start,
        }),
      );
      final id = await pumped(tester, startRunSession(profile, 'ns'));
      var session = await pumped(
        tester,
        profile.call<Map<String, Object?>>('store show', {'id': id}),
      );
      for (final set in (session['sets']! as List).cast<Map>()) {
        final suggested = (set['suggested'] as Map).cast<String, Object?>();
        session = await pumped(
          tester,
          profile.write<Map<String, Object?>>('store complete', {
            'id': id,
            'expectedVersion': session['contentVersion'],
            'setId': set['id'],
            'actuals': {
              'load': suggested['load'],
              'reps': {'value': '5', 'unit': 'rep'},
            },
          }),
        );
      }
      await pumped(
        tester,
        profile.write('store finish', {
          'id': id,
          'expectedVersion': session['contentVersion'],
          'finishedAt': isoInstantForTest(DateTime.now()),
        }),
      );
      openSession(tester.element(find.byType(Scaffold).first), id);
      await waitFor(tester, find.text('TRAINING MAX'));
      await waitFor(
        tester,
        find.text('5 reps on the counted set: 90 kg → 92.5 kg'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await waitFor(tester, find.text('Now 92.5 kg'));
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
