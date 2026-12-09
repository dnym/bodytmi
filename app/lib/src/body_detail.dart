import 'package:material_ui/material_ui.dart';
import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;

import 'format.dart';
import 'l10n/strings.dart';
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
    segments: [
      ButtonSegment(value: 4, label: Text(S.of(context).weeks4)),
      ButtonSegment(value: 12, label: Text(S.of(context).weeks12)),
      ButtonSegment(value: 52, label: Text(S.of(context).year1)),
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
/// The step goal in force on each of [dates] (the diet plan's day type
/// while a plan holds steps, else the standalone goal); null for none.
/// The standalone goal resolves from its dated revisions in one call; only
/// days a plan covers ask `stepgoal show`.
Future<Map<String, int?>> stepGoalsOn(
  ProfileClient p,
  List<String> dates,
) async {
  final revisions = (await p.call<List<Object?>>('stepgoal list'))
      .cast<Map<String, Object?>>();
  int? standalone(String date) {
    Map<String, Object?>? best;
    for (final r in revisions) {
      if ('${r['from']}'.compareTo(date) > 0) continue;
      if (best == null ||
          '${r['from']}'.compareTo('${best['from']}') > 0 ||
          (r['from'] == best['from'] &&
              (r['revision']! as int) > (best['revision']! as int))) {
        best = r;
      }
    }
    return best?['steps'] as int?;
  }

  final plans = (await p.call<List<Object?>>('plan list'))
      .cast<Map<String, Object?>>();
  bool planned(String date) => plans.any(
    (plan) =>
        at(plan, ['companions', 'steps']) == true &&
        '${plan['startDate']}'.compareTo(date) <= 0 &&
        (plan['endDate'] == null || '${plan['endDate']}'.compareTo(date) > 0),
  );
  return {
    for (final d in dates)
      d: planned(d)
          ? (await p.call<Map<String, Object?>>('stepgoal show', {
                  'date': d,
                }))['steps']
                as int?
          : standalone(d),
  };
}

final class _StepsData {
  _StepsData(this.byDate, this.goals, this.today);
  final Map<String, double> byDate;

  /// Goals per day in the daily view; only today in weekly views.
  final Map<String, int?> goals;

  /// `stepgoal show` for today: steps, source.
  final Map<String, Object?> today;
}

final class StepsScreen extends StatefulWidget {
  const StepsScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

final class _StepsScreenState extends State<StepsScreen> {
  int weeks = 4;

  Future<_StepsData> _load(ProfileClient p) async {
    final today = _today(widget.clock);
    final todayGoal = await p.call<Map<String, Object?>>('stepgoal show', {
      'date': isoDate(today),
    });
    final goals = weeks == 4
        ? await stepGoalsOn(p, [
            for (var i = 27; i >= 0; i--)
              isoDate(today.subtract(Duration(days: i))),
          ])
        : {isoDate(today): todayGoal['steps'] as int?};
    final byDate = <String, double>{};
    for (final o in await _daily(p, 'steps', _today(widget.clock), weeks)) {
      final date = o['date'] as String?;
      final v = double.tryParse('${at(o, ['value', 'value'])}');
      if (date == null || v == null) continue;
      // Two sources for one day (say a phone and an import) are the same
      // walking counted twice: the higher count stands.
      if (v > (byDate[date] ?? -1)) byDate[date] = v;
    }
    return _StepsData(byDate, goals, todayGoal);
  }

  Future<void> _setGoal(BuildContext context, int? current) async {
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final chosen = await showDialog<(int?,)>(
      context: context,
      builder: (_) => _StepGoalDialog(current: current),
    );
    if (chosen == null) return;
    try {
      final revisions = await profile.call<List<Object?>>('stepgoal list');
      await profile.write('stepgoal set', {
        'from': isoDate(_today(widget.clock)),
        'steps': chosen.$1,
        'expectedRevision': revisions.isEmpty
            ? 0
            : (revisions.last! as Map)['revision'],
      });
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).stepsTitle)),
    body: ProfileLoader<_StepsData>(
      key: ValueKey(weeks),
      load: _load,
      builder: (context, data) {
        final byDate = data.byDate;
        final f = Fmt.of(context);
        final s = f.s;
        final today = _today(widget.clock);
        final goalNow = data.today['steps'] as int?;
        final fromPlan = data.today['source'] == 'plan';
        // Days with a count and a goal, and how many reached it.
        final judged = [
          for (final e in data.goals.entries)
            if (e.value != null && byDate[e.key] != null)
              byDate[e.key]! >= e.value!,
        ];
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
        final todaySteps = byDate[isoDate(today)];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            SectionCard(
              title: s.stepGoal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (goalNow == null)
                    Muted(s.noStepGoal)
                  else ...[
                    BigFigure(f.number(goalNow, digits: 0), unit: s.stepsADay),
                    Muted(
                      s.stepsToday(
                        f.number(todaySteps ?? 0, digits: 0),
                        f.number(goalNow, digits: 0),
                      ),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: ((todaySteps ?? 0) / goalNow).clamp(0, 1),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (fromPlan)
                    Muted(s.stepGoalFromPlan)
                  else ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(
                        key: const ValueKey('set-step-goal'),
                        onPressed: () => _setGoal(context, goalNow),
                        child: Text(
                          goalNow == null ? s.setStepGoal : s.changeStepGoal,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SectionCard(
              title: weeks == 4 ? s.perDay : s.dailyAveragePerWeek,
              child: _WithPeriod(
                weeks: weeks,
                onChanged: (w) => setState(() => weeks = w),
                child: known.isEmpty
                    ? EmptyNote(s.noStepsInPeriod)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BigFigure(
                            f.number(
                              known.reduce((a, b) => a + b) / known.length,
                              digits: 0,
                            ),
                            unit: s.stepsADay,
                          ),
                          Muted(s.stepsAverageNote(known.length, days.length)),
                          const SizedBox(height: 12),
                          BarChart(
                            values: [for (final (_, v) in bars) v],
                            goals: weeks == 4
                                ? [
                                    for (final (d, _) in bars)
                                      data.goals[d]?.toDouble(),
                                  ]
                                : null,
                            goalLine: goalNow?.toDouble(),
                            label: (v) => f.number(v, digits: 0),
                            height: 140,
                          ),
                          const SizedBox(height: 4),
                          Muted(
                            '${f.shortDateYear(days.first)} – '
                            '${f.shortDateYear(days.last)}',
                          ),
                          if (goalNow != null) Muted(s.goalLineNote),
                          if (judged.isNotEmpty)
                            Muted(
                              s.stepGoalMet(
                                judged.where((m) => m).length,
                                judged.length,
                              ),
                            ),
                          if (best != null)
                            Muted(
                              s.mostOn(
                                f.number(best.value, digits: 0),
                                f.shortDateYear(best.key),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
            SectionCard(
              title: s.recentDays,
              child: Column(
                children: [
                  for (final d in days.reversed.take(14))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(child: Text(f.longDate(DateTime.parse(d)))),
                          if (byDate[d] != null &&
                              data.goals[d] != null &&
                              byDate[d]! >= data.goals[d]!)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.check,
                                size: 16,
                                semanticLabel: s.stepGoalReached,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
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
    appBar: AppBar(title: Text(S.of(context).heartRate)),
    body: ProfileLoader<Map<String, Map<String, double>>>(
      key: ValueKey(weeks),
      load: _load,
      builder: (context, days) {
        final f = Fmt.of(context);
        final s = f.s;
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
              title: s.dailyLowest,
              child: _WithPeriod(
                weeks: weeks,
                onChanged: (w) => setState(() => weeks = w),
                child: lows.isEmpty
                    ? EmptyNote(s.noHeartRateInPeriod)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BigFigure(
                            bpm(avg([for (final d in lows) days[d]!['min']!])),
                            unit: s.bpmOnAverage,
                          ),
                          Muted(
                            s.heartAverageNote(
                              lows.length,
                              bpm(
                                lows
                                    .map((d) => days[d]!['min']!)
                                    .reduce((a, b) => a < b ? a : b),
                              ),
                            ),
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
                            '${f.shortDateYear(lows.last)} · '
                            '${s.heartChartNote}',
                          ),
                        ],
                      ),
              ),
            ),
            SectionCard(
              title: s.recentDays,
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(child: SizedBox()),
                      for (final h in [s.lowest, s.meanLower, s.highest])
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
                          for (final stat in ['min', 'mean', 'max'])
                            SizedBox(
                              width: 64,
                              child: Text(
                                bpm(days[d]![stat]),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (dates.isEmpty) EmptyNote(s.noDaysYet),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Asks for a daily step goal; returns (steps,) or (null,) to clear it.
final class _StepGoalDialog extends StatefulWidget {
  const _StepGoalDialog({this.current});
  final int? current;

  @override
  State<_StepGoalDialog> createState() => _StepGoalDialogState();
}

final class _StepGoalDialogState extends State<_StepGoalDialog> {
  late final text = TextEditingController(text: '${widget.current ?? 8000}');

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  int? get _steps {
    final n = int.tryParse(text.text.replaceAll(RegExp(r'[\s ,.]'), ''));
    return n != null && n >= 1 && n <= 200000 ? n : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final steps = _steps;
    return AlertDialog(
      title: Text(s.stepGoal),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('step-goal-field'),
            controller: text,
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(suffixText: s.stepsADay),
          ),
          const SizedBox(height: 8),
          Muted(s.stepGoalNote),
        ],
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.pop(context, (null,)),
            child: Text(s.noGoal),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: steps == null
              ? null
              : () => Navigator.pop(context, (steps,)),
          child: Text(s.save),
        ),
      ],
    );
  }
}
