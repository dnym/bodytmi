import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'theme.dart';

/// A titled card section (design A).
final class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    this.onOpen,
    required this.child,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;

  /// When set, the whole card (title with a chevron) opens the area's
  /// screen; buttons inside the card keep their own actions.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: onOpen == null ? Clip.none : Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null || trailing != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    if (title != null && onOpen != null)
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(child: SectionLabel(title!)),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: AppColors.of(context).muted,
                            ),
                          ],
                        ),
                      )
                    else if (title != null)
                      Expanded(child: SectionLabel(title!))
                    else
                      const Spacer(),
                    ?trailing,
                  ],
                ),
              ),
            child,
          ],
        ),
      ),
    ),
  );
}

/// Small upper-case label.
final class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
      color: AppColors.of(context).muted,
    ),
  );
}

/// A rounded tag; [warn] uses the warning tone.
final class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.warn = false});
  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: warn ? c.warnSoft : c.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: warn ? c.warn : Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// A large figure with a unit, e.g. `83.6 kg`.
final class BigFigure extends StatelessWidget {
  const BigFigure(this.value, {super.key, this.unit});
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: value,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.5,
          ),
        ),
        if (unit != null)
          TextSpan(
            text: ' $unit',
            style: TextStyle(fontSize: 15, color: AppColors.of(context).muted),
          ),
      ],
    ),
  );
}

/// Secondary text.
final class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.align});
  final String text;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    style: TextStyle(fontSize: 13, color: AppColors.of(context).muted),
  );
}

/// A thin progress bar; [fraction] is clamped to 0–1.
final class Meter extends StatelessWidget {
  const Meter(this.fraction, {super.key});
  final double fraction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: fraction.clamp(0, 1),
        minHeight: 8,
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
    ),
  );
}

/// A message for an empty section, never a fake zero.
final class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Muted(text),
  );
}

/// A simple line chart of values (oldest first), with an optional fainter
/// raw series behind it.
/// A line chart scaled to its data (not to zero). With [xs] (and [rawXs])
/// points are placed by those values, e.g. days, so gaps show as gaps;
/// otherwise evenly. With [yLabel] the lowest and highest values are drawn
/// as labelled guide lines, so the scale is visible.
final class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.values,
    this.raw = const [],
    this.xs,
    this.rawXs,
    this.yLabel,
    this.height = 80,
  });

  final List<double> values;
  final List<double> raw;
  final List<double>? xs;
  final List<double>? rawXs;
  final String Function(double)? yLabel;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(
      size: Size.infinite,
      painter: _LinePainter(
        values,
        raw,
        xs,
        rawXs,
        yLabel,
        Theme.of(context).colorScheme.primary,
        AppColors.of(context).chartFaint,
        AppColors.of(context).muted,
      ),
    ),
  );
}

