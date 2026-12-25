import 'package:material_ui/material_ui.dart';
import 'package:bodytmi_core/bodytmi_core.dart';

import 'body_detail.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'measure_reminder.dart';
import 'profile.dart';
import 'theme.dart';
import 'widgets.dart';

final class _BodyData {
  _BodyData(
    this.report,
    this.trend,
    this.steps,
    this.heart,
    this.fatMethod,
    this.fatDays,
    this.stepGoals,
  );

  /// The step goal in force on each of the last seven days.
  final Map<String, int?> stepGoals;
  final Map<String, Object?> report;

  /// The measured body-fat series charted (the selected source's method,
  /// else the scale's bio-impedance) and its days: {date, daily, trend}
  /// as fractions, oldest first.
  final String fatMethod;
  final List<Map<String, Object?>> fatDays;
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
      'from': isoDate(today.subtract(const Duration(days: 27))),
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
    final stepGoals = await stepGoalsOn(p, [
      for (var i = 6; i >= 0; i--) isoDate(today.subtract(Duration(days: i))),
    ]);
    final report = await p.call<Map<String, Object?>>('body report', {
      'asOf': asOf,
    });
    // Calculated sources (Navy, Jackson–Pollock, a mean) have no daily
    // readings to chart, so the scale's series is shown, named as such.
    final fatMethod =
        at(report, ['bodyFatSource', 'source', 'method']) as String? ??
        'bio-impedance';
    final fat = await p.call<Map<String, Object?>>('observation resolve', {
      'measure': 'body-fat',
      'attributes': {'method': fatMethod},
      'asOf': asOf,
      'resolution': {'policy': 'trend'},
      'includeDays': true,
    });
    return _BodyData(
      report,
      [
        for (final d in (trend['days'] as List?) ?? const [])
          d as Map<String, Object?>,
      ],
      [
        for (final o in steps.cast<Map<String, Object?>>())
          if (o['deleted'] != true) o['observation']! as Map<String, Object?>,
      ],
      heart,
      fatMethod,
      [
        for (final d in (fat['trendDays'] as List?) ?? const [])
          d as Map<String, Object?>,
      ],
      stepGoals,
    );
  }

  @override
  Widget build(BuildContext context) => ProfileLoader<_BodyData>(
    load: _load,
    builder: (context, d) {
      final f = Fmt.of(context);
      final s = f.s;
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
        {'calculation': 'navy-body-fat'} => s.bodyFatSource('navy'),
        {'calculation': 'jackson-pollock-3'} => 'Jackson–Pollock 3',
        {'calculation': 'jackson-pollock-7'} => 'Jackson–Pollock 7',
        {'kind': 'mean'} => s.bodyFatSource('mean'),
        {'method': 'bio-impedance'} => s.bodyFatSource('bia'),
        {'method': final String m} => m,
        _ => s.bodyFatSource('source'),
      };
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          SectionCard(
            title: s.mass,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Muted(s.trendHealth),
                Remindable(
                  item: MeasureItem.weight(s),
                  now: widget.clock ?? DateTime.now(),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: PeriodChoice(
                    weeks: weeks,
                    onChanged: (w) => setState(() => weeks = w),
                  ),
                ),
                const SizedBox(height: 12),
                if (shown.length < 2)
                  EmptyNote(s.weighInForTrend)
                else ...[
                  BigFigure(f.number(value(shown.last, 'trend')), unit: 'kg'),
                  const SizedBox(height: 8),
                  LineChart(
                    values: [for (final x in shown) value(x, 'trend')],
                    xs: [for (final x in shown) _day(x)],
                    raw: [
                      for (final x in shown)
                        if (at(x, ['mass', 'value']) != null) value(x, 'mass'),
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
                    '${s.weighInDays(shown.length)}',
                  ),
                ],
              ],
            ),
          ),
          SectionCard(
            title: s.composition,
            child: Column(
              children: [
                InkWell(
                  onTap: () => _chooseBodyFatSource(context),
                  child: _Row(
                    s.bodyFat,
                    tag: '$sourceName ▾',
                    value: bodyFat?['status'] == 'resolved'
                        ? '${f.number(_percent(at(bodyFat, ['value'])))} %'
                        : null,
                    note: bodyFat?['reason'] as String?,
                  ),
                ),
                for (final (key, label, unit, digits) in [
                  ('fat-free-mass', s.fatFreeMass, 'kg', 1),
                  ('ffmi', 'FFMI', '', 1),
                  ('bmi', 'BMI', '', 1),
                  ('waist-to-height', s.waistToHeight, '', 2),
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
          if (d.fatDays.isNotEmpty) _fatCard(context, d, cutoff),
          SectionCard(
            title: s.stepsLast7,
            onOpen: () => openSteps(context, clock: widget.clock),
            child: d.steps.isEmpty
                ? EmptyNote(s.noStepsYet)
                : _StepBars(d.steps, d.stepGoals),
          ),
          if (d.heart.isNotEmpty)
            _HeartCard(
              d.heart,
              (widget.clock ?? DateTime.now()).subtract(
                const Duration(days: 28),
              ),
              onOpen: () => openHeartRate(context, clock: widget.clock),
            ),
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
          value ?? S.of(context).unavailable,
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
  const _StepBars(this.steps, this.goals);
  final List<Map<String, Object?>> steps;
  final Map<String, int?> goals;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final values = [
      for (final s in steps) double.parse(at(s, ['value', 'value'])! as String),
    ];
    final total = values.fold<double>(0, (a, b) => a + b);
    final dates = [for (final s in steps) '${s['date']}'];
    final today = goals.keys.isEmpty
        ? null
        : (goals.keys.toList()..sort()).last;
    final goal = today == null ? null : goals[today];
    final todaySteps = [
      for (final (i, d) in dates.indexed)
        if (d == today) values[i],
    ].fold<double>(0, (a, b) => b > a ? b : a);
    final judged = [
      for (final (i, d) in dates.indexed)
        if (goals[d] != null) values[i] >= goals[d]!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarChart(
          values: values,
          goals: [for (final d in dates) goals[d]?.toDouble()],
          goalLine: goal?.toDouble(),
          label: (v) => f.number(v, digits: 0),
          height: 100,
        ),
        const SizedBox(height: 8),
        if (goal != null)
          Muted(
            '${f.s.stepsToday(f.number(todaySteps, digits: 0), f.number(goal, digits: 0))}'
            '${judged.isEmpty ? '' : ' · ${f.s.stepGoalMet(judged.where((m) => m).length, judged.length)}'}',
          ),
        Muted(f.s.stepsTotal(f.number(total, digits: 0))),
      ],
    );
  }
}

/// Daily heart rate: the lowest reading of each day charted over the
/// chosen period, the latest day's lowest, mean and highest.
final class _HeartCard extends StatelessWidget {
  const _HeartCard(this.days, this.cutoff, {required this.onOpen});
  final Map<String, Map<String, double>> days;
  final DateTime cutoff;
  final VoidCallback onOpen;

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
      title: f.s.heartRate,
      trailing: Muted(f.s.dailyLowest4Weeks),
      onOpen: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (last['min'] != null) BigFigure(bpm('min'), unit: f.s.bpm),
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
            f.s.heartSummary(
              f.shortDate(dates.last),
              bpm('min'),
              bpm('mean'),
              bpm('max'),
            ),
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

Widget _fatCard(BuildContext context, _BodyData d, DateTime cutoff) {
  final f = Fmt.of(context);
  final s = f.s;
  final shown = [
    for (final day in d.fatDays)
      if (!DateTime.parse('${day['date']}').isBefore(cutoff)) day,
  ];
  double pct(Map<String, Object?> day, String key) =>
      double.parse('${day[key]}') * 100;
  final last = d.fatDays.last;
  return SectionCard(
    title: s.bodyFat,
    trailing: Muted(
      s.bodyFatSource(switch (d.fatMethod) {
        'bio-impedance' => 'bia',
        final m => m,
      }),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BigFigure(f.number(pct(last, 'trend')), unit: '%'),
        Muted(s.bodyFatTrendNote(f.shortDateYear('${last['date']}'))),
        if (shown.length >= 2) ...[
          const SizedBox(height: 8),
          LineChart(
            values: [for (final x in shown) pct(x, 'trend')],
            xs: [for (final x in shown) _day(x)],
            raw: [for (final x in shown) pct(x, 'daily')],
            rawXs: [for (final x in shown) _day(x)],
            yLabel: (v) => '${f.number(v)} %',
            height: 110,
          ),
          const SizedBox(height: 4),
          Muted(
            '${f.shortDateYear('${shown.first['date']}')} – '
            '${f.shortDateYear('${shown.last['date']}')} · '
            '${s.readingDays(shown.length)}',
          ),
        ] else
          Muted(s.bodyFatNeedMore),
      ],
    ),
  );
}

/// A body-fat value in percent: series values are entered in percent,
/// calculations return a ratio.
double _percent(Object? q) {
  final v = double.parse('${at(q, ['value'])}');
  return at(q, ['unit']) == 'percent' ? v : v * 100;
}

const _bodyFatSources = <(String, Map<String, Object?>)>[
  ('navy-tape', {'kind': 'calculation', 'calculation': 'navy-body-fat'}),
  (
    'Jackson–Pollock 3',
    {'kind': 'calculation', 'calculation': 'jackson-pollock-3'},
  ),
  (
    'Jackson–Pollock 7',
    {'kind': 'calculation', 'calculation': 'jackson-pollock-7'},
  ),
  ('bia', {'kind': 'series', 'method': 'bio-impedance'}),
  ('caliper', {'kind': 'series', 'method': 'caliper'}),
  ('dexa', {'kind': 'series', 'method': 'dexa'}),
];

/// Chooses which body-fat source the Body screen and calculations use.
/// The first choice applies to all history; later ones from today.
Future<void> _chooseBodyFatSource(BuildContext context) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  final chosen = await showModalBottomSheet<Map<String, Object?>>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(s.bodyFatFrom)),
          for (final (label, source) in _bodyFatSources)
            ListTile(
              title: Text(s.bodyFatSource(label)),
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
