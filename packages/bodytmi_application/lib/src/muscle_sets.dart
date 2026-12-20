import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

/// Schoenfeld, Ogborn & Krieger (2017) compared weekly sets per muscle in
/// three categories, under 5, 5–9 and 10 or more, and found a graded
/// dose-response: more weekly sets, more muscle growth (abstract checked
/// 2026-12-20 via Europe PMC). The categories describe volume; they are
/// not a prescription.
const weeklySetGuidance = {
  'bands': [
    {'id': 'under5', 'below': 5},
    {'id': '5to9', 'from': 5, 'below': 10},
    {'id': '10plus', 'from': 10},
  ],
  'source':
      'Schoenfeld BJ, Ogborn D, Krieger JW. Dose-response relationship '
      'between weekly resistance training volume and increases in muscle '
      'mass: a systematic review and meta-analysis. J Sports Sci '
      '2017;35(11):1073-1082, doi:10.1080/02640414.2016.1210197',
  'note':
      'The categories of weekly sets per muscle compared in the '
      'meta-analysis, which found more growth with more weekly sets. '
      'Counting a secondary muscle as half a set is this app\'s '
      'convention, not the study\'s.',
};

/// The [weeklySetGuidance] band of [setsPerWeek]; null when none.
String? weeklySetBand(double setsPerWeek) => setsPerWeek <= 0
    ? null
    : setsPerWeek < 5
    ? 'under5'
    : setsPerWeek < 10
    ? '5to9'
    : '10plus';

/// Working sets per muscle group (policy `bodytmi-muscle-sets/2`) from
/// finalized sessions that started in [from, until): every completed set
/// that is not a warm-up, planned or extra, of the exercise it was done as
/// (a substitute's when substituted). Each set counts once per dataset
/// muscle group: fully when one of the exercise's primary muscles is in
/// the group, else half when a secondary one is. Muscles come from the
/// exercise's latest catalog revision; exercises without known muscles
/// are listed under `unknown` with their set counts, never guessed.
/// Imported history is not included. Each group also gets `setsPerWeek`
/// (its sets scaled to seven days of the range), the [weeklySetGuidance]
/// `band` that falls in and the dataset's body-map `regions`.
Map<String, Object?> muscleSets({
  required List<TrainingSession> sessions,
  required Map<String, ExerciseMuscles?> muscles,
  required ExerciseDataset dataset,
  required DateTime from,
  required DateTime until,
}) {
  if (!until.isAfter(from)) invalid('until must be after from.');
  final groups = dataset.groups;
  final full = {for (final g in groups) g.id: 0};
  final half = {for (final g in groups) g.id: 0};
  final unknown = <String, int>{};
  var counted = 0, used = 0;
  for (final session in sessions) {
    if (session.status != SessionStatus.finalized ||
        session.startedAt.isBefore(from) ||
        !session.startedAt.isBefore(until))
      continue;
    var any = false;
    for (final set in session.allSets) {
      if (set.status != SetStatus.completed || set.role == 'warmup') continue;
      final exercise =
          set.substitution?.composition.exerciseId ??
          session.definition.slots
              .firstWhere((s) => s.id == set.slotId)
              .exerciseId;
      final m = muscles[exercise];
      Set<String> known(List<String> ids) => {
        for (final id in ids)
          if (dataset.muscles.containsKey(id)) dataset.groupOf(id),
      };
      final primary = known(m?.primary ?? const []);
      final secondary = known(m?.secondary ?? const [])..removeAll(primary);
      counted++;
      any = true;
      if (primary.isEmpty && secondary.isEmpty) {
        unknown[exercise] = (unknown[exercise] ?? 0) + 1;
        continue;
      }
      for (final g in primary) {
        full[g] = full[g]! + 1;
      }
      for (final g in secondary) {
        half[g] = half[g]! + 1;
      }
    }
    if (any) used++;
  }
  String sets(int full, int half) {
    final halves = full * 2 + half;
    return halves.isEven ? '${halves ~/ 2}' : '${halves ~/ 2}.5';
  }

  final weeks = until.difference(from).inSeconds / (7 * 86400);
  double perWeek(String id) => (full[id]! + half[id]! / 2) / weeks;
  final rows = [
    for (final g in groups)
      {
        'id': g.id,
        'name': g.name,
        'regions': g.regions,
        'sets': sets(full[g.id]!, half[g.id]!),
        'setsPerWeek': perWeek(g.id).toStringAsFixed(1),
        'band': weeklySetBand(perWeek(g.id)),
        'primarySets': full[g.id],
        'secondarySets': half[g.id],
      },
  ];
  double value(Map<String, Object?> r) => double.parse('${r['sets']}');
  rows.sort((a, b) => value(b).compareTo(value(a)));
  return {
    'policy': 'bodytmi-muscle-sets/2',
    'weeklySets': weeklySetGuidance,
    'from': formatInstant(from, 0),
    'until': formatInstant(until, 0),
    'dataset': {'id': dataset.id, 'version': dataset.version},
    'sessions': used,
    'sets': counted,
    'groups': rows,
    'unknown': [
      for (final e
          in (unknown.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
        {'exerciseId': e.key, 'sets': e.value},
    ],
  };
}

/// [muscleSets] over the profile's sessions and latest exercise revisions.
Future<Map<String, Object?>> storedMuscleSets(
  TrainingRepository repository, {
  required ExerciseDataset dataset,
  required DateTime from,
  required DateTime until,
}) => repository.transaction(() async {
  final latest = <String, ExerciseRevision>{};
  for (final r in await repository.exerciseRevisions()) {
    if ((latest[r.exercise.id]?.number ?? 0) < r.number)
      latest[r.exercise.id] = r;
  }
  final muscles = {
    for (final e in latest.entries) e.key: e.value.exercise.muscles,
  };
  return muscleSets(
    sessions: await repository.sessions(),
    muscles: muscles,
    dataset: dataset,
    from: from,
    until: until,
  );
});
