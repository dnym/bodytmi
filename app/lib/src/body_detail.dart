import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

/// 4 weeks, 12 weeks or a year, for one chart.
final class PeriodChoice extends StatelessWidget {
  const PeriodChoice({super.key, required this.weeks, required this.onChanged});
  final int weeks;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
    segments: const [
      ButtonSegment(value: 4, label: Text('4 wk')),
      ButtonSegment(value: 12, label: Text('12 wk')),
      ButtonSegment(value: 52, label: Text('1 yr')),
    ],
    selected: {weeks},
    showSelectedIcon: false,
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
    onSelectionChanged: (s) => onChanged(s.single),
  );
}

/// [child] under a period choice.
final class _WithPeriod extends StatelessWidget {
  const _WithPeriod({
    required this.weeks,
    required this.onChanged,
    required this.child,
  });
  final int weeks;
  final ValueChanged<int> onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: PeriodChoice(weeks: weeks, onChanged: onChanged),
      ),
      const SizedBox(height: 12),
      child,
    ],
  );
}

Future<void> openSteps(BuildContext context, {DateTime? clock}) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => StepsScreen(clock: clock)));

Future<void> openHeartRate(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => HeartRateScreen(clock: clock)),
    );

/// Observations of [measure] from [weeks] weeks back through today, by
/// date, skipping deleted ones.
Future<List<Map<String, Object?>>> _daily(
  ProfileClient p,
  String measure,
  DateTime today,
  int weeks,
) async => [
  for (final o in await p.call<List<Object?>>('observation list', {
    'measure': measure,
    'from': isoDate(today.subtract(Duration(days: weeks * 7 - 1))),
    'until': isoDate(today.add(const Duration(days: 1))),
  }))
    if ((o! as Map)['deleted'] != true)
      (o as Map)['observation']! as Map<String, Object?>,
];

