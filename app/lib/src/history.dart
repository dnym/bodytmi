import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'training_catalog.dart' show exerciseGroups;
import 'widgets.dart';

/// One exercise as done (exercise, implementation and equipment), with its
/// separate series: a heavy and a light slot, or two programs, never merge.
final class ExerciseHistory {
  ExerciseHistory(this.key, this.context);
  final String key;
  final Map<String, Object?> context;
  final weight = <Map<String, Object?>>[]; // series of mass or load
  final duration = <Map<String, Object?>>[];
  final reps = <Map<String, Object?>>[];

  String get exercise => '${context['exercise']}';

  /// The series charted per workout: weight, else time, else reps.
  List<Map<String, Object?>> get main => weight.isNotEmpty
      ? weight
      : duration.isNotEmpty
      ? duration
      : reps;

  /// Whether every series came from an imported history.
  bool get imported =>
      [...weight, ...duration, ...reps].every((s) => s['imported'] == true);

  /// When the exercise was last done ('' when it has no points).
  String get latestAt {
    var latest = '';
    for (final s in [...weight, ...duration, ...reps]) {
      for (final p in (s['points'] as List?) ?? const []) {
        final at = '${(p as Map)['startedAt']}';
        if (at.compareTo(latest) > 0) latest = at;
      }
    }
    return latest;
  }

  /// The newest session's top weight (or time), or its best reps.
  Map<String, Object?>? get latestTop {
    final points = [
      for (final s in main)
        ...((s['points'] as List?) ?? const []).cast<Map<String, Object?>>(),
    ]..sort((a, b) => '${a['startedAt']}'.compareTo('${b['startedAt']}'));
    if (points.isEmpty) return null;
    final last = points.last['sessionId'];
    Map<String, Object?>? top;
    for (final p in points.where((p) => p['sessionId'] == last)) {
      if (top == null || _value(p) > _value(top)) top = p;
    }
    return top;
  }
}

/// An imported series (bodytmi-imported-series) in the shape of a native
/// one, marked imported. It stays its own series: the exercise is the
/// mapped catalog id, else the name the source app used.
Map<String, Object?> importedSeries(Map<String, Object?> s) {
  final c = (s['context'] as Map?) ?? const {};
  return {
    'imported': true,
    'metric': c['metric'],
    'unit': c['unit'],
    'context': importedContext(c),
    'points': [
      for (final p in ((s['points'] as List?) ?? const []).cast<Map>())
        importedPoint(p),
    ],
  };
}

Map<String, Object?> importedContext(Map c) => {
  'exercise': c['exerciseId'] ?? c['exerciseName'],
  'implementation': c['implementationId'],
  'equipment': c['equipment'],
  'role': c['role'],
  'namespace': c['namespace'],
  'imported': true,
};

Map<String, Object?> importedPoint(Map p) => {
  'sessionId': 'imported:${p['sessionSourceId']}',
  'setId': p['setSourceId'],
  'startedAt': p['startedAt'] ?? p['date'],
  'actual': p['value'],
};

double _value(Map<String, Object?> point) =>
    double.parse('${at(point, ['actual', 'value'])}');

String _pretty(String id) => prettyId(id);

/// Everything with finished history, grouped per exercise as done.
Future<List<ExerciseHistory>> exerciseHistories(ProfileClient p) async {
  final out = <String, ExerciseHistory>{};
  for (final metric in ['mass', 'load', 'duration', 'reps']) {
    final r = await p.call<Map<String, Object?>>('store series', {
      'metric': metric,
      'includeImported': true,
    });
    final imported = (at(r, ['imported', 'series']) as List?) ?? const [];
    for (final series in [
      for (final s in (r['series'] as List?) ?? const [])
        s as Map<String, Object?>,
      for (final s in imported) importedSeries(s as Map<String, Object?>),
    ]) {
      final c = (series['context'] as Map<String, Object?>?) ?? const {};
      final key = '${c['exercise']}|${c['implementation']}|${c['equipment']}';
      final h = out.putIfAbsent(key, () => ExerciseHistory(key, c));
      (switch (metric) {
        'reps' => h.reps,
        'duration' => h.duration,
        _ => h.weight,
      }).add(series);
    }
  }
  final list = out.values.toList()
    ..sort((a, b) => a.exercise.compareTo(b.exercise));
  return list;
}

/// The Train tab's list of exercises with history.
typedef _Progress = (
  List<ExerciseHistory>,
  CatalogNames,
  Map<String, ({String name, Set<String> exercises})>,
);

/// How many exercises the Train tab's Progress card lists.
const progressShown = 5;

