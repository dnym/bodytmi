import 'package:material_ui/material_ui.dart';

/// One drawn part of the body map: an ellipse inside [rect], or a rounded
/// box when [box]. Coordinates are in a 100 × 212 figure.
typedef MapShape = ({Rect rect, bool box});

MapShape _o(double l, double t, double r, double b) =>
    (rect: Rect.fromLTRB(l, t, r, b), box: false);
MapShape _b(double l, double t, double r, double b) =>
    (rect: Rect.fromLTRB(l, t, r, b), box: true);

/// A shape and its mirror image across the figure's middle.
List<MapShape> _pair(MapShape s) => [
  s,
  (
    rect: Rect.fromLTRB(
      100 - s.rect.right,
      s.rect.top,
      100 - s.rect.left,
      s.rect.bottom,
    ),
    box: s.box,
  ),
];

/// Where each body-map region of the exercise dataset is drawn on the
/// front figure. The artwork is BodyTMI's own: a plain schematic, not
/// anatomy; a region only marks roughly where its muscle group sits.
final frontRegions = <String, List<MapShape>>{
  'neck': [_b(46, 22, 54, 29)],
  'trapezius': _pair(_o(38, 26, 47, 32)),
  'frontDeltoids': _pair(_o(26, 30, 40, 46)),
  'chest': _pair(_o(36.5, 33, 49.5, 51)),
  'biceps': _pair(_o(24, 47, 34, 68)),
  'forearms': _pair(_o(20, 70, 31, 96)),
  'abs': [_b(43.5, 52, 56.5, 88)],
  'obliques': _pair(_o(36, 52, 43, 86)),
  'quadriceps': _pair(_o(33, 92, 45, 146)),
  'adductors': _pair(_o(45.5, 96, 49.5, 128)),
};

/// The same for the back figure.
final backRegions = <String, List<MapShape>>{
  'neck': [_b(46, 22, 54, 29)],
  'upperBack': _pair(_o(36, 40, 49.5, 70)),
  'trapezius': [_o(40, 27, 60, 46)],
  'backDeltoids': _pair(_o(26, 30, 40, 46)),
  'triceps': _pair(_o(24, 47, 34, 68)),
  'forearms': _pair(_o(20, 70, 31, 96)),
  'lowerBack': [_b(41, 71, 59, 88)],
  'gluteal': _pair(_o(36, 89, 49.5, 111)),
  'hamstrings': _pair(_o(34, 113, 46, 148)),
  'calves': _pair(_o(35, 153, 46, 190)),
};

/// Parts drawn on both figures that no region covers: head, hands, the
/// front of the lower legs (or nothing behind them) and feet.
List<MapShape> _plain(bool front) => [
  _o(42, 2, 58, 22),
  ..._pair(_o(18, 97, 27, 108)),
  if (front) ..._pair(_o(36, 152, 45, 192)),
  ..._pair(_o(34, 194, 47, 204)),
];

/// A front and a back figure with each region filled by the colour
/// [colors] gives it; regions it does not name stay neutral.
final class MuscleMap extends StatelessWidget {
  const MuscleMap({super.key, required this.colors, this.labels});

  /// Region name → fill colour.
  final Map<String, Color> colors;

  /// The words under the figures ("Front", "Back").
  final (String, String)? labels;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget figure(bool front, String? label) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 110,
          height: 233,
          child: CustomPaint(
            painter: _MapPainter(
              front ? frontRegions : backRegions,
              _plain(front),
              colors,
              scheme.surfaceContainerHighest,
              scheme.outline,
            ),
          ),
        ),
        if (label != null)
          Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [figure(true, labels?.$1), figure(false, labels?.$2)],
    );
  }
}

final class _MapPainter extends CustomPainter {
  _MapPainter(this.regions, this.plain, this.colors, this.neutral, this.line);
  final Map<String, List<MapShape>> regions;
  final List<MapShape> plain;
  final Map<String, Color> colors;
  final Color neutral, line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 212);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = line;
    void draw(MapShape s, Color fill) {
      final paint = Paint()..color = fill;
      if (s.box) {
        final r = RRect.fromRectAndRadius(s.rect, const Radius.circular(3));
        canvas
          ..drawRRect(r, paint)
          ..drawRRect(r, stroke);
      } else {
        canvas
          ..drawOval(s.rect, paint)
          ..drawOval(s.rect, stroke);
      }
    }

    for (final s in plain) {
      draw(s, neutral);
    }
    for (final e in regions.entries) {
      for (final s in e.value) {
        draw(s, colors[e.key] ?? neutral);
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.colors.toString() != colors.toString() ||
      old.neutral != neutral ||
      old.line != line;
}
