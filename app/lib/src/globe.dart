import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// Country outlines from Natural Earth (public domain), packaged by
/// tool/package_globe.dart. Drawn on the phone; nothing is fetched.
final class GlobeOutline {
  GlobeOutline(this.countries);
  factory GlobeOutline.fromJson(Map<String, Object?> json) {
    if (json['format'] != 'bodytmi-globe/1') {
      throw const FormatException('Not a bodytmi-globe/1 file.');
    }
    return GlobeOutline([
      for (final c in (json['countries']! as List).cast<Map>())
        (
          name: '${c['name']}',
          rings: [
            for (final r in (c['rings']! as List).cast<List>())
              [for (final v in r) (v as num).toDouble()],
          ],
        ),
    ]);
  }

  /// Each ring is flat `lon, lat, lon, lat, ...` in degrees.
  final List<({String name, List<List<double>> rings})> countries;

  static Future<GlobeOutline>? _loaded;
  static Future<GlobeOutline> load() => _loaded ??= rootBundle
      .loadString('assets/globe.json')
      .then(
        (t) => GlobeOutline.fromJson(jsonDecode(t) as Map<String, Object?>),
      );

  /// The country containing [lat], [lon] (even-odd over its rings), if any.
  String? countryAt(double lat, double lon) {
    for (final c in countries) {
      var inside = false;
      for (final r in c.rings) {
        for (var i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
          final (x1, y1, x2, y2) = (r[i], r[i + 1], r[j], r[j + 1]);
          if ((y1 > lat) != (y2 > lat) &&
              lon < (x2 - x1) * (lat - y1) / (y2 - y1) + x1) {
            inside = !inside;
          }
        }
      }
      if (inside) return c.name;
    }
    return null;
  }
}

const _rad = math.pi / 180;

/// Orthographic projection centred on ([centerLat], [centerLon]) onto a
/// sphere of [radius], y up: the point, and whether it faces the viewer.
({double x, double y, bool visible}) projectGlobe(
  double lat,
  double lon,
  double centerLat,
  double centerLon, {
  double radius = 1,
}) {
  final p = lat * _rad, l = (lon - centerLon) * _rad, p0 = centerLat * _rad;
  final cosC =
      math.sin(p0) * math.sin(p) + math.cos(p0) * math.cos(p) * math.cos(l);
  return (
    x: radius * math.cos(p) * math.sin(l),
    y:
        radius *
        (math.cos(p0) * math.sin(p) - math.sin(p0) * math.cos(p) * math.cos(l)),
    visible: cosC >= 0,
  );
}

/// The latitude and longitude under point ([x], [y]) (y up) of the globe
/// centred on ([centerLat], [centerLon]), or null off the globe.
({double lat, double lon})? unprojectGlobe(
  double x,
  double y,
  double centerLat,
  double centerLon, {
  double radius = 1,
}) {
  final rho = math.sqrt(x * x + y * y);
  if (rho > radius) return null;
  if (rho == 0) return (lat: centerLat, lon: centerLon);
  final c = math.asin(rho / radius), p0 = centerLat * _rad;
  final lat = math.asin(
    math.cos(c) * math.sin(p0) + y * math.sin(c) * math.cos(p0) / rho,
  );
  var lon =
      centerLon +
      math.atan2(
            x * math.sin(c),
            rho * math.cos(c) * math.cos(p0) - y * math.sin(c) * math.sin(p0),
          ) /
          _rad;
  lon = (lon + 540) % 360 - 180;
  return (lat: lat / _rad, lon: lon);
}

/// Opens the globe at [lat], [lon] (or over Europe) and returns the picked
/// point, or null when cancelled.
Future<({double lat, double lon})?> pickOnGlobe(
  BuildContext context, {
  double? lat,
  double? lon,
}) => Navigator.of(context).push(
  MaterialPageRoute<({double lat, double lon})>(
    fullscreenDialog: true,
    builder: (_) => GlobePicker(lat: lat, lon: lon),
  ),
);

/// Drag to turn the globe, pinch to zoom, tap to place the pin.
final class GlobePicker extends StatefulWidget {
  const GlobePicker({super.key, this.lat, this.lon});
  final double? lat, lon;

  @override
  State<GlobePicker> createState() => _GlobePickerState();
}

final class _GlobePickerState extends State<GlobePicker> {
  late double centerLat = widget.lat ?? 50;
  late double centerLon = widget.lon ?? 10;
  double zoom = 1;
  late ({double lat, double lon})? pin = widget.lat == null
      ? null
      : (lat: widget.lat!, lon: widget.lon!);
  final outline = GlobeOutline.load();

  double _startZoom = 1;
  Offset? _last;

  double _radius(Size size) => size.shortestSide / 2 * 0.92 * zoom;

