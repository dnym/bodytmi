import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/clear_data.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// Clear data: tick areas, review what goes and what cannot, then delete
/// the ones that can after a backup.
void main() {
  final clock = DateTime(2026, 12, 9, 7, 30);

  testWidgets('clear ticked areas after a review', (tester) async {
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

    Future<void> tick(String area) async {
      final tile = find.byKey(ValueKey('clear-$area'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await settle();
    }

    Future<Map> domains() async =>
        (await pumped(
              tester,
              profile.call<Map<String, Object?>>('inventory show'),
            ))['domains']!
            as Map;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-clear-data-');
      await buildDemoProfile('${dir.path}/p.sqlite', now: clock);
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 3000));
      await tester.pumpWidget(BodyTmiApp(profile: profile, clock: clock));
      await settle();
      openClearData(tester.element(find.byType(Scaffold).first), clock: clock);
      await waitFor(tester, find.text('Logged workouts'));
      await settle();
      expect(find.textContaining('7 items'), findsWidgets);
      // Nothing ticked, nothing to review; empty areas cannot be ticked.
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('clear-review')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('clear-water')))
            .onChanged,
        isNull,
      );

      await tick('foods');
      expect(find.text('Keep logged food as quick entries'), findsOneWidget);
      await tick('training-setup');
      await tester.ensureVisible(find.byKey(const ValueKey('clear-review')));
      await tester.tap(find.byKey(const ValueKey('clear-review')));
      await waitFor(tester, find.text('Delete for good?'));
      expect(
        find.textContaining('Cannot be cleared: Logged workouts remain'),
        findsOneWidget,
      );
      expect(
        find.text('2 logged entries kept as quick entries.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('clear-confirm')));
      await waitFor(tester, find.text('Deleted 3 items.'));
      await settle();

      final after = await domains();
      expect((after['foods'] as Map)['own'], 0);
      expect((after['diary'] as Map)['records'], 2);
      expect((after['training'] as Map)['records'], greaterThan(0));
      final backups = await tester.runAsync(
        () => Directory('${dir.path}/recovery').list().toList(),
      );
      expect(
        backups!.single.path.split('/').last,
        startsWith('before-delete-'),
      );
      // The cleared area has nothing left to tick.
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('clear-foods')))
            .onChanged,
        isNull,
      );

      // Logged workouts and their setup together can go.
      await tick('workouts');
      await tick('training-setup');
      await tester.tap(find.byKey(const ValueKey('clear-review')));
      await waitFor(tester, find.text('Delete for good?'));
      expect(find.textContaining('Cannot be cleared'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('clear-confirm')));
      await waitFor(tester, find.text('Deleted 17 items.'));
      await settle();
      expect(((await domains())['training'] as Map)['records'], 0);
      expect(
        await pumped(tester, profile.call<List<Object?>>('store list')),
        isEmpty,
      );
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
