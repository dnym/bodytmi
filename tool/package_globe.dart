// Packages a Natural Earth admin-0 countries GeoJSON (for example from
// https://geojson-maps.kyd.au/, data from https://www.naturalearthdata.com/,
// public domain) as the app's globe outline asset.
//
// Usage: dart run tool/package_globe.dart IN.geo.json OUT.json
//
// Output `bodytmi-globe/1`: {format, source, countries: [{name, rings:
// [[lon, lat, lon, lat, ...]]}]}, coordinates rounded to 0.01° (about
// 1 km), consecutive duplicate points dropped. Holes are kept as rings
// (drawn even-odd).
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('Usage: dart run tool/package_globe.dart IN OUT');
    exit(64);
  }
  final input = jsonDecode(File(args[0]).readAsStringSync()) as Map;
  final countries = <Map<String, Object?>>[];
  for (final f in (input['features'] as List).cast<Map<String, Object?>>()) {
    final g = f['geometry'] as Map;
    final polygons = switch (g['type']) {
      'Polygon' => [g['coordinates'] as List<Object?>],
      'MultiPolygon' => (g['coordinates'] as List).cast<List<Object?>>(),
      final t => throw FormatException('Unsupported geometry $t'),
    };
    final rings = <List<num>>[];
    for (final polygon in polygons) {
      for (final ring in polygon.cast<List<Object?>>()) {
        final flat = <num>[];
        for (final p in ring.cast<List<Object?>>()) {
          num r(num v) {
            final x = (v.toDouble() * 100).round();
            return x % 100 == 0 ? x ~/ 100 : x / 100;
          }

          final lon = r(p[0] as num), lat = r(p[1] as num);
          if (flat.length >= 2 &&
              flat[flat.length - 2] == lon &&
              flat.last == lat) {
            continue;
          }
          flat.addAll([lon, lat]);
        }
        if (flat.length >= 8) rings.add(flat);
      }
    }
    final props = f['properties'] as Map;
    countries.add({'name': props['name'] ?? props['admin'], 'rings': rings});
  }
  countries.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
  File(args[1]).writeAsStringSync(
    jsonEncode({
      'format': 'bodytmi-globe/1',
      'source':
          'Natural Earth admin-0 countries (public domain), '
          'https://www.naturalearthdata.com/',
      'countries': countries,
    }),
  );
}
