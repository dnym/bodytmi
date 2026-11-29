import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/program_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

/// Leaving an editor with unsaved changes asks first; an untouched one
/// just closes.
void main() {
  testWidgets('leaving with unsaved changes asks first', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-discard-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await tester.binding.setSurfaceSize(const Size(480, 2000));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openProgramStart(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('New workout'));
      await settle();

      for (final editor in ['New workout', 'New program']) {
        // Untouched: back just closes.
        await tester.ensureVisible(find.text(editor).last);
        await tester.tap(find.text(editor).last);
        await settle();
        await tester.pageBack();
        await settle();
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.text('YOUR WORKOUTS'), findsOneWidget);

        // Changed: back asks; keep editing stays, discard leaves.
        await tester.ensureVisible(find.text(editor).last);
        await tester.tap(find.text(editor).last);
        await waitFor(tester, find.byType(TextField));
        await settle();
        await tester.enterText(find.byType(TextField).first, 'Mine');
        await tester.pageBack();
        await settle();
        expect(find.text('Discard changes?'), findsOneWidget);
        await tester.tap(find.text('Keep editing'));
        await settle();
        expect(find.text('Mine'), findsOneWidget);
        await tester.pageBack();
        await settle();
        await tester.tap(find.text('Discard'));
        await settle();
        expect(find.text('YOUR WORKOUTS'), findsOneWidget);
      }
    } finally {
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
      });
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
