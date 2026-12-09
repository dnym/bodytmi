import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/format.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/train.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// A finished workout with training weigh-ins before and after shows its
/// sweat rate; one without asks for them and logs a training weigh-in.
void main() {
  final clock = DateTime(2026, 11, 18, 7, 30);

  testWidgets('sweat rate on the workout screen', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<T> call<T>(String command, Map<String, Object?> fields) =>
        pumped(tester, profile.call<T>(command, fields));

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-sweat-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      final finished = [
        for (final s in await call<List<Object?>>('store history', {}))
          if ((s! as Map)['status'] == 'finalized') s as Map<String, Object?>,
      ];
      final with_ = finished.first, without = finished.last;
      expect(with_['id'], isNot(without['id']));
      final start = DateTime.parse('${with_['startedAt']}');
      final end = DateTime.parse('${with_['finishedAt']}');
      Future<void> weigh(String id, DateTime t, String kg) =>
          call<Object?>('mass record', {
            'measurement': {
              'id': id,
              'context': 'training',
              'observedAt': isoInstant(t.toLocal()),
              'mass': {'value': kg, 'unit': 'kg'},
            },
          });
      await weigh('t1', start.subtract(const Duration(minutes: 5)), '80');
      await weigh('t2', end.add(const Duration(minutes: 5)), '79');

      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await waitFor(tester, find.text('Today'));
      openSession(
        tester.element(find.byType(Scaffold).first),
        '${with_['id']}',
      );
      await waitFor(tester, find.textContaining('per hour'));
      expect(find.textContaining('−1 kg'), findsOneWidget);
      // 1.25 % lost: within the ACSM 2 % aim.
      expect(find.textContaining('no more than 2 %'), findsOneWidget);
      expect(find.byKey(const ValueKey('fluid-loss-over')), findsNothing);

      await tester.pageBack();
      await settle();
      openSession(
        tester.element(find.byType(Scaffold).first),
        '${without['id']}',
      );
      await waitFor(tester, find.byKey(const ValueKey('training-weigh-in')));
      await settle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('training-weigh-in')),
      );
      await tester.tap(find.byKey(const ValueKey('training-weigh-in')));
      await settle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('training-weigh-in-field')),
          matching: find.byType(TextField),
        ),
        '81.5',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await waitFor(tester, find.text('Training weigh-in saved'));
      final training = await call<List<Object?>>('observation list', {
        'measure': 'body-mass',
        'attributes': {'context': 'training'},
      });
      expect(training.length, 3);
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
