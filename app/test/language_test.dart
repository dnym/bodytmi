import 'dart:convert';
import 'dart:io';

import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_app/src/language.dart';
import 'package:bodytmi_app/src/lock.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/unlock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test.dart' show FakeKeyStore, waitFor;

/// The saved language translates the lock screen and the app, and the
/// choice in More is kept beside the profile.
void main() {
  final clock = DateTime(2026, 11, 18, 9, 30);
  late Directory dir;
  late String path;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bodytmi-language-');
    path = '${dir.path}/p.sqlite';
    await buildDemoProfile(path, now: clock);
  });
  tearDown(() async {
    appLanguage.value = AppLanguage.phone;
    await dir.delete(recursive: true);
  });

  testWidgets('Swedish from the lock screen on; switching back to English', (
    tester,
  ) async {
    final keys = FakeKeyStore();
    await tester.runAsync(() async {
      final p = await ProfileClient.open(path, keyStore: keys);
      await p.setLock(LockMode.passphrase, passphrase: 'correct horse');
      await p.close();
    });
    File('$path.language.json').writeAsStringSync(
      jsonEncode({'schemaVersion': 1, 'language': 'swedish'}),
    );
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    await tester.pumpWidget(
      BodyTmiRoot(path: path, keyStore: keys, clock: clock),
    );
    await settle(tester);
    expect(find.text('BodyTMI är låst'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'correct horse');
    await tester.tap(find.text('Lås upp med lösenfras'));
    await settle(tester);
    await waitFor(tester, find.text('VIKTTREND'));
    expect(find.text('Onsdag 18 november'), findsOneWidget);
    expect(find.text('MATBUDGET'), findsOneWidget);
    expect(find.textContaining('kcal kvar'), findsOneWidget);
    // Material's own text follows too.
    expect(
      MaterialLocalizations.of(
        tester.element(find.text('VIKTTREND')),
      ).cancelButtonLabel,
      'Avbryt',
    );

    await tester.tap(find.text('Per tid'));
    await settle(tester);
    expect(find.text('nu'), findsOneWidget);
    expect(find.textContaining('Frukost ·'), findsOneWidget);
    expect(find.textContaining('Sov '), findsOneWidget);

    await tester.tap(find.text('Mer'));
    await settle(tester);
    expect(find.text('Enhetsupplåsning'), findsOneWidget);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await settle(tester);
    expect(find.text('Device unlock'), findsOneWidget);
    expect(find.text('Enhetsupplåsning'), findsNothing);
    expect(
      jsonDecode(File('$path.language.json').readAsStringSync())['language'],
      'english',
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
    });
  });
}
