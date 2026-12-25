import 'dart:async';

import 'package:bodytmi_application/bodytmi_application.dart'
    show canonicalJson;
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'help.dart';
import 'l10n/strings.dart';
import 'measure_reminder.dart';
import 'reminders.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// Opens Goals & trials (from More).
Future<void> openGoals(BuildContext context, {DateTime? clock}) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => GoalsScreen(clock: clock)));

/// Daily metrics offered when making goals and trials. Each is an ordinary
/// `bodytmi-daily-metric/1`: a day without data is unknown, never zero.
/// The first field is the name key (`S.metricPreset`), the last the unit.
const metricPresets = <(String, Map<String, Object?>, String)>[
  (
    'steps',
    {'source': 'observation', 'measure': 'steps', 'summary': 'sum'},
    'steps',
  ),
  (
    'body-mass',
    {
      'source': 'observation',
      'measure': 'body-mass',
      'attributes': {'context': 'health'},
      'resolved': true,
    },
    'kg',
  ),
  ('sleep-period', {'source': 'sleep', 'field': 'sleepPeriodMinutes'}, 'min'),
  ('sleep-quality', {'source': 'sleep', 'field': 'quality'}, '1–5'),
  (
    'energy-eaten',
    {'source': 'diary', 'nutrient': 'energy', 'field': 'total'},
    'kcal',
  ),
  (
    'protein-eaten',
    {'source': 'diary', 'nutrient': 'protein', 'field': 'total'},
    'g',
  ),
  ('practice-minutes', {'source': 'practice', 'field': 'minutes'}, 'min'),
  (
    'training-sessions',
    {'source': 'training', 'field': 'sessions'},
    'sessions',
  ),
  (
    'mood',
    {'source': 'observation', 'measure': 'mood', 'summary': 'mean'},
    '0–10',
  ),
  (
    'energy-level',
    {'source': 'observation', 'measure': 'energy-level', 'summary': 'mean'},
    '0–10',
  ),
];

String _key(Object? json) => canonicalJson(json);

/// A readable name and unit for a metric, from the presets when it is one.
(String, String) metricName(Object? metric, [S s = const StringsEn()]) {
  for (final (name, m, unit) in metricPresets) {
    if (_key(m) == _key(metric)) {
      return (s.metricPreset(name), s.metricUnit(unit));
    }
  }
  final m = (metric as Map?) ?? const {};
  return (
    '${m['source']} ${m['measure'] ?? m['field'] ?? m['nutrient'] ?? ''}'
        .trim(),
    '',
  );
}

const _aggregates = ['daysMet', 'mean', 'latest', 'sum', 'min', 'max'];

final class _GoalsData {
  _GoalsData(
    this.goals,
    this.planGoals,
    this.progress,
    this.today,
    this.routines,
    this.trials,
    this.reviews,
    this.items,
  );

  /// What routines can ask to measure, for their names.
  final List<MeasureItem> items;
  final List<Map<String, Object?>> routines;
  final List<Map<String, Object?>> reviews;
  final List<Map<String, Object?>> goals;
  final List<Object?> planGoals;
  final Map<String, Map<String, Object?>> progress;
  final Map<String, Object?> today;
  final List<(Map<String, Object?>, Map<String, Object?>)> trials;
}

/// A ⋮ menu of (label, action) entries.
final class _ItemMenu extends StatelessWidget {
  const _ItemMenu(this.entries);
  final List<(String, Future<void> Function())> entries;

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: S.of(context).moreOptions,
    onSelected: (i) => entries[i].$2(),
    itemBuilder: (_) => [
      for (final (i, (label, _)) in entries.indexed)
        PopupMenuItem(value: i, child: Text(label)),
    ],
  );
}

/// Closed goals, ended routines and concluded trials: kept, folded away.
List<Widget> _archivedFold(BuildContext context, List<Widget> cards) {
  if (cards.isEmpty) return const [];
  final s = S.of(context);
  return [
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(s.archivedItems(cards.length)),
      children: [Muted(s.planningArchivedNote), ...cards],
    ),
  ];
}

Future<void> _guarded(
  BuildContext context,
  Future<Object?> Function(ProfileClient) write,
) async {
  final profile = ProfileScope.of(context);
  try {
    await write(profile);
  } on BodyTmiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

/// Saves [record] (a goal, routine, trial or review) with [changes]; a
/// null change removes the field.
Future<void> resave(
  BuildContext context,
  String kind,
  Map<String, Object?> record,
  Map<String, Object?> changes,
) {
  final next = <String, Object?>{...record, ...changes}
    ..remove('version')
    ..removeWhere((_, v) => v == null);
  return _guarded(
    context,
    (p) => p.write<Object?>('$kind save', {
      kind: next,
      'expectedVersion': record['version'],
    }),
  );
}

/// Asks, then deletes [record] for good with `<kind> delete`.
Future<void> deleteForGood(
  BuildContext context,
  String kind,
  Map<String, Object?> record,
  String name,
  String body,
) async {
  final yes = await confirmDeleteForGood(
    context,
    title: S.of(context).deleteItemTitle(name),
    body: body,
  );
  if (!yes || !context.mounted) return;
  await _guarded(
    context,
    (p) => p.write<Object?>('$kind delete', {
      'id': record['id'],
      'expectedVersion': record['version'],
      'confirm': true,
    }),
  );
}

final class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key, this.clock});
  final DateTime? clock;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