  void _tap(Offset local, Size size) {
    final r = _radius(size);
    final p = unprojectGlobe(
      local.dx - size.width / 2,
      size.height / 2 - local.dy,
      centerLat,
      centerLon,
      radius: r,
    );
    if (p != null) setState(() => pin = p);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(S.of(context).pickLocation),
      actions: [
        TextButton(
          onPressed: pin == null ? null : () => Navigator.pop(context, pin),
          child: Text(S.of(context).use),
        ),
      ],
    ),
    body: FutureBuilder<GlobeOutline>(
      future: outline,
      builder: (context, snapshot) {
        final o = snapshot.data;
        if (o == null) return const Center(child: CircularProgressIndicator());
        final country = pin == null ? null : o.countryAt(pin!.lat, pin!.lon);
        return Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = box.biggest;
                  return GestureDetector(
                    key: const ValueKey('globe'),
                    onTapUp: (d) => _tap(d.localPosition, size),
                    onScaleStart: (d) {
                      _startZoom = zoom;
                      _last = d.localFocalPoint;
                    },
                    onScaleUpdate: (d) => setState(() {
                      zoom = (_startZoom * d.scale).clamp(1, 40);
                      final delta = d.localFocalPoint - _last!;
                      _last = d.localFocalPoint;
                      // One radius of drag turns the globe about one radian.
                      final perPixel = 1 / _radius(size) / _rad;
                      centerLat = (centerLat + delta.dy * perPixel).clamp(
                        -89.9,
                        89.9,
                      );
                      centerLon =
                          ((centerLon - delta.dx * perPixel) + 540) % 360 - 180;
                    }),
                    child: CustomPaint(
                      size: size,
                      painter: _GlobePainter(
                        outline: o,
                        centerLat: centerLat,
                        centerLon: centerLon,
                        radius: _radius(size),
                        pin: pin,
                        sea: Theme.of(context).colorScheme.surfaceContainerHigh,
                        land: AppColors.of(context).chartFaint,
                        lines: AppColors.of(context).muted,
                        pinColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                children: [
                  Text(
                    pin == null
                        ? S.of(context).tapWhereYouLive
                        : '${_degrees(pin!.lat, S.of(context).north, S.of(context).south)}, '
                              '${_degrees(pin!.lon, S.of(context).east, S.of(context).west)}'
                              '${country == null ? '' : ' · $country'}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Muted(S.of(context).globeHelp),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  static String _degrees(double v, String plus, String minus) =>
      '${v.abs().toStringAsFixed(2)}° ${v < 0 ? minus : plus}';
}

final class _GlobePainter extends CustomPainter {
  _GlobePainter({
    required this.outline,
    required this.centerLat,
    required this.centerLon,
    required this.radius,
    required this.pin,
    required this.sea,
    required this.land,
    required this.lines,
    required this.pinColor,
  });
  final GlobeOutline outline;
  final double centerLat, centerLon, radius;
  final ({double lat, double lon})? pin;
  final Color sea, land, lines, pinColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    canvas.clipRect(Offset.zero & size);
    canvas.drawCircle(c, radius, Paint()..color = sea);

    Offset? at(double lat, double lon, {bool limb = false}) {
      final p = projectGlobe(lat, lon, centerLat, centerLon, radius: radius);
      if (!p.visible) {
        if (!limb) return null;
        // Hidden points are pushed onto the edge, so a ring crossing it
        // still fills correctly.
        final d = math.sqrt(p.x * p.x + p.y * p.y);
        if (d == 0) return null;
        return c + Offset(p.x / d * radius, -p.y / d * radius);
      }
      return c + Offset(p.x, -p.y);
    }

    final landPath = Path()..fillType = PathFillType.evenOdd;
    final border = Path();
    for (final country in outline.countries) {
      for (final r in country.rings) {
        var anyVisible = false;
        final ring = <Offset>[];
        for (var i = 0; i < r.length; i += 2) {
          final p = projectGlobe(
            r[i + 1],
            r[i],
            centerLat,
            centerLon,
            radius: radius,
          );
          anyVisible |= p.visible;
          ring.add(at(r[i + 1], r[i], limb: true) ?? c);
        }
        if (!anyVisible) continue;
        landPath.addPolygon(ring, true);
        border.addPolygon(ring, true);
      }
    }
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: c, radius: radius)),
    );
    canvas.drawPath(landPath, Paint()..color = land);
    canvas.drawPath(
      border,
      Paint()
        ..color = lines.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );

    // Graticule every 10° (every 1° when zoomed far in).
    final step = radius > 6000 ? 1 : (radius > 2500 ? 5 : 10);
    final grid = Paint()
      ..color = lines.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    void polyline(Iterable<(double, double)> points) {
      final path = Path();
      var open = false;
      for (final (lat, lon) in points) {
        final p = at(lat, lon);
        if (p == null) {
          open = false;
        } else if (open) {
          path.lineTo(p.dx, p.dy);
        } else {
          path.moveTo(p.dx, p.dy);
          open = true;
        }
      }
      canvas.drawPath(path, grid);
    }

    for (var lat = -90 + step; lat < 90; lat += step) {
      polyline([
        for (var lon = -180.0; lon <= 180; lon += 2) (lat.toDouble(), lon),
      ]);
    }
    for (var lon = -180; lon < 180; lon += step) {
      polyline([
        for (var lat = -90.0; lat <= 90; lat += 2) (lat, lon.toDouble()),
      ]);
    }
    canvas.restore();
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = lines.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke,
    );

    if (pin case final p?) {
      final o = at(p.lat, p.lon);
      if (o != null) {
        canvas.drawCircle(o, 7, Paint()..color = pinColor);
        canvas.drawCircle(
          o,
          7,
          Paint()
            ..color = sea
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GlobePainter old) =>
      old.centerLat != centerLat ||
      old.centerLon != centerLon ||
      old.radius != radius ||
      old.pin != pin ||
      old.land != land;
}
