import 'package:material_ui/material_ui.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'format.dart';
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

final class _BodyData {
  _BodyData(this.report, this.trend, this.steps, this.heart);
  final Map<String, Object?> report;
  final List<Map<String, Object?>> trend;
  final List<Map<String, Object?>> steps;

  /// Daily heart-rate statistics: date → statistic (min/mean/max) → bpm.
  final Map<String, Map<String, double>> heart;
}

/// The Body tab: mass trend, composition from the selected body-fat
/// source, and a week of steps.
final class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

final class _BodyScreenState extends State<BodyScreen> {
  int weeks = 12;

  Future<_BodyData> _load(ProfileClient p) async {
    final now = widget.clock ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final asOf = isoInstant(now);
    final trend = await p.call<Map<String, Object?>>('mass trend', {
      'context': 'health',
      'asOf': asOf,
    });
    final steps = await p.call<List<Object?>>('observation list', {
      'measure': 'steps',
      'from': isoDate(today.subtract(const Duration(days: 6))),
      'until': isoDate(today.add(const Duration(days: 1))),
    });
    final heart = <String, Map<String, double>>{};
    for (final o in await p.call<List<Object?>>('observation list', {
      'measure': 'heart-rate',
      'from': isoDate(today.subtract(const Duration(days: 52 * 7))),
      'until': isoDate(today.add(const Duration(days: 1))),
    })) {
      final row = o! as Map<String, Object?>;
      if (row['deleted'] == true) continue;
      final ob = row['observation']! as Map<String, Object?>;
      final stat = at(ob, ['attributes', 'statistic']);
      final value = double.tryParse('${at(ob, ['value', 'value'])}');
      if (ob['date'] == null || stat == null || value == null) continue;
      (heart['${ob['date']}'] ??= {})['$stat'] = value;
    }
    return _BodyData(
      await p.call<Map<String, Object?>>('body report', {'asOf': asOf}),
      [
        for (final d in (trend['days'] as List?) ?? const [])
          d as Map<String, Object?>,
      ],
      [
        for (final o in steps.cast<Map<String, Object?>>())
          if (o['deleted'] != true) o['observation']! as Map<String, Object?>,
      ],
      heart,
    );
  }

  @override
  Widget build(BuildContext context) => ProfileLoader<_BodyData>(
    load: _load,
    builder: (context, d) {
      final f = Fmt.of(context);
      final cutoff = (widget.clock ?? DateTime.now()).subtract(
        Duration(days: weeks * 7),
      );
      final shown = [
        for (final day in d.trend)
          if (!DateTime.parse(day['date']! as String).isBefore(cutoff)) day,
      ];
      double value(Map<String, Object?> day, String key) =>
          double.parse(at(day, [key, 'value'])! as String);
      final calcs = at(d.report, ['calculations']) as Map? ?? const {};
      final bodyFat = at(d.report, ['bodyFatSource']) as Map?;
      final source = at(bodyFat, ['source']);
      final sourceName = switch (source) {
        {'calculation': 'navy-body-fat'} => 'Navy',
        {'calculation': 'jackson-pollock-3'} => 'Jackson–Pollock 3',
        {'calculation': 'jackson-pollock-7'} => 'Jackson–Pollock 7',
        {'kind': 'mean'} => 'mean',
        {'method': 'bio-impedance'} => 'BIA scale',
        {'method': final String m} => m,
        _ => 'source',
      };
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 4, label: Text('4 wk')),
                ButtonSegment(value: 12, label: Text('12 wk')),
                ButtonSegment(value: 52, label: Text('1 yr')),
              ],
              selected: {weeks},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => weeks = s.single),
            ),
          ),
          SectionCard(
            title: 'Mass',
            trailing: const Muted('trend · health'),
            child: shown.length < 2
                ? const EmptyNote('Weigh in on a few days to see a trend.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      BigFigure(
                        f.number(value(shown.last, 'trend')),
                        unit: 'kg',
                      ),
                      const SizedBox(height: 8),
                      LineChart(
                        values: [for (final x in shown) value(x, 'trend')],
                        xs: [for (final x in shown) _day(x)],
                        raw: [
                          for (final x in shown)
                            if (at(x, ['mass', 'value']) != null)
                              value(x, 'mass'),
                        ],
                        rawXs: [
                          for (final x in shown)
                            if (at(x, ['mass', 'value']) != null) _day(x),
                        ],
                        yLabel: (v) => f.number(v),
                        height: 110,
                      ),
                      const SizedBox(height: 4),
                      Muted(
                        '${f.shortDateYear('${shown.first['date']}')} – '
                        '${f.shortDateYear('${shown.last['date']}')} · '
                        '${shown.length} weigh-in days',
                      ),
                    ],
                  ),
          ),
          SectionCard(
            title: 'Composition',
            child: Column(
              children: [
                InkWell(
                  onTap: () => _chooseBodyFatSource(context),
                  child: _Row(
                    'Body fat',
                    tag: '$sourceName ▾',
                    value: bodyFat?['status'] == 'resolved'
                        ? '${f.number(_percent(at(bodyFat, ['value'])))} %'
                        : null,
                    note: bodyFat?['reason'] as String?,
                  ),
                ),
                for (final (key, label, unit, digits) in [
                  ('fat-free-mass', 'Fat-free mass', 'kg', 1),
                  ('ffmi', 'FFMI', '', 1),
                  ('bmi', 'BMI', '', 1),
                  ('waist-to-height', 'Waist-to-height', '', 2),
                ])
                  if (calcs[key] case final Map c)
                    _Row(
                      label,
                      value: c['status'] == 'resolved'
                          ? '${f.number(at(c, ['value', 'value']), digits: digits, pad: true)}'
                                '${unit.isEmpty ? '' : ' $unit'}'
                          : null,
                      note: c['reason'] as String?,
                    ),
              ],
            ),
          ),
          SectionCard(
            title: 'Steps · last 7 days',
            child: d.steps.isEmpty
                ? const EmptyNote('No step counts yet.')
                : _StepBars(d.steps),
          ),
          if (d.heart.isNotEmpty) _HeartCard(d.heart, cutoff),
        ],
      );
    },
  );
}

