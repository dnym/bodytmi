import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/practice.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A practice session left in progress weeks ago still holds the only
/// clock, so the Practices screen keeps showing it, and a blocked start
/// names what holds the clock.
void main() {
  final clock = DateTime(2026, 12, 9, 9, 30);

  testWidgets('an old session in progress stays visible', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    late String practiceId;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-practice-stale-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
      final practices = await profile.call<List<Object?>>('practice list');
      final revision = practices.first! as Map;
      practiceId = '${(revision['practice']! as Map)['id']}';
      await profile.write('practice start', {
        'id': 'left-open',
        'practiceId': practiceId,
        'at': '2026-11-01T08:00:00+01:00',
      });
    });
    try {
      await tester.binding.setSurfaceSize(const Size(640, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await tester.pump(const Duration(milliseconds: 300));
      openPractices(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('IN PROGRESS'));
      expect(find.text('Continue'), findsOneWidget);

      Object? error;
      try {
        await pumped(
          tester,
          profile.call<Object?>('practice start', {
            'id': 'second',
            'practiceId': practiceId,
            'at': '2026-12-09T09:30:00+01:00',
          }),
        );
      } on BodyTmiException catch (e) {
        error = e.message;
      }
      expect(
        error,
        allOf(
          contains('practice session left-open'),
          contains('started 2026-11-01'),
        ),
      );
      final open = await pumped(
        tester,
        profile.call<List<Object?>>('practice sessions', {'status': 'active'}),
      );
      expect((open.single! as Map)['id'], 'left-open');
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