enum _Tab { goals, routines, trials, reviews }

final class _GoalsScreenState extends State<GoalsScreen> {
  _Tab tab = _Tab.goals;

  DateTime get _now => widget.clock ?? DateTime.now();
  String get _today => isoDate(_now);

  Future<_GoalsData> _load(ProfileClient p) async {
    // Any change (a routine ticked, added or done by its evidence) can move
    // reminders; the schedule is rebuilt in the background.
    unawaited(refreshRemindersQuietly(p));
    final s = S.of(context);
    final list = await p.call<Map<String, Object?>>('goal list');
    final goals = [
      for (final g in (list['goals'] as List?) ?? const [])
        g as Map<String, Object?>,
    ];
    final progress = <String, Map<String, Object?>>{};
    for (final g in goals) {
      if (g['status'] != 'active') continue;
      progress['${g['id']}'] = await p.call<Map<String, Object?>>(
        'goal progress',
        {'id': g['id'], 'asOf': _today},
      );
    }
    final trials = <(Map<String, Object?>, Map<String, Object?>)>[];
    for (final t in await p.call<List<Object?>>('trial list')) {
      final trial = t! as Map<String, Object?>;
      trials.add((
        trial,
        await p.call<Map<String, Object?>>('trial report', {'id': trial['id']}),
      ));
    }
    return _GoalsData(
      goals,
      (list['planGoals'] as List?) ?? const [],
      progress,
      await p.call<Map<String, Object?>>('today show', {'date': _today}),
      [
        for (final r in await p.call<List<Object?>>('routine list'))
          r! as Map<String, Object?>,
      ],
      trials,
      [
        for (final r in await p.call<List<Object?>>('review list'))
          r! as Map<String, Object?>,
      ],
      await MeasureItem.all(p, s),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.areaGoals),
        actions: const [HelpButton(HelpTopic.goals)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: Text(switch (tab) {
          _Tab.goals => s.addGoal,
          _Tab.routines => s.addRoutine,
          _Tab.trials => s.addTrial,
          _Tab.reviews => s.addReview,
        }),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SegmentedButton<_Tab>(
              segments: [
                ButtonSegment(value: _Tab.goals, label: Text(s.goals)),
                ButtonSegment(value: _Tab.routines, label: Text(s.routines)),
                ButtonSegment(value: _Tab.trials, label: Text(s.trials)),
                ButtonSegment(value: _Tab.reviews, label: Text(s.reviews)),
              ],
              selected: {tab},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => tab = v.single),
            ),
          ),
          Expanded(
            child: ProfileLoader<_GoalsData>(
              load: _load,
              builder: (context, d) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                children: switch (tab) {
                  _Tab.goals => _goals(context, d),
                  _Tab.routines => _routines(context, d),
                  _Tab.trials => _trials(context, d),
                  _Tab.reviews => [
                    if (d.reviews.isEmpty)
                      SectionCard(child: EmptyNote(s.noReviewsYet)),
                    for (final r in d.reviews)
                      ReviewCard(
                        key: ValueKey('${r['id']}#${r['version']}'),
                        review: r,
                        today: _now,
                      ),
                  ],
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => switch (tab) {
      _Tab.goals => GoalSheet(today: _now),
      _Tab.routines => RoutineSheet(today: _now),
      _Tab.trials => TrialSheet(today: _now),
      _Tab.reviews => const ReviewSheet(),
    },
  );

  // ------------------------------------------------------------- goals

  List<Widget> _goals(BuildContext context, _GoalsData d) {
    final f = Fmt.of(context);
    final s = f.s;
    String target(Map<String, Object?> goal, String unit) {
      final t = (goal['target'] as Map?) ?? const {};
      final u = unit.isEmpty ? '' : ' $unit';
      return switch (t['relation']) {
        'atLeast' => '≥ ${f.number(t['value'])}$u',
        'atMost' => '≤ ${f.number(t['value'])}$u',
        'within' => '${f.number(t['minimum'])}–${f.number(t['maximum'])}$u',
        _ => '',
      };
    }

    return [
      for (final g in d.planGoals.cast<Map>())
        SectionCard(
          title: s.fromDietPlan,
          child: Text(
            [
              '${g['name'] ?? g['planId'] ?? s.planTarget}',
              if (at(g, ['target', 'measure']) case final Object m) '$m',
              if (at(g, ['target', 'relation']) case final Object r)
                '${r == 'atMost' ? '≤' : '≥'} ${at(g, ['target', 'value', 'value']) ?? at(g, ['target', 'value'])}',
            ].join(' · '),
          ),
        ),
      if (d.goals.isEmpty) SectionCard(child: EmptyNote(s.noGoalsYet)),
      for (final g in d.goals.where((g) => g['status'] == 'active'))
        _goalCard(context, d, g, target),
      ..._archivedFold(context, [
        for (final g in d.goals.where((g) => g['status'] != 'active'))
          _goalCard(context, d, g, target),
      ]),
    ];
  }

  Widget _goalCard(
    BuildContext context,
    _GoalsData d,
    Map<String, Object?> g,
    String Function(Map<String, Object?>, String) target,
  ) {
    final f = Fmt.of(context);
    final s = f.s;
    final active = g['status'] == 'active';
    final (name, unit) = metricName(g['metric'], s);
    final p = d.progress['${g['id']}'];
    final status = '${p?['status'] ?? g['status']}';
    return SectionCard(
      title: name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Pill(
            s.goalStatus(status),
            warn: status == 'not-met' || status == 'unknown',
          ),
          _ItemMenu([
            if (active) ...[
              (
                s.markAchieved,
                () => resave(context, 'goal', g, {'status': 'achieved'}),
              ),
              (
                s.abandonGoal,
                () => resave(context, 'goal', g, {'status': 'abandoned'}),
              ),
            ] else
              (
                s.makeActiveAgain,
                () => resave(context, 'goal', g, {'status': 'active'}),
              ),
            (
              s.deleteForGood,
              () => deleteForGood(
                context,
                'goal',
                g,
                '${g['name']}',
                s.deleteGoalBody,
              ),
            ),
          ]),
        ],
      ),
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => GoalSheet(today: _now, existing: g),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${g['name']}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            Muted(
              '${s.aggregate('${g['aggregate']}')}: '
              '${target(g, unit)} · '
              '${s.fromDate(f.shortDate('${g['from']}'))}',
            ),
            if (p != null) ...[
              const SizedBox(height: 6),
              Text(
                g['aggregate'] == 'daysMet'
                    ? s.daysMetOf(
                        p['daysMet'] ?? 0,
                        p['knownDays'] ?? 0,
                        p['days'] ?? 0,
                      )
                    : p['value'] == null
                    ? s.noDataKnown(p['knownDays'] ?? 0)
                    : s.nowOver(
                        '${f.number(p['value'])}'
                        '${unit.isEmpty ? '' : ' $unit'}',
                        p['knownDays'] ?? 0,
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------- routines

  List<Widget> _routines(BuildContext context, _GoalsData d) {
    final f = Fmt.of(context);
    final s = f.s;
    final due = {
      for (final r in (d.today['routines'] as List?) ?? const [])
        '${at(r, ['routine', 'id'])}': r as Map<String, Object?>,
    };
    bool ended(Map<String, Object?> r) => routineEnded(r, _today);
    Widget card(Map<String, Object?> routine) {
      final today = due['${routine['id']}'];
      final r = today ?? {'routine': routine};
      final done = today?['status'] == 'done';
      return SectionCard(
        child: Row(
          children: [
            Icon(
              today == null
                  ? Icons.remove_circle_outline
                  : done
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color: done ? Theme.of(context).colorScheme.primary : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${routine['name']}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Muted(
                    [
                      _routineLine(s, d.items, r),
                      if (today?['since'] case final String since)
                        if (today?['status'] == 'not-logged')
                          s.dueSince(f.shortDate(since)),
                      if (ended(routine))
                        s.routineEnded(f.shortDate('${routine['until']}'))
                      else if (today == null)
                        s.routineNotToday,
                    ].join(' · '),
                  ),
                ],
              ),
            ),
            if (today != null &&
                routine['action'] is Map &&
                (routine['action']! as Map)['kind'] == 'check')
              TextButton(
                onPressed: () => _check(context, today),
                child: Text(done ? s.undo : s.done),
              ),
            if (today?['status'] == 'not-logged' &&
                at(routine, ['action', 'kind']) == 'observation')
              TextButton(
                onPressed: () => showDueMeasurements(context, [
                  '${routine['id']}',
                ], clock: widget.clock),
                child: Text(s.log),
              ),
            _ItemMenu([
              if (today?['status'] == 'not-logged')
                (
                  s.skipThisTime,
                  () => _guarded(
                    context,
                    (p) => skipRoutine(p, '${routine['id']}', _now),
                  ),
                ),
              if (!ended(routine))
                (
                  s.changeSchedule,
                  () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => ReminderSheet(routine: routine, now: _now),
                  ),
                ),
              if (ended(routine))
                (
                  s.startRoutineAgain,
                  () => resave(context, 'routine', routine, {'until': null}),
                )
              else
                (
                  s.endRoutine,
                  () => resave(context, 'routine', routine, {
                    'until': '${routine['from']}'.compareTo(_today) > 0
                        ? routine['from']
                        : _today,
                  }),
                ),
              (
                s.deleteForGood,
                () => deleteForGood(
                  context,
                  'routine',
                  routine,
                  '${routine['name']}',
                  s.deleteRoutineBody,
                ),
              ),
            ]),
          ],
        ),
      );
    }

    final open = d.routines.where((r) => !ended(r)).toList()
      ..sort((a, b) {
        final ad = due.containsKey(a['id']) ? 0 : 1;
        final bd = due.containsKey(b['id']) ? 0 : 1;
        return ad != bd ? ad - bd : '${a['name']}'.compareTo('${b['name']}');
      });
    return [
      const ReminderSwitch(),
      if (d.routines.isEmpty) SectionCard(child: EmptyNote(s.noRoutinesYet)),
      for (final r in open) card(r),
      ..._archivedFold(context, [
        for (final r in d.routines.where(ended)) card(r),
      ]),
      Muted(s.routinesNote),
    ];
  }

  static String _routineLine(
    S s,
    List<MeasureItem> items,
    Map<String, Object?> r,
  ) {
    final routine = r['routine']! as Map<String, Object?>;
    final action = (at(r, ['routine', 'action']) as Map?) ?? const {};
    final what = switch (action['kind']) {
      'practice' => s.routinePractice('${action['practiceId']}'),
      'activity' => s.routineActivity('${action['category']}'),
      'observation' =>
        items
                .where((i) => i.remindedBy(routine))
                .firstOrNull
                ?.reminderName(s) ??
            s.routineLog('${action['measure']}'),
      _ => s.tickWhenDone,
    };
    final due = at(r, ['due', 'clock']);
    return [
      what,
      scheduleText(s, routine['schedule']! as Map<String, Object?>),
      if (due != null && at(routine, ['schedule', 'at']) == null)
        s.routineDue('$due'),
      if (r['status'] == 'done') s.routineDone,
      if (r['status'] == 'skipped') s.routineSkipped,
    ].join(' · ');
  }

  Future<void> _check(BuildContext context, Map<String, Object?> r) async {
    final profile = ProfileScope.of(context);
    try {
      await profile.write('routine check', {
        'routineId': at(r, ['routine', 'id']),
        'date': _today,
        'at': isoInstant(DateTime.now()),
        if (r['status'] == 'done') 'undo': true,
      });
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  // ------------------------------------------------------------ trials

  List<Widget> _trials(BuildContext context, _GoalsData d) {
    final f = Fmt.of(context);
    final s = f.s;
    Widget card(
      Map<String, Object?> trial,
      Map<String, Object?> report,
    ) => SectionCard(
      title: trial['conclusion'] == null
          ? s.trial
          : s.concluded(
              s.trialDecision('${at(trial, ['conclusion', 'decision'])}'),
            ),
      trailing: _ItemMenu([
        (
          s.deleteForGood,
          () => deleteForGood(
            context,
            'trial',
            trial,
            '${trial['question']}',
            s.deleteTrialBody,
          ),
        ),
      ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${trial['question']}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          Muted(
            s.trialPeriods(
              '${at(trial, ['action', 'description'])}',
              '${f.shortDate('${at(trial, ['baseline', 'from'])}')}–'
                  '${f.shortDate('${at(trial, ['baseline', 'until'])}')}',
              '${f.shortDate('${at(trial, ['trial', 'from'])}')}–'
                  '${f.shortDate('${at(trial, ['trial', 'until'])}')}',
            ),
          ),
          const SizedBox(height: 8),
          for (final o in (report['outcomes'] as List?) ?? const [])
            () {
              final (name, unit) = metricName((o as Map)['metric'], s);
              String side(String key) {
                final v = (o[key] as Map?) ?? const {};
                return v['mean'] == null
                    ? s.noDataDays(v['known'] ?? 0, v['days'] ?? 0)
                    : s.meanDays(
                        f.number(v['mean']),
                        v['known'] ?? 0,
                        v['days'] ?? 0,
                      );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$name${unit.isEmpty ? '' : ' ($unit)'}'),
                    Muted(
                      '${s.baselineToTrial(side('baseline'), side('trial'))}'
                      '${o['meanDifference'] == null ? '' : s.difference(f.number(o['meanDifference']))}',
                    ),
                  ],
                ),
              );
            }(),
          Muted('${report['note'] ?? ''}'),
          if (trial['conclusion'] == null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _ConcludeDialog(trial: trial),
                ),
                child: Text(s.concludeEllipsis),
              ),
            ),
        ],
      ),
    );

    return [
      if (d.trials.isEmpty) SectionCard(child: EmptyNote(s.noTrialsYet)),
      for (final (t, r) in d.trials)
        if (t['conclusion'] == null) card(t, r),
      ..._archivedFold(context, [
        for (final (t, r) in d.trials)
          if (t['conclusion'] != null) card(t, r),
      ]),
    ];
  }
}