Widget _exerciseTile(
  BuildContext context,
  ExerciseHistory h,
  CatalogNames names,
) {
  final f = Fmt.of(context);
  final s = S.of(context);
  return ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(names.exercise(context, h.exercise)),
    subtitle: Text(
      [
        if (h.context['implementation'] != null)
          names.implementation(context, '${h.context['implementation']}'),
        if (h.context['equipment'] != null)
          names.equipment(context, '${h.context['equipment']}'),
        if (h.imported) s.imported,
      ].join(' · '),
    ),
    trailing: h.latestTop == null
        ? null
        : Text(
            f.quantity(
              at(h.latestTop, ['actual', 'entered']) ?? h.latestTop!['actual'],
              digits: 3,
            ),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExerciseHistoryScreen(
          history: h,
          name: names.exercise(context, h.exercise),
        ),
      ),
    ),
  );
}

Future<_Progress> _loadProgress(ProfileClient p) async => (
  await exerciseHistories(p),
  await CatalogNames.load(p),
  await exerciseGroups(p),
);

/// The Train tab's Progress card: the exercises done most recently, and a
/// link to all of them. The whole list is its own screen, so the tab stays
/// short however much history there is.
final class ProgressCard extends StatelessWidget {
  const ProgressCard({super.key});

  @override
  Widget build(BuildContext context) => ProfileLoader<_Progress>(
    load: _loadProgress,
    builder: (context, data) {
      final (all, names, _) = data;
      final s = S.of(context);
      final recent = [...all]..sort((a, b) => b.latestAt.compareTo(a.latestAt));
      return SectionCard(
        title: s.progress,
        child: all.isEmpty
            ? EmptyNote(s.progressEmpty)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final h in recent.take(progressShown))
                    _exerciseTile(context, h, names),
                  // Always there: the full screen also filters by group.
                  ListTile(
                    key: const ValueKey('all-exercises'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.allExercises(all.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AllProgressScreen(),
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

/// Every exercise with history, by name, optionally one exercise group.
final class AllProgressScreen extends StatefulWidget {
  const AllProgressScreen({super.key});

  @override
  State<AllProgressScreen> createState() => _AllProgressScreenState();
}

final class _AllProgressScreenState extends State<AllProgressScreen> {
  /// The exercise group shown (More → Exercise groups), or null for all.
  String? group;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).progress)),
    body: ProfileLoader<_Progress>(
      load: _loadProgress,
      builder: (context, data) {
        final (all, names, groups) = data;
        final s = S.of(context);
        final members = groups[group]?.exercises;
        final list = [
          for (final h in all)
            if (members == null || members.contains(h.exercise)) h,
        ];
        final sorted = groups.entries.toList()
          ..sort(
            (a, b) => a.value.name.toLowerCase().compareTo(
              b.value.name.toLowerCase(),
            ),
          );
        final head = groups.isEmpty ? 0 : 1;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: head + (list.isEmpty ? 1 : list.length),
          itemBuilder: (context, i) {
            if (i < head) {
              return Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(s.allGroups),
                    selected: members == null,
                    onSelected: (_) => setState(() => group = null),
                  ),
                  for (final g in sorted)
                    ChoiceChip(
                      key: ValueKey('group-${g.key}'),
                      label: Text(g.value.name),
                      selected: group == g.key,
                      onSelected: (_) => setState(() => group = g.key),
                    ),
                ],
              );
            }
            if (list.isEmpty) {
              return EmptyNote(
                all.isEmpty ? s.progressEmpty : s.groupNoHistory,
              );
            }
            return _exerciseTile(context, list[i - head], names);
          },
        );
      },
    ),
  );
}

/// One exercise: a chart of the top weight (or reps) per workout for each
/// separate series, its recent workouts, and contextual records per rep
/// count. Records compare only sets with the other metrics equal.
final class ExerciseHistoryScreen extends StatelessWidget {
  const ExerciseHistoryScreen({
    super.key,
    required this.history,
    required this.name,
  });
  final ExerciseHistory history;
  final String name;

  bool _same(Object? context) {
    final c = (context as Map?) ?? const {};
    return c['exercise'] == history.context['exercise'] &&
        c['implementation'] == history.context['implementation'] &&
        c['equipment'] == history.context['equipment'];
  }