final class _Row extends StatelessWidget {
  const _Row(this.label, {this.value, this.note, this.tag});
  final String label;
  final String? value;
  final String? note;
  final String? tag;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: label,
                  children: [
                    if (tag != null)
                      TextSpan(
                        text: '  $tag',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.of(context).muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (value == null && note != null) Muted(note!),
            ],
          ),
        ),
        Text(
          value ?? 'unavailable',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: value == null ? AppColors.of(context).muted : null,
          ),
        ),
      ],
    ),
  );
}

final class _StepBars extends StatelessWidget {
  const _StepBars(this.steps);
  final List<Map<String, Object?>> steps;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final values = [
      for (final s in steps) double.parse(at(s, ['value', 'value'])! as String),
    ];
    final max = values.fold<double>(1, (a, b) => a > b ? a : b);
    final total = values.fold<double>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 80,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final v in values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: FractionallySizedBox(
                      heightFactor: (v / max).clamp(0.04, 1),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Muted('Total ${f.number(total, digits: 0)} · today may still grow'),
      ],
    );
  }
}

/// Daily heart rate: the lowest reading of each day charted over the
/// chosen period, the latest day's lowest, mean and highest.
final class _HeartCard extends StatelessWidget {
  const _HeartCard(this.days, this.cutoff);
  final Map<String, Map<String, double>> days;
  final DateTime cutoff;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final dates = days.keys.toList()..sort();
    final shown = [
      for (final d in dates)
        if (!DateTime.parse(d).isBefore(cutoff) && days[d]!['min'] != null) d,
    ];
    final last = days[dates.last]!;
    String bpm(String stat) =>
        last[stat] == null ? '–' : f.number(last[stat], digits: 0);
    return SectionCard(
      title: 'Heart rate',
      trailing: const Muted('daily lowest · bpm'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (last['min'] != null) BigFigure(bpm('min'), unit: 'bpm'),
          const SizedBox(height: 8),
          if (shown.length > 1)
            LineChart(
              values: [for (final d in shown) days[d]!['min']!],
              xs: [
                for (final d in shown) _day({'date': d}),
              ],
              yLabel: (v) => f.number(v, digits: 0),
              height: 90,
            ),
          const SizedBox(height: 8),
          Muted(
            '${f.shortDate(dates.last)}: lowest ${bpm('min')} · '
            'mean ${bpm('mean')} · highest ${bpm('max')}',
          ),
        ],
      ),
    );
  }
}

/// Days since the epoch of a row's `date`, for placing chart points.
double _day(Map<String, Object?> row) =>
    DateTime.parse('${row['date']}T00:00:00Z').millisecondsSinceEpoch /
    Duration.millisecondsPerDay;

/// A body-fat value in percent: series values are entered in percent,
/// calculations return a ratio.
double _percent(Object? q) {
  final v = double.parse('${at(q, ['value'])}');
  return at(q, ['unit']) == 'percent' ? v : v * 100;
}

const _bodyFatSources = <(String, Map<String, Object?>)>[
  (
    'Navy (tape measure)',
    {'kind': 'calculation', 'calculation': 'navy-body-fat'},
  ),
  (
    'Jackson–Pollock 3',
    {'kind': 'calculation', 'calculation': 'jackson-pollock-3'},
  ),
  (
    'Jackson–Pollock 7',
    {'kind': 'calculation', 'calculation': 'jackson-pollock-7'},
  ),
  ('BIA scale', {'kind': 'series', 'method': 'bio-impedance'}),
  ('Caliper reading', {'kind': 'series', 'method': 'caliper'}),
  ('DEXA scan', {'kind': 'series', 'method': 'dexa'}),
];

/// Chooses which body-fat source the Body screen and calculations use.
/// The first choice applies to all history; later ones from today.
Future<void> _chooseBodyFatSource(BuildContext context) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final chosen = await showModalBottomSheet<Map<String, Object?>>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('Body fat from')),
          for (final (label, source) in _bodyFatSources)
            ListTile(
              title: Text(label),
              onTap: () => Navigator.of(context).pop(source),
            ),
        ],
      ),
    ),
  );
  if (chosen == null) return;
  try {
    final sources = await profile.call<List<Object?>>('body sources');
    final last = sources.fold<int>(
      0,
      (m, s) => ((s! as Map)['revision']! as int) > m
          ? (s as Map)['revision']! as int
          : m,
    );
    await profile.write<Object?>('body source', {
      'from': sources.isEmpty ? '2000-01-01' : isoDate(DateTime.now()),
      'source': chosen,
      'expectedRevision': last,
    });
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}
