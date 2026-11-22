import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_app/src/app.dart';
import 'package:bodytmi_app/src/globe.dart';
import 'package:bodytmi_app/src/profile.dart';
import 'package:bodytmi_app/src/profile_facts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'gym_start_test.dart' show pumped;
import 'lock_test.dart' show FakeKeyStore, waitFor;

void main() {
  test('orthographic projection round-trips, also far north', () {
    for (final (lat, lon, cLat, cLon) in [
      (59.3293, 18.0686, 60.0, 15.0),
      (67.8558, 20.2253, 75.0, 20.0),
      (-33.9, 151.2, -30.0, 140.0),
      (0.0, 179.9, 0.0, -170.0),
    ]) {
      final p = projectGlobe(lat, lon, cLat, cLon, radius: 300);
      expect(p.visible, isTrue);
      final back = unprojectGlobe(p.x, p.y, cLat, cLon, radius: 300)!;
      expect(back.lat, closeTo(lat, 1e-9));
      expect(back.lon, closeTo(lon, 1e-9));
    }
    expect(projectGlobe(0, 180, 0, 0).visible, isFalse);
    expect(unprojectGlobe(1.01, 0, 0, 0), isNull);
  });

  test('the packaged outlines name the country under a point', () {
    final outline = GlobeOutline.fromJson(
      jsonDecode(File('assets/globe.json').readAsStringSync())
          as Map<String, Object?>,
    );
    expect(outline.countryAt(59.3293, 18.0686), 'Sweden');
    expect(outline.countryAt(67.8558, 20.2253), 'Sweden'); // Kiruna
    expect(outline.countryAt(60.17, 24.94), 'Finland');
    expect(outline.countryAt(57.0, 20.0), isNull); // the Baltic Sea
  });

  testWidgets('pick a location on the globe for About you', (tester) async {
    late Directory dir;
    late ProfileClient profile;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('bodytmi-globe-');
      profile = await ProfileClient.open(
        '${dir.path}/p.sqlite',
        keyStore: FakeKeyStore(),
      );
    });
    try {
      await tester.binding.setSurfaceSize(const Size(480, 2400));
      await tester.pumpWidget(BodyTmiApp(profile: profile));
      await tester.pump(const Duration(milliseconds: 300));
      openProfileFacts(tester.element(find.byType(Scaffold).first));
      await waitFor(tester, find.text('Pick on globe'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Latitude'),
        '67,8558',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Longitude'),
        '20,2253',
      );
      await tester.tap(find.text('Pick on globe'));
      await waitFor(tester, find.byKey(const ValueKey('globe')));
      await tester.pump(const Duration(seconds: 1));
      await waitFor(tester, find.textContaining('Sweden'));
      // Opened centred on the current point; tapping the centre keeps it.
      expect(find.text('67.86° N, 20.23° E · Sweden'), findsOneWidget);
      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('globe'))));
      await tester.pump();
      expect(find.text('67.86° N, 20.23° E · Sweden'), findsOneWidget);
      // Dragging turns the globe; the pin stays where it was put.
      await tester.drag(
        find.byKey(const ValueKey('globe')),
        const Offset(0, 120),
      );
      await tester.pump();
      expect(find.text('67.86° N, 20.23° E · Sweden'), findsOneWidget);
      await tester.tap(find.text('Use'));
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Latitude'))
            .controller!
            .text,
        '67.8558',
      );
    } finally {
      await pumped(tester, profile.close());
      await tester.runAsync(() => dir.delete(recursive: true));
    }
  });
}