final class _ConcludeDialog extends StatefulWidget {
  const _ConcludeDialog({required this.trial});
  final Map<String, Object?> trial;

  @override
  State<_ConcludeDialog> createState() => _ConcludeDialogState();
}

final class _ConcludeDialogState extends State<_ConcludeDialog> {
  String? decision;
  final notes = TextEditingController();
  String? problem;

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (decision == null) {
      setState(() => problem = S.of(context).chooseDecision);
      return;
    }
    try {
      await ProfileScope.of(context).write('trial conclude', {
        'id': widget.trial['id'],
        'expectedVersion': widget.trial['version'],
        'decision': decision,
        'at': isoInstant(DateTime.now()),
        if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } on BodyTmiException catch (e) {
      setState(() => problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.concludeTrial),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final d in ['keep', 'adjust', 'stop', 'unclear'])
                  ChoiceChip(
                    label: Text(s.trialDecision(d)),
                    selected: decision == d,
                    onSelected: (_) => setState(() => decision = d),
                  ),
              ],
            ),
            TextField(
              controller: notes,
              maxLines: 2,
              decoration: InputDecoration(labelText: s.notesOptional),
            ),
            if (problem != null) ProblemText(problem!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(s.conclude)),
      ],
    );
  }
}

/// A date row that opens the date picker.
final class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(Fmt.of(context).longDate(value)),
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: value,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) onChanged(picked);
    },
  );
}