  Future<List<Map<String, Object?>>> _records(ProfileClient p) async {
    final out = <Map<String, Object?>>[];
    final metrics = {for (final s in history.main) '${s['metric']}'};
    for (final metric in metrics) {
      final r = await p.call<Map<String, Object?>>('store records', {
        'metric': metric,
        'direction': 'higher',
        'includeImported': true,
      });
      for (final g in (r['groups'] as List?) ?? const []) {
        if (_same((g as Map)['context'])) out.add(g as Map<String, Object?>);
      }
      for (final g in (at(r, ['imported', 'groups']) as List?) ?? const []) {
        final c = importedContext((g as Map)['context'] as Map? ?? const {});
        if (_same(c)) {
          out.add({
            ...g as Map<String, Object?>,
            'context': c,
            'bestSources': [
              for (final b in (g['bestSources'] as List?) ?? const [])
                importedPoint(b as Map),
            ],
          });
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final main = history.main;
    // Reps per set, to describe a top weight set as "72.5 kg × 3".
    final repsBySet = <String, Object?>{
      for (final s in history.reps)
        for (final p in ((s['points'] as List?) ?? const []).cast<Map>())
          '${p['sessionId']}/${p['setId']}': at(p, ['actual', 'value']),
    };
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          for (final series in main) _seriesCard(f, series, repsBySet),
          ProfileLoader<List<Map<String, Object?>>>(
            load: _records,
            builder: (context, groups) => SectionCard(
              title: f.s.records,
              child: groups.isEmpty
                  ? EmptyNote(f.s.noRecords)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final g in _sorted(groups))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(child: Text(_heldText(f, g))),
                                Text(
                                  f.quantity(g['best'], digits: 3),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Muted(
                                  f.shortDate(
                                    _localDate(
                                      at(g, ['bestSources', 0, 'startedAt']),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Muted(f.s.recordsNote),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  static List<Map<String, Object?>> _sorted(
    List<Map<String, Object?>> g,
  ) => [...g]
    ..sort((a, b) {
      final ra = double.tryParse('${at(a, ['heldActuals', 'reps', 'value'])}');
      final rb = double.tryParse('${at(b, ['heldActuals', 'reps', 'value'])}');
      return (ra ?? 0).compareTo(rb ?? 0);
    });

  static String _heldText(Fmt f, Map<String, Object?> g) {
    final held = (g['heldActuals'] as Map?) ?? const {};
    final reps = at(held, ['reps', 'value']);
    final role = at(g, ['context', 'role']);
    final roleText = [
      if (role != null && role != 'work') ' (${f.s.role('$role')})',
      if (at(g, ['context', 'imported']) == true) ' · ${f.s.imported}',
    ].join();
    if (reps != null) return '${f.s.bestAt(f.s.reps(f.number(reps)))}$roleText';
    if (held.isEmpty) return '${f.s.best}$roleText';
    return '${f.s.bestAt(held.entries.map((e) => f.quantity(e.value, digits: 3)).join(', '))}$roleText';
  }

  static String _localDate(Object? instant) {
    final t = DateTime.tryParse('$instant')?.toLocal();
    return t == null ? '' : isoDate(t);
  }

  Widget _seriesCard(
    Fmt f,
    Map<String, Object?> series,
    Map<String, Object?> repsBySet,
  ) {
    final c = (series['context'] as Map?) ?? const {};
    final points = ((series['points'] as List?) ?? const [])
        .cast<Map<String, Object?>>();
    // The top set of each workout, oldest first.
    final top = <String, Map<String, Object?>>{};
    final count = <String, int>{};
    for (final p in points) {
      final id = '${p['sessionId']}';
      count[id] = (count[id] ?? 0) + 1;
      if (top[id] == null || _value(p) > _value(top[id]!)) top[id] = p;
    }
    final sessions = top.values.toList()
      ..sort((a, b) => '${a['startedAt']}'.compareTo('${b['startedAt']}'));
    final role = c['role'] == null || c['role'] == 'work'
        ? ''
        : ' · ${f.s.role('${c['role']}')}';
    return SectionCard(
      title: c['imported'] == true
          ? '${f.s.importedSeries('${c['namespace']}')}$role'
          : '${_pretty('${c['templateId']}')} · ${_pretty('${c['slotId']}')}$role',
      trailing: Muted('${series['unit']}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sessions.length > 1)
            LineChart(values: [for (final p in sessions) _value(p)], height: 90)
          else
            Muted(f.s.oneWorkoutSoFar),
          const SizedBox(height: 8),
          for (final p in sessions.reversed.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 72,
                    child: Muted(f.shortDate(_localDate(p['startedAt']))),
                  ),
                  Expanded(
                    child: Text(
                      [
                        f.quantity(
                          at(p, ['actual', 'entered']) ?? p['actual'],
                          digits: 3,
                        ),
                        if (series['metric'] != 'reps' &&
                            repsBySet['${p['sessionId']}/${p['setId']}'] !=
                                null)
                          '× ${f.number(repsBySet['${p['sessionId']}/${p['setId']}'])}',
                      ].join(' '),
                    ),
                  ),
                  Muted(f.s.sets(count['${p['sessionId']}'] ?? 0)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