DateTime _today(DateTime? clock) {
  final now = clock ?? DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

double _dayNumber(String date) =>
    DateTime.parse('${date}T00:00:00Z').millisecondsSinceEpoch /
    Duration.millisecondsPerDay;

/// Daily step counts: bars per day (4 weeks) or weekly daily averages,
/// averages over the days that have a count, and the recent days.
final class StepsScreen extends StatefulWidget {
  const StepsScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

final class _StepsScreenState extends State<StepsScreen> {
  int weeks = 4;

  Future<Map<String, double>> _load(ProfileClient p) async {
    final byDate = <String, double>{};
    for (final o in await _daily(p, 'steps', _today(widget.clock), weeks)) {
      final date = o['date'] as String?;
      final v = double.tryParse('${at(o, ['value', 'value'])}');
      if (date == null || v == null) continue;
      // Two sources for one day (say a phone and an import) are the same
      // walking counted twice: the higher count stands.
      if (v > (byDate[date] ?? -1)) byDate[date] = v;
    }
    return byDate;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Steps')),
    body: ProfileLoader<Map<String, double>>(
      key: ValueKey(weeks),
      load: _load,
      builder: (context, byDate) {
        final f = Fmt.of(context);
        final today = _today(widget.clock);
        final days = [
          for (var i = weeks * 7 - 1; i >= 0; i--)
            isoDate(today.subtract(Duration(days: i))),
        ];
        final known = [
          for (final d in days)
            if (byDate[d] != null) byDate[d]!,
        ];
        // Daily bars for four weeks, otherwise each week's daily average
        // over the days it has a count for.
        final bars = <(String, double?)>[];
        if (weeks == 4) {
          for (final d in days) {
            bars.add((d, byDate[d]));
          }
        } else {
          for (var w = 0; w < weeks; w++) {
            final week = days.sublist(w * 7, w * 7 + 7);
            final v = [
              for (final d in week)
                if (byDate[d] != null) byDate[d]!,
            ];
            bars.add((
              week.first,
              v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length,
            ));
          }
        }
        final best = byDate.entries.isEmpty
            ? null
            : byDate.entries.reduce((a, b) => a.value >= b.value ? a : b);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            SectionCard(
              title: weeks == 4 ? 'Per day' : 'Daily average per week',
              child: _WithPeriod(
                weeks: weeks,
                onChanged: (w) => setState(() => weeks = w),
                child: known.isEmpty
                    ? const EmptyNote('No step counts in this period.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BigFigure(
                            f.number(
                              known.reduce((a, b) => a + b) / known.length,
                              digits: 0,
                            ),
                            unit: 'steps a day',
                          ),
                          Muted(
                            'Average of the ${known.length} of ${days.length} '
                            'days with a count; days without one are left out, '
                            'not counted as zero.',
                          ),
                          const SizedBox(height: 12),
                          _Bars(bars),
                          const SizedBox(height: 4),
                          Muted(
                            '${f.shortDateYear(days.first)} – '
                            '${f.shortDateYear(days.last)}',
                          ),
                          if (best != null)
                            Muted(
                              'Most: ${f.number(best.value, digits: 0)} on '
                              '${f.shortDateYear(best.key)}',
                            ),
                        ],
                      ),
              ),
            ),
            SectionCard(
              title: 'Recent days',
              child: Column(
                children: [
                  for (final d in days.reversed.take(14))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(f.longDate(DateTime.parse(d)))),
                          Text(
                            byDate[d] == null
                                ? '–'
                                : f.number(byDate[d], digits: 0),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Bars scaled to the largest value; a missing value leaves a gap.
final class _Bars extends StatelessWidget {
  const _Bars(this.bars);
  final List<(String, double?)> bars;

  @override
  Widget build(BuildContext context) {
    final max = bars.fold<double>(1, (m, b) => (b.$2 ?? 0) > m ? b.$2! : m);
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (_, v) in bars)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: bars.length > 30 ? 0.5 : 2,
                ),
                child: v == null
                    ? const SizedBox()
                    : FractionallySizedBox(
                        heightFactor: (v / max).clamp(0.02, 1),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Daily heart rate (lowest, mean and highest of each day): the lowest
/// charted with the mean faint behind it, period averages and recent days.
final class HeartRateScreen extends StatefulWidget {
  const HeartRateScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<HeartRateScreen> createState() => _HeartRateScreenState();
}

final class _HeartRateScreenState extends State<HeartRateScreen> {
  int weeks = 12;

  Future<Map<String, Map<String, double>>> _load(ProfileClient p) async {
    final days = <String, Map<String, double>>{};
    for (final o in await _daily(
      p,
      'heart-rate',
      _today(widget.clock),
      weeks,
    )) {
      final stat = at(o, ['attributes', 'statistic']);
      final value = double.tryParse('${at(o, ['value', 'value'])}');
      if (o['date'] == null || stat == null || value == null) continue;
      (days['${o['date']}'] ??= {})['$stat'] = value;
    }
    return days;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Heart rate')),
    body: ProfileLoader<Map<String, Map<String, double>>>(
      key: ValueKey(weeks),
      load: _load,
      builder: (context, days) {
        final f = Fmt.of(context);
        final dates = days.keys.toList()..sort();
        final lows = [
          for (final d in dates)
            if (days[d]!['min'] != null) d,
        ];
        final means = [
          for (final d in dates)
            if (days[d]!['mean'] != null) d,
        ];
        double avg(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
        String bpm(double? v) => v == null ? '–' : f.number(v, digits: 0);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            SectionCard(
              title: 'Daily lowest',
              child: _WithPeriod(
                weeks: weeks,
                onChanged: (w) => setState(() => weeks = w),
                child: lows.isEmpty
                    ? const EmptyNote('No heart rate in this period.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BigFigure(
                            bpm(avg([for (final d in lows) days[d]!['min']!])),
                            unit: 'bpm on average',
                          ),
                          Muted(
                            'Mean of each day\'s lowest over ${lows.length} '
                            'days; lowest ${bpm(lows.map((d) => days[d]!['min']!).reduce((a, b) => a < b ? a : b))}.',
                          ),
                          const SizedBox(height: 12),
                          if (lows.length > 1)
                            LineChart(
                              values: [for (final d in lows) days[d]!['min']!],
                              xs: [for (final d in lows) _dayNumber(d)],
                              raw: [for (final d in means) days[d]!['mean']!],
                              rawXs: [for (final d in means) _dayNumber(d)],
                              yLabel: (v) => f.number(v, digits: 0),
                              height: 140,
                            ),
                          const SizedBox(height: 4),
                          Muted(
                            '${f.shortDateYear(lows.first)} – '
                            '${f.shortDateYear(lows.last)} · strong line: '
                            'daily lowest, faint line: daily mean',
                          ),
                        ],
                      ),
              ),
            ),
            SectionCard(
              title: 'Recent days',
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(child: SizedBox()),
                      for (final h in ['lowest', 'mean', 'highest'])
                        SizedBox(
                          width: 64,
                          child: Text(
                            h,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.of(context).muted,
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final d in dates.reversed.take(14))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(f.longDate(DateTime.parse(d)))),
                          for (final s in ['min', 'mean', 'max'])
                            SizedBox(
                              width: 64,
                              child: Text(
                                bpm(days[d]![s]),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (dates.isEmpty) const EmptyNote('No days yet.'),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