/// Adds a goal, or edits one (name, target, status).
final class GoalSheet extends StatefulWidget {
  const GoalSheet({super.key, required this.today, this.existing});
  final DateTime today;
  final Map<String, Object?>? existing;

  @override
  State<GoalSheet> createState() => _GoalSheetState();
}

final class _GoalSheetState extends State<GoalSheet> {
  final name = TextEditingController();
  final value = TextEditingController();
  int preset = 0;
  String aggregate = 'daysMet';
  String relation = 'atLeast';
  String status = 'active';
  late DateTime from = widget.today;
  String? problem;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    if (g == null) return;
    name.text = '${g['name']}';
    final i = metricPresets.indexWhere((p) => _key(p.$2) == _key(g['metric']));
    preset = i < 0 ? 0 : i;
    aggregate = '${g['aggregate']}';
    relation = '${at(g, ['target', 'relation'])}';
    value.text = '${at(g, ['target', 'value']) ?? ''}';
    status = '${g['status']}';
    from = DateTime.parse('${g['from']}');
  }

  @override
  void dispose() {
    name.dispose();
    value.dispose();
    super.dispose();
  }

  void _save() {
    final v = parseDecimal(Fmt.of(context).locale, value.text.trim());
    if (name.text.trim().isEmpty || v == null) {
      setState(() => problem = S.of(context).goalNeedsNameTarget);
      return;
    }
    final g = widget.existing;
    final goal = {
      'id': g?['id'] ?? 'goal-${stamp(DateTime.now())}',
      'name': name.text.trim(),
      'metric': g?['metric'] ?? metricPresets[preset].$2,
      'aggregate': aggregate,
      'target': {'relation': relation, 'value': v},
      'from': isoDate(from),
      'status': status,
    };
    saveAndClose(
      context,
      g == null ? S.of(context).goalAdded : S.of(context).goalUpdated,
      (p) => p.write('goal save', {
        'goal': goal,
        'expectedVersion': g?['version'] ?? 0,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final s = S.of(context);
    return EntrySheet(
      title: editing ? s.goal : s.newGoal,
      action: s.save,
      onAction: _save,
      children: [
        TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: s.name,
            hintText: s.goalNameHint,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: preset,
          decoration: InputDecoration(labelText: s.measure),
          items: [
            for (var i = 0; i < metricPresets.length; i++)
              DropdownMenuItem(
                value: i,
                child: Text(s.metricPreset(metricPresets[i].$1)),
              ),
          ],
          onChanged: editing ? null : (i) => setState(() => preset = i ?? 0),
        ),
        DropdownButtonFormField<String>(
          initialValue: aggregate,
          decoration: InputDecoration(labelText: s.judgedBy),
          items: [
            for (final a in _aggregates)
              DropdownMenuItem(value: a, child: Text(s.aggregate(a))),
          ],
          onChanged: (a) => setState(() => aggregate = a ?? 'daysMet'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'atLeast', label: Text(s.atLeast)),
                ButtonSegment(value: 'atMost', label: Text(s.atMost)),
              ],
              selected: {relation == 'atMost' ? 'atMost' : 'atLeast'},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => relation = v.single),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DecimalField(
                controller: value,
                label: s.target,
                suffix: s.metricUnit(metricPresets[preset].$3),
              ),
            ),
          ],
        ),
        _DateRow(
          label: s.from,
          value: from,
          onChanged: (d) => setState(() => from = d),
        ),
        if (editing)
          Wrap(
            spacing: 8,
            children: [
              for (final v in ['active', 'achieved', 'abandoned'])
                ChoiceChip(
                  label: Text(s.goalStatus(v)),
                  selected: status == v,
                  onSelected: (_) => setState(() => status = v),
                ),
            ],
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Adds a routine: a check, a measurement, a practice or an activity
/// category, on chosen days or every few weeks or months, at a clock time
/// or relative to waking, bedtime, sunrise or sunset.
final class RoutineSheet extends StatefulWidget {
  const RoutineSheet({super.key, required this.today});
  final DateTime today;

  @override
  State<RoutineSheet> createState() => _RoutineSheetState();
}

final class _RoutineSheetState extends State<RoutineSheet> {
  final name = TextEditingController();
  final detail = TextEditingController();
  final draft = ScheduleDraft();
  String kind = 'check';
  List<MeasureItem>? items;
  MeasureItem? item;
  String? problem;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (items == null) {
      items = const [];
      MeasureItem.all(ProfileScope.of(context), S.of(context)).then((v) {
        if (mounted) setState(() => items = v);
      });
    }
  }

  @override
  void dispose() {
    name.dispose();
    detail.dispose();
    draft.dispose();
    super.dispose();
  }

  void _save() {
    final s = S.of(context);
    if (kind == 'observation' && item == null) {
      setState(() => problem = s.chooseWhatToMeasure);
      return;
    }
    if (name.text.trim().isEmpty && kind != 'observation') {
      setState(() => problem = s.nameRoutine);
      return;
    }
    final slug = detail.text.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '-',
    );
    if ((kind == 'practice' || kind == 'activity') && slug.isEmpty) {
      setState(
        () => problem = kind == 'practice'
            ? s.namePracticeId
            : s.nameActivityCategory,
      );
      return;
    }
    final (:schedule, problem: wrong) = draft.read(s);
    if (schedule == null) {
      setState(() => problem = wrong);
      return;
    }
    final routine = {
      'id': 'routine-${stamp(DateTime.now())}',
      'name': name.text.trim().isEmpty
          ? item!.reminderName(s)
          : name.text.trim(),
      'action': switch (kind) {
        'observation' => item!.action,
        'practice' => {'kind': 'practice', 'practiceId': slug},
        'activity' => {'kind': 'activity', 'category': slug},
        _ => {'kind': 'check'},
      },
      'schedule': schedule,
      'from': isoDate(widget.today),
    };
    saveAndClose(
      context,
      s.routineAdded,
      (p) =>
          p.write('routine save', {'routine': routine, 'expectedVersion': 0}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.newRoutine,
      action: s.save,
      onAction: _save,
      children: [
        TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: s.name,
            hintText: s.routineNameHint,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final (key, label) in [
              ('check', s.tick),
              ('observation', s.measurement),
              ('practice', s.practice),
              ('activity', s.activity),
            ])
              ChoiceChip(
                key: ValueKey('routine-$key'),
                label: Text(label),
                selected: kind == key,
                onSelected: (_) => setState(() => kind = key),
              ),
          ],
        ),
        if (kind == 'observation')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: DropdownButtonFormField<MeasureItem>(
              key: const ValueKey('routine-item'),
              isExpanded: true,
              initialValue: item,
              decoration: InputDecoration(
                labelText: s.whatToMeasure,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final i in items ?? const <MeasureItem>[])
                  DropdownMenuItem(value: i, child: Text(i.name)),
              ],
              onChanged: (v) => setState(() => item = v),
            ),
          ),
        if (kind == 'practice' || kind == 'activity')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              controller: detail,
              decoration: InputDecoration(
                labelText: kind == 'practice'
                    ? s.practiceId
                    : s.activityCategory,
                hintText: kind == 'practice'
                    ? 'box-breathing'
                    : 'outdoor-light',
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        const SizedBox(height: 10),
        ScheduleFields(
          draft: draft,
          date: widget.today,
          onChanged: () => setState(() {}),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Adds a trial: a question, an action, a baseline and a trial period, and
/// the measures compared. The report stays descriptive.
final class TrialSheet extends StatefulWidget {
  const TrialSheet({super.key, required this.today});
  final DateTime today;

  @override
  State<TrialSheet> createState() => _TrialSheetState();
}

final class _TrialSheetState extends State<TrialSheet> {
  final question = TextEditingController();
  final action = TextEditingController();
  late DateTime baselineFrom = widget.today.subtract(const Duration(days: 14));
  late DateTime trialFrom = widget.today;
  late DateTime trialUntil = widget.today.add(const Duration(days: 14));
  final outcomes = <int>{2};
  String? problem;

  @override
  void dispose() {
    question.dispose();
    action.dispose();
    super.dispose();
  }

  void _save() {
    final s = S.of(context);
    if (question.text.trim().isEmpty || action.text.trim().isEmpty) {
      setState(() => problem = s.writeQuestion);
      return;
    }
    if (outcomes.isEmpty) {
      setState(() => problem = s.chooseMeasureToCompare);
      return;
    }
    if (!baselineFrom.isBefore(trialFrom) || !trialFrom.isBefore(trialUntil)) {
      setState(() => problem = s.baselineBeforeTrial);
      return;
    }
    final trial = {
      'id': 'trial-${stamp(DateTime.now())}',
      'question': question.text.trim(),
      'action': {'description': action.text.trim()},
      'baseline': {'from': isoDate(baselineFrom), 'until': isoDate(trialFrom)},
      'trial': {'from': isoDate(trialFrom), 'until': isoDate(trialUntil)},
      'outcomes': [for (final i in outcomes) metricPresets[i].$2],
    };
    saveAndClose(
      context,
      s.trialAdded,
      (p) => p.write('trial save', {'trial': trial, 'expectedVersion': 0}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.newTrial,
      action: s.save,
      onAction: _save,
      children: [
        TextField(
          controller: question,
          decoration: InputDecoration(
            labelText: s.question,
            hintText: s.questionHint,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: action,
          decoration: InputDecoration(
            labelText: s.whatYouChange,
            hintText: s.whatYouChangeHint,
            border: const OutlineInputBorder(),
          ),
        ),
        _DateRow(
          label: s.baselineFrom,
          value: baselineFrom,
          onChanged: (d) => setState(() => baselineFrom = d),
        ),
        _DateRow(
          label: s.trialFrom,
          value: trialFrom,
          onChanged: (d) => setState(() => trialFrom = d),
        ),
        _DateRow(
          label: s.trialUntil,
          value: trialUntil,
          onChanged: (d) => setState(() => trialUntil = d),
        ),
        Text(s.compare),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < metricPresets.length; i++)
              FilterChip(
                label: Text(s.metricPreset(metricPresets[i].$1)),
                selected: outcomes.contains(i),
                onSelected: (on) =>
                    setState(() => on ? outcomes.add(i) : outcomes.remove(i)),
              ),
          ],
        ),
        Muted(s.trialNote),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// One saved review run over the last 7, 28 or 90 days: per measure the
/// known days, mean and range, and a line of the daily values.
final class ReviewCard extends StatefulWidget {
  const ReviewCard({super.key, required this.review, required this.today});
  final Map<String, Object?> review;
  final DateTime today;

  @override
  State<ReviewCard> createState() => _ReviewCardState();
}

final class _ReviewCardState extends State<ReviewCard> {
  int days = 7;
  Map<String, Object?>? result;
  String? problem;
  int? _revision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = ProfileScope.of(context);
    if (_revision != profile.revision) {
      _revision = profile.revision;
      _run();
    }
  }

  Future<void> _run() async {
    final end = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day + 1,
    );
    try {
      final r = await ProfileScope.of(context)
          .call<Map<String, Object?>>('review run', {
            'id': widget.review['id'],
            'from': isoDate(end.subtract(Duration(days: days))),
            'until': isoDate(end),
          });
      if (mounted) {
        setState(() {
          result = r;
          problem = null;
        });
      }
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    return SectionCard(
      title: '${widget.review['name']}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.editReview,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => ReviewSheet(existing: widget.review),
            ),
          ),
          _ItemMenu([
            (
              s.deleteForGood,
              () => deleteForGood(
                context,
                'review',
                widget.review,
                '${widget.review['name']}',
                s.deleteReviewBody,
              ),
            ),
          ]),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.review['notes'] != null)
            Muted('${widget.review['notes']}'),
          SegmentedButton<int>(
            segments: [
              for (final n in const [7, 28, 90])
                ButtonSegment(value: n, label: Text(s.daysCount(n))),
            ],
            selected: {days},
            showSelectedIcon: false,
            onSelectionChanged: (v) {
              setState(() => days = v.single);
              _run();
            },
          ),
          if (problem != null) ProblemText(problem!),
          for (final m in (result?['metrics'] as List?) ?? const [])
            () {
              final metric = m as Map;
              final (name, unit) = metricName(metric['metric'], s);
              final sum = (metric['summary'] as Map?) ?? const {};
              final u = unit.isEmpty ? '' : ' $unit';
              final values = [
                for (final d in (metric['days'] as List?) ?? const [])
                  if ((d as Map)['status'] == 'value')
                    double.parse('${d['value']}'),
              ];
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Muted(
                      sum['known'] == 0
                          ? s.noDataOnDays(sum['days'] ?? 0)
                          : [
                              s.meanValue('${f.number(sum['mean'])}$u'),
                              if (sum['min'] != sum['max'])
                                '${f.number(sum['min'])}–${f.number(sum['max'])}$u',
                              s.daysKnown(sum['known'] ?? 0, sum['days'] ?? 0),
                            ].join(' · '),
                    ),
                    if (values.length > 1 && sum['min'] != sum['max'])
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: LineChart(values: values, height: 40),
                      ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// Adds or edits a saved review: a name, measures and notes.
final class ReviewSheet extends StatefulWidget {
  const ReviewSheet({super.key, this.existing});
  final Map<String, Object?>? existing;

  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

final class _ReviewSheetState extends State<ReviewSheet> {
  late final name = TextEditingController(
    text: '${widget.existing?['name'] ?? ''}',
  );
  late final notes = TextEditingController(
    text: '${widget.existing?['notes'] ?? ''}',
  );
  late final List<Object?> kept = [
    for (final m in (widget.existing?['metrics'] as List?) ?? const [])
      if (!metricPresets.any((p) => _key(p.$2) == _key(m))) m,
  ];
  late final selected = <int>{
    for (final m in (widget.existing?['metrics'] as List?) ?? const [])
      for (var i = 0; i < metricPresets.length; i++)
        if (_key(metricPresets[i].$2) == _key(m)) i,
  };
  String? problem;

  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    super.dispose();
  }

  void _save() {
    final s = S.of(context);
    if (name.text.trim().isEmpty) {
      setState(() => problem = s.nameReview);
      return;
    }
    if (selected.isEmpty && kept.isEmpty) {
      setState(() => problem = s.chooseMeasure);
      return;
    }
    final old = widget.existing;
    final review = <String, Object?>{
      'id': old?['id'] ?? 'review-${stamp(DateTime.now())}',
      'name': name.text.trim(),
      'metrics': <Object?>[
        for (final i in selected.toList()..sort()) metricPresets[i].$2,
        ...kept,
      ],
      if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
    };
    saveAndClose(
      context,
      old == null ? s.reviewAdded : s.reviewUpdated,
      (p) => p.write('review save', {
        'review': review,
        'expectedVersion': old?['version'] ?? 0,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: widget.existing == null ? s.newReview : s.reviewNoun,
      action: s.save,
      onAction: _save,
      children: [
        TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: s.name,
            hintText: s.reviewNameHint,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        Text(s.measures),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < metricPresets.length; i++)
              FilterChip(
                label: Text(s.metricPreset(metricPresets[i].$1)),
                selected: selected.contains(i),
                onSelected: (on) =>
                    setState(() => on ? selected.add(i) : selected.remove(i)),
              ),
          ],
        ),
        if (kept.isNotEmpty)
          Muted(s.alsoKept(kept.map((m) => metricName(m, s).$1).join(', '))),
        const SizedBox(height: 10),
        TextField(
          controller: notes,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: s.notesOptional,
            border: const OutlineInputBorder(),
          ),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Reminders on or off for this phone; switching on asks to post
/// notifications and schedules the next week's routines.
final class ReminderSwitch extends StatefulWidget {
  const ReminderSwitch({super.key});

  @override
  State<ReminderSwitch> createState() => _ReminderSwitchState();
}

final class _ReminderSwitchState extends State<ReminderSwitch> {
  bool? on;
  String? message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (on == null) {
      ReminderSettings.enabled(ProfileScope.of(context).path).then((v) {
        if (mounted) setState(() => on = v);
      });
    }
  }

  Future<void> _set(bool value) async {
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    if (value && !await notifier.permit()) {
      setState(() => message = s.notificationsDenied);
      return;
    }
    await ReminderSettings.setEnabled(profile.path, value);
    try {
      final n = await rescheduleReminders(profile);
      if (mounted) {
        setState(() {
          on = value;
          message = value ? s.remindersScheduled(n) : null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => message = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(S.of(context).remindRoutines),
          subtitle: Text(S.of(context).remindNote),
          value: on ?? false,
          onChanged: on == null ? null : _set,
        ),
        if (message != null) Muted(message!),
      ],
    ),
  );
}
