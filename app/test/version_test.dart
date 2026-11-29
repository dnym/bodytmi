import 'dart:io';

import 'package:bodytmi_app/src/about.dart';
import 'package:bodytmi_app/src/theme.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The release version is written once in core; the app's pubspec, the
/// repository packages and the licence shown in the app must agree with it.
void main() {
  test('pubspec versions match the application version', () {
    final app = RegExp(
      r'^version: (\d+)\.(\d+)\.(\d+)\+(\d+)$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!;
    expect('${app[1]}.${app[2]}.${app[3]}', applicationVersion);
    // versionCode = major*10000 + minor*100 + patch.
    expect(
      int.parse(app[4]!),
      int.parse(app[1]!) * 10000 +
          int.parse(app[2]!) * 100 +
          int.parse(app[3]!),
    );
    for (final path in [
      '../pubspec.yaml',
      for (final p in Directory('../packages').listSync())
        if (File('${p.path}/pubspec.yaml').existsSync())
          '${p.path}/pubspec.yaml',
    ]) {
      expect(
        RegExp(
          r'^version: (.+)$',
          multiLine: true,
        ).firstMatch(File(path).readAsStringSync())![1],
        applicationVersion,
        reason: path,
      );
    }
  });

  test('the licence shown in the app is the repository licence', () {
    expect(bodytmiLicence, File('../LICENSE').readAsStringSync());
  });

  testWidgets('About shows the version and opens the licences', (tester) async {
    registerLicences();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: const Scaffold(
          body: SingleChildScrollView(child: AboutSection()),
        ),
      ),
    );
    expect(find.text('BodyTMI $applicationVersion'), findsOneWidget);
    await tester.tap(find.text('Licences'));
    await tester.pumpAndSettle();
    expect(find.text('Livsmedelsverket food composition data'), findsOneWidget);
    expect(find.text('Natural Earth country outlines'), findsOneWidget);
    expect(find.text('OpenExerciseDB exercise data'), findsOneWidget);
  });
}