final class _LinePainter extends CustomPainter {
  _LinePainter(
    this.values,
    this.raw,
    this.xs,
    this.rawXs,
    this.yLabel,
    this.color,
    this.faint,
    this.muted,
  );
  final List<double> values;
  final List<double> raw;
  final List<double>? xs;
  final List<double>? rawXs;
  final String Function(double)? yLabel;
  final Color color;
  final Color faint;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...values, ...raw];
    if (all.length < 2) return;
    final lo = all.reduce((a, b) => a < b ? a : b);
    final hi = all.reduce((a, b) => a > b ? a : b);
    final span = hi - lo == 0 ? 1 : hi - lo;
    final allX = [...?xs, ...?rawXs];
    final x0 = allX.isEmpty ? 0.0 : allX.reduce((a, b) => a < b ? a : b);
    final x1 = allX.isEmpty ? 0.0 : allX.reduce((a, b) => a > b ? a : b);
    TextPainter label(double v) => TextPainter(
      text: TextSpan(
        text: yLabel!(v),
        style: TextStyle(fontSize: 10, color: muted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final labels = yLabel == null ? null : (label(hi), label(lo));
    final right = labels == null
        ? 0.0
        : 6 +
              (labels.$1.width > labels.$2.width
                  ? labels.$1.width
                  : labels.$2.width);
    final width = size.width - right;
    double y(double v) => 4 + (size.height - 8) * (1 - (v - lo) / span);
    Path path(List<double> v, List<double>? at) {
      final p = Path();
      for (var i = 0; i < v.length; i++) {
        final x = at != null && x1 > x0
            ? width * (at[i] - x0) / (x1 - x0)
            : v.length == 1
            ? 0.0
            : width * i / (v.length - 1);
        i == 0 ? p.moveTo(x, y(v[i])) : p.lineTo(x, y(v[i]));
      }
      return p;
    }

    if (labels != null) {
      final guide = Paint()
        ..color = faint
        ..strokeWidth = 1;
      for (final (v, t) in [(hi, labels.$1), (lo, labels.$2)]) {
        canvas.drawLine(Offset(0, y(v)), Offset(width, y(v)), guide);
        t.paint(
          canvas,
          Offset(
            width + 6,
            (y(v) - t.height / 2).clamp(0, size.height - t.height),
          ),
        );
      }
    }
    if (raw.length > 1) {
      canvas.drawPath(
        path(raw, rawXs),
        Paint()
          ..color = faint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawPath(
      path(values, xs),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values ||
      old.raw != raw ||
      old.xs != xs ||
      old.color != color;
}

/// Round grid steps for an axis from 0 to [max]: 1, 2, 2.5 or 5 times a
/// power of ten, giving three to five lines; returns (step, top).
(double, double) niceAxis(double max) {
  if (max <= 0) return (1, 1);
  var magnitude = 1.0;
  while (magnitude * 10 <= max) {
    magnitude *= 10;
  }
  while (magnitude > max) {
    magnitude /= 10;
  }
  for (final m in [0.5, 1.0, 2.0, 2.5, 5.0, 10.0]) {
    final step = m * magnitude;
    if (max / step <= 5) return (step, (max / step).ceil() * step);
  }
  return (10 * magnitude, (max / (10 * magnitude)).ceil() * 10 * magnitude);
}

/// Bars from zero with labelled horizontal grid lines (so a bar's height
/// reads as a number). A null value leaves a gap, never a zero bar.
final class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.label,
    this.height = 120,
    this.goals,
    this.goalLine,
  });
  final List<double?> values;

  /// Each bar's goal (same length as [values]); a bar below its goal is
  /// drawn faded. Null: no goals.
  final List<double?>? goals;

  /// A dashed line at this value (the goal in force now).
  final double? goalLine;

  /// Formats a grid value, e.g. `10 000`.
  final String Function(double) label;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(
      size: Size.infinite,
      painter: _BarPainter(
        values,
        label,
        goals,
        goalLine,
        Theme.of(context).colorScheme.primary,
        AppColors.of(context).chartFaint,
        AppColors.of(context).muted,
      ),
    ),
  );
}

final class _BarPainter extends CustomPainter {
  _BarPainter(
    this.values,
    this.label,
    this.goals,
    this.goalLine,
    this.color,
    this.faint,
    this.muted,
  );
  final List<double?> values;
  final List<double?>? goals;
  final double? goalLine;
  final String Function(double) label;
  final Color color, faint, muted;

  @override
  void paint(Canvas canvas, Size size) {
    final max = [
      ...values,
      goalLine,
    ].fold<double>(0, (m, v) => (v ?? 0) > m ? v! : m);
    final (step, top) = niceAxis(max);
    final lines = [for (var v = 0.0; v <= top + step / 2; v += step) v];
    final painters = [
      for (final v in lines)
        TextPainter(
          text: TextSpan(
            text: label(v),
            style: TextStyle(fontSize: 10, color: muted),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    final labelWidth = painters.fold<double>(
      0,
      (m, p) => p.width > m ? p.width : m,
    );
    final chartWidth = size.width - labelWidth - 6;
    const topPad = 6.0;
    final chartHeight = size.height - topPad - 6;
    double y(double v) => topPad + chartHeight * (1 - v / top);
    final grid = Paint()
      ..color = faint
      ..strokeWidth = 1;
    for (var i = 0; i < lines.length; i++) {
      final ly = y(lines[i]);
      canvas.drawLine(Offset(0, ly), Offset(chartWidth, ly), grid);
      final p = painters[i];
      p.paint(canvas, Offset(chartWidth + 6, ly - p.height / 2));
    }
    if (values.isEmpty) return;
    final slot = chartWidth / values.length;
    final gap = values.length > 30 ? 0.5 : (slot * 0.2).clamp(1.0, 6.0);
    final bar = Paint()..color = color;
    final below = Paint()..color = color.withValues(alpha: 0.4);
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null || v <= 0) continue;
      final goal = goals == null || i >= goals!.length ? null : goals![i];
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            i * slot + gap / 2,
            y(v),
            (i + 1) * slot - gap / 2,
            y(0),
          ),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        ),
        goal != null && v < goal ? below : bar,
      );
    }
    if (goalLine case final double g when g > 0) {
      final line = Paint()
        ..color = muted
        ..strokeWidth = 1.5;
      final gy = y(g);
      for (var x = 0.0; x < chartWidth; x += 8) {
        canvas.drawLine(
          Offset(x, gy),
          Offset((x + 4).clamp(0, chartWidth), gy),
          line,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.values != values ||
      old.goals != goals ||
      old.goalLine != goalLine ||
      old.color != color;
}

/// Asks before deleting something for good; true when confirmed. [action]
/// labels the red button (default "Delete for good").
Future<bool> confirmDeleteForGood(
  BuildContext context, {
  required String title,
  required String body,
  String? action,
}) async {
  final s = S.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action ?? s.deleteForGood),
            ),
          ],
        ),
      ) ==
      true;
}

/// What to do with something that has history: keep it archived, or
/// delete it together with that history.
enum ArchiveOrDelete { archive, delete }

/// Offers Archive (keeps history) next to a red delete button labelled
/// [deleteLabel] (none when null); [canArchive] false hides Archive.
/// Null on cancel.
Future<ArchiveOrDelete?> askArchiveOrDelete(
  BuildContext context, {
  required String title,
  required String body,
  String? deleteLabel,
  bool canArchive = true,
  String? archiveLabel,
}) {
  final s = S.of(context);
  return showDialog<ArchiveOrDelete>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        if (canArchive)
          TextButton(
            onPressed: () => Navigator.pop(context, ArchiveOrDelete.archive),
            child: Text(archiveLabel ?? s.archiveWorkout),
          ),
        if (deleteLabel != null)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, ArchiveOrDelete.delete),
            child: Text(deleteLabel),
          ),
      ],
    ),
  );
}

/// Keeps [child] built while it is scrolled out of a lazy list, so a card
/// that loads its own data does not reload (and change height) on return.
final class KeepAliveBox extends StatefulWidget {
  const KeepAliveBox({super.key, required this.child});
  final Widget child;

  @override
  State<KeepAliveBox> createState() => _KeepAliveBoxState();
}

final class _KeepAliveBoxState extends State<KeepAliveBox>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
