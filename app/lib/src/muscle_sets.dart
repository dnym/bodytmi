import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'exercise_dataset.dart' show exerciseDataset;
import 'format.dart';
import 'l10n/strings.dart';
import 'muscle_map.dart';
import 'profile.dart';
import 'quick_entry.dart' show EntrySheet, ProblemText, saveAndClose;
import 'widgets.dart';

/// Working sets per muscle group over the last 7 days or 4 weeks (per
/// week), from `store muscle-sets`, on the Train tab.
final class MuscleSetsCard extends StatefulWidget {
  const MuscleSetsCard({super.key, this.clock});

  /// Fixed "now" for tests.
  final DateTime? clock;

  @override
  State<MuscleSetsCard> createState() => _MuscleSetsCardState();
}

final class _MuscleSetsCardState extends State<MuscleSetsCard> {
  int weeks = 1;

  Future<(Map<String, Object?>, CatalogNames)> _load(ProfileClient p) async {
    final until = widget.clock ?? DateTime.now();
    final data = await p.call<Map<String, Object?>>('store muscle-sets', {
      'from': isoInstant(until.subtract(Duration(days: 7 * weeks))),
      'until': isoInstant(until),
      'exerciseDataset': await exerciseDataset(),
    });
    return (data, await CatalogNames.load(p));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SectionCard(
      title: s.setsPerMuscle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 1, label: Text(s.last7Days)),
              ButtonSegment(value: 4, label: Text(s.last4Weeks)),
            ],
            selected: {weeks},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (v) => setState(() => weeks = v.single),
          ),
          const SizedBox(height: 8),
          ProfileLoader<(Map<String, Object?>, CatalogNames)>(
            key: ValueKey(weeks),
            load: _load,
            builder: (context, loaded) => _body(context, loaded.$1, loaded.$2),
          ),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    Map<String, Object?> data,
    CatalogNames names,
  ) {
    final s = S.of(context);
    final f = Fmt.of(context);
    if (data['sets'] == 0) return EmptyNote(s.noMuscleSets);
    final groups = [
      for (final g in data['groups']! as List) g as Map<String, Object?>,
    ];
    double sets(Map<String, Object?> g) => double.parse('${g['sets']}') / weeks;
    final trained = groups.where((g) => sets(g) > 0).toList();
    final most = trained.isEmpty ? 1.0 : sets(trained.first);
    final untrained = [
      for (final g in groups)
        if (sets(g) == 0) s.muscleGroup('${g['id']}'),
    ];
    final unknown = [
      for (final u in data['unknown']! as List) '${(u as Map)['exerciseId']}',
    ];
    final scheme = Theme.of(context).colorScheme;
    // The body map: each region shaded by its group's weekly-set band.
    Color shade(String band) => scheme.primary.withValues(
      alpha: switch (band) {
        'under5' => 0.3,
        '5to9' => 0.62,
        _ => 1.0,
      },
    );
    final colors = {
      for (final g in groups)
        if (g['band'] case final String band)
          for (final r in (g['regions'] as List?) ?? const [])
            '$r': shade(band),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MuscleMap(
          key: const ValueKey('muscle-map'),
          colors: colors,
          labels: (s.bodyFront, s.bodyBack),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          children: [
            for (final (band, label) in [
              ('under5', s.setsUnder5),
              ('5to9', s.sets5to9),
              ('10plus', s.sets10plus),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: shade(band),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(label, style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
          ],
        ),
        const SizedBox(height: 4),
        Muted(s.weeklySetsNote, align: TextAlign.center),
        const SizedBox(height: 10),
        for (final g in trained)
          Padding(
            key: ValueKey('muscle-${g['id']}'),
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(
                    s.muscleGroup('${g['id']}'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: sets(g) / most,
                      minHeight: 10,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ),
                SizedBox(
                  width: 76,
                  child: Text(
                    weeks == 1
                        ? f.number(sets(g))
                        : s.perWeek(f.number(sets(g))),
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        if (untrained.isNotEmpty) ...[
          const SizedBox(height: 8),
          Muted(s.notTrained(untrained.join(', '))),
        ],
        if (unknown.isNotEmpty) ...[
          Muted(
            s.noMusclesKnown(
              unknown.map((id) => names.exercise(context, id)).join(', '),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final id in unknown)
                ActionChip(
                  key: ValueKey('set-muscles-$id'),
                  avatar: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(s.setMusclesFor(names.exercise(context, id))),
                  onPressed: () => editExerciseMuscles(context, id),
                ),
            ],
          ),
        ],
        const SizedBox(height: 4),
        Muted(s.muscleSetsNote),
      ],
    );
  }
}

/// The OpenExerciseDB muscle groups, which [editExerciseMuscles] offers.
const muscleGroupIds = [
  'chest',
  'back',
  'lower_back',
  'shoulders',
  'biceps',
  'triceps',
  'forearms',
  'abs',
  'glutes',
  'quads',
  'hamstrings',
  'adductors',
  'calves',
  'neck',
];

/// Lets the user set an exercise's main and other muscle groups and
/// publishes a new revision (the first one, named [name], when the
/// exercise is not published yet). Muscles finer than a group, as library
/// exercises carry, are kept unless their list changes.
Future<void> editExerciseMuscles(
  BuildContext context,
  String exerciseId, {
  String? name,
}) async {
  final profile = ProfileScope.of(context);
  Map<String, Object?>? current;
  try {
    current = await profile.call<Map<String, Object?>>('exercise show', {
      'exerciseId': exerciseId,
    });
  } on BodyTmiException catch (e) {
    if (e.code != 'not_found') rethrow;
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _MusclesSheet(
      exerciseId: exerciseId,
      revision: current?['revision'] as int? ?? 0,
      exercise:
          (current?['exercise'] as Map<String, Object?>?) ??
          {'id': exerciseId, 'name': ?name},
    ),
  );
}

final class _MusclesSheet extends StatefulWidget {
  const _MusclesSheet({
    required this.exerciseId,
    required this.revision,
    required this.exercise,
  });
  final String exerciseId;
  final int revision;
  final Map<String, Object?> exercise;

  @override
  State<_MusclesSheet> createState() => _MusclesSheetState();
}

final class _MusclesSheetState extends State<_MusclesSheet> {
  late final List<String> primary = _list('primary');
  late final List<String> secondary = _list('secondary');
  String? problem;

  List<String> _list(String key) => [
    for (final m
        in ((widget.exercise['muscles'] as Map?)?[key] as List?) ?? const [])
      '$m',
  ];

  void _cycle(String group) => setState(() {
    problem = null;
    if (primary.remove(group)) {
      secondary.add(group);
    } else if (!secondary.remove(group)) {
      primary.add(group);
    }
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    return EntrySheet(
      title: s.musclesTitle,
      action: s.save,
      onAction: () {
        if (primary.isEmpty) {
          setState(() => problem = s.chooseMainMuscle);
          return;
        }
        saveAndClose(
          context,
          s.musclesSaved,
          (p) => p.write('exercise publish', {
            'exercise': {
              ...widget.exercise,
              'muscles': {'primary': primary, 'secondary': secondary},
            },
            'expectedRevision': widget.revision,
          }),
        );
      },
      children: [
        Muted(s.musclesHint),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final g in muscleGroupIds)
              ChoiceChip(
                key: ValueKey('muscle-group-$g'),
                label: Text(
                  primary.contains(g)
                      ? '${s.muscleGroup(g)} · ${s.mainMuscle}'
                      : secondary.contains(g)
                      ? '${s.muscleGroup(g)} · ${s.alsoWorks}'
                      : s.muscleGroup(g),
                ),
                selected: primary.contains(g) || secondary.contains(g),
                selectedColor: primary.contains(g)
                    ? scheme.primaryContainer
                    : scheme.secondaryContainer,
                showCheckmark: false,
                onSelected: (_) => _cycle(g),
              ),
          ],
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
