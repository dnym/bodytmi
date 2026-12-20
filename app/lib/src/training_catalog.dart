import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'removal.dart';
import 'widgets.dart';
import 'workout_editor.dart' show latestRows, newDeload, newProgressionRule;
import 'workout_model.dart' show freshId;

// ------------------------------------------------------ progression rules

/// Progression rules (More → Setup & data): the named rules workouts use
/// to raise weights and reps. A saved rule never changes, because workouts
/// and past decisions refer to it; a different rule is a new one.
Future<void> openProgressionRules(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const ProgressionRulesScreen()));

/// One line saying what a rule does.
String ruleSummary(S s, Fmt f, Map<String, Object?> preset) {
  final rule = (preset['rule'] as Map?)?.cast<String, Object?>() ?? const {};
  switch (preset['ruleType']) {
    case 'double':
      // A range only; the step and any deload are the exercise's.
      return at(rule, ['lower', 'unit']) == 'rep'
          ? s.ruleRange(
              '${at(rule, ['lower', 'value'])}',
              '${at(rule, ['upper', 'value'])}',
            )
          : double.tryParse('${at(rule, ['step', 'value'])}') == 0
          ? s.ruleFixedTime(
              f.quantity(rule['lower']! as Map<String, Object?>, digits: 3),
              f.quantity(rule['upper']! as Map<String, Object?>, digits: 3),
            )
          : s.ruleTimeRange(
              f.quantity(rule['lower']! as Map<String, Object?>, digits: 3),
              f.quantity(rule['upper']! as Map<String, Object?>, digits: 3),
              f.quantity(rule['step']! as Map<String, Object?>, digits: 3),
            );
    case 'ordinal':
      return s.ruleOrdinal;
    default:
      return s.ruleThreshold;
  }
}

typedef _RuleRow = ({
  Map<String, Object?> preset,
  bool archived,
  List<String> usedIn,
});

typedef _Rules = ({List<_RuleRow> rules, List<_RuleRow> deloads});

final class ProgressionRulesScreen extends StatelessWidget {
  const ProgressionRulesScreen({super.key});

  static Future<_Rules> _load(ProfileClient p) async {
    final archived = {
      for (final id in await p.call<List<Object?>>('preset archived', {}))
        '$id',
    };
    // The workouts (latest revisions) whose exercises name each rule.
    final usedIn = <String, List<String>>{};
    final deloadIn = <String, List<String>>{};
    final workouts = latestRows(
      await p.call<List<Object?>>('store list'),
      'definition',
    );
    for (final row in workouts.values) {
      final def = row['definition']! as Map;
      for (final slot in (def['slots'] as List?) ?? const []) {
        final name = '${def['name'] ?? def['id']}';
        for (final (id, uses) in [
          (at(slot, ['progression', 'preset', 'id']), usedIn),
          (at(slot, ['progression', 'deload']), deloadIn),
        ]) {
          if (id == null) continue;
          final names = uses.putIfAbsent('$id', () => []);
          if (!names.contains(name)) names.add(name);
        }
      }
    }
    final rows = [
      for (final r in latestRows(
        await p.call<List<Object?>>('preset list'),
        'preset',
      ).values)
        (
          preset: (r['preset']! as Map).cast<String, Object?>(),
          archived: archived.contains(at(r, ['preset', 'id'])),
          usedIn: (usedIn['${at(r, ['preset', 'id'])}'] ?? [])..sort(),
        ),
    ];
    String name(_RuleRow r) =>
        '${r.preset['name'] ?? r.preset['id']}'.toLowerCase();
    rows.sort((a, b) => name(a).compareTo(name(b)));
    final archivedDeloads = {
      for (final id in await p.call<List<Object?>>('deload archived', {}))
        '$id',
    };
    final deloads = [
      for (final d in [
        for (final d in await p.call<List<Object?>>('deload list'))
          (d! as Map).cast<String, Object?>(),
      ])
        (
          preset: d,
          archived: archivedDeloads.contains(d['id']),
          usedIn: (deloadIn['${d['id']}'] ?? [])..sort(),
        ),
    ]..sort((a, b) => name(a).compareTo(name(b)));
    return (rules: rows, deloads: deloads);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.progressionRules)),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-rule'),
        onPressed: () async {
          final profile = ProfileScope.of(context);
          final taken = latestRows(
            await profile.call<List<Object?>>('preset list'),
            'preset',
          ).keys.toSet();
          if (!context.mounted) return;
          await newProgressionRule(context, taken: taken);
        },
        icon: const Icon(Icons.add),
        label: Text(s.newRule),
      ),
      body: ProfileLoader<_Rules>(
        load: _load,
        builder: (context, data) {
          final rows = data.rules;
          final f = Fmt.of(context);
          Widget tile(_RuleRow r) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${r.preset['name'] ?? r.preset['id']}'),
            subtitle: Text(
              [
                ruleSummary(s, f, r.preset),
                r.usedIn.isEmpty
                    ? s.notUsedInWorkouts
                    : s.usedInWorkouts(r.usedIn.join(', ')),
              ].join('\n'),
            ),
            isThreeLine: true,
            trailing: CatalogRecordMenu(
              kind: 'preset',
              id: '${r.preset['id']}',
              name: '${r.preset['name'] ?? r.preset['id']}',
              archived: r.archived,
            ),
          );
          Widget deloadTile(_RuleRow d) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${d.preset['name'] ?? s.deloadName('${d.preset['after']}', '${d.preset['percent']}')}',
            ),
            subtitle: Text(
              [
                s.deloadName('${d.preset['after']}', '${d.preset['percent']}'),
                d.usedIn.isEmpty
                    ? s.notUsedInWorkouts
                    : s.usedInWorkouts(d.usedIn.join(', ')),
              ].join('\n'),
            ),
            isThreeLine: true,
            trailing: CatalogRecordMenu(
              kind: 'deload',
              id: '${d.preset['id']}',
              name: '${d.preset['name'] ?? d.preset['id']}',
              archived: d.archived,
            ),
          );
          final active = [
            for (final r in rows)
              if (!r.archived) r,
          ];
          final archived = [
            for (final r in rows)
              if (r.archived) r,
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              SectionCard(
                child: active.isEmpty
                    ? EmptyNote(s.noProgressionRules)
                    : Column(children: [for (final r in active) tile(r)]),
              ),
              Muted(s.rulesNote),
              if (archived.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.archivedItems(archived.length)),
                  children: [for (final r in archived) tile(r)],
                ),
              const SizedBox(height: 12),
              // Deloads are records of their own, picked per exercise.
              SectionCard(
                title: s.deloadsTitle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!data.deloads.any((d) => !d.archived))
                      EmptyNote(s.noDeloads),
                    for (final d in data.deloads)
                      if (!d.archived) deloadTile(d),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('new-deload'),
                        onPressed: () => newDeload(
                          context,
                          taken: {
                            for (final d in data.deloads) '${d.preset['id']}',
                          },
                        ),
                        icon: const Icon(Icons.add),
                        label: Text(s.newDeloadEllipsis),
                      ),
                    ),
                  ],
                ),
              ),
              Muted(s.deloadsNote),
              if (data.deloads.any((d) => d.archived))
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    s.archivedItems(
                      data.deloads.where((d) => d.archived).length,
                    ),
                  ),
                  children: [
                    for (final d in data.deloads)
                      if (d.archived) deloadTile(d),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

// -------------------------------------------------------- exercise groups

/// Exercise groups (More → Setup & data): your own overlapping groups of
/// exercises (families), used to filter Progress. A group only gathers
/// exercises for viewing; each keeps its own history and progression.
Future<void> openExerciseGroups(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const ExerciseGroupsScreen()));

/// The groups (latest revisions, not archived) as id → {name, exercises}.
Future<Map<String, ({String name, Set<String> exercises})>> exerciseGroups(
  ProfileClient p,
) async {
  final archived = {
    for (final id in await p.call<List<Object?>>('family archived', {})) '$id',
  };
  return {
    for (final e in latestRows(
      await p.call<List<Object?>>('family list'),
      'family',
    ).entries)
      if (!archived.contains(e.key))
        e.key: (
          name: '${at(e.value, ['family', 'name'])}',
          exercises: {
            for (final x in (at(e.value, ['family', 'exercises']) as List))
              '$x',
          },
        ),
  };
}

typedef _GroupData = ({
  List<Map<String, Object?>> rows,
  Set<String> archived,
  CatalogNames names,
  List<String> exercises,
});

final class ExerciseGroupsScreen extends StatelessWidget {
  const ExerciseGroupsScreen({super.key});

  static Future<_GroupData> _load(ProfileClient p) async {
    final rows =
        latestRows(
          await p.call<List<Object?>>('family list'),
          'family',
        ).values.toList()..sort(
          (a, b) => '${at(a, ['family', 'name'])}'.toLowerCase().compareTo(
            '${at(b, ['family', 'name'])}'.toLowerCase(),
          ),
        );
    return (
      rows: rows,
      archived: {
        for (final id in await p.call<List<Object?>>('family archived', {}))
          '$id',
      },
      names: await CatalogNames.load(p),
      exercises: latestRows(
        await p.call<List<Object?>>('exercise list'),
        'exercise',
      ).keys.toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.exerciseGroups)),
      body: ProfileLoader<_GroupData>(
        load: _load,
        builder: (context, data) {
          Future<void> edit([Map<String, Object?>? row]) =>
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _GroupSheet(
                  row: row,
                  taken: {
                    for (final r in data.rows) '${at(r, ['family', 'id'])}',
                  },
                  exercises: data.exercises,
                  names: data.names,
                ),
              );
          Widget tile(Map<String, Object?> r) {
            final family = (r['family']! as Map).cast<String, Object?>();
            final members = [
              for (final x in family['exercises']! as List)
                data.names.exercise(context, '$x'),
            ]..sort();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${family['name']}'),
              subtitle: Text(
                members.isEmpty ? s.groupEmpty : members.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: CatalogRecordMenu(
                kind: 'family',
                id: '${family['id']}',
                name: '${family['name']}',
                archived: data.archived.contains(family['id']),
              ),
              onTap: () => edit(r),
            );
          }

          bool gone(Map<String, Object?> r) =>
              data.archived.contains(at(r, ['family', 'id']));
          final active = data.rows.where((r) => !gone(r)).toList();
          final archived = data.rows.where(gone).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              SectionCard(
                child: active.isEmpty
                    ? EmptyNote(s.noExerciseGroups)
                    : Column(children: [for (final r in active) tile(r)]),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('new-group'),
                  onPressed: edit,
                  icon: const Icon(Icons.add),
                  label: Text(s.newGroup),
                ),
              ),
              const SizedBox(height: 8),
              Muted(s.exerciseGroupNote),
              if (archived.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.archivedItems(archived.length)),
                  children: [for (final r in archived) tile(r)],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A group's name and members; saving publishes a new revision.
final class _GroupSheet extends StatefulWidget {
  const _GroupSheet({
    this.row,
    required this.taken,
    required this.exercises,
    required this.names,
  });
  final Map<String, Object?>? row;
  final Set<String> taken;
  final List<String> exercises;
  final CatalogNames names;

  @override
  State<_GroupSheet> createState() => _GroupSheetState();
}

final class _GroupSheetState extends State<_GroupSheet> {
  late final name = TextEditingController(
    text: '${at(widget.row, ['family', 'name']) ?? ''}',
  );
  late final members = {
    for (final x
        in (at(widget.row, ['family', 'exercises']) as List?) ?? const [])
      '$x',
  };
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final title = name.text.trim();
    if (title.isEmpty) {
      setState(() => problem = s.groupNeedsName);
      return;
    }
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      await profile.write('family publish', {
        'family': {
          'id':
              at(widget.row, ['family', 'id']) ??
              freshId(title, widget.taken, fallback: 'group'),
          'name': title,
          'exercises': members.toList()..sort(),
        },
        'expectedRevision': widget.row?['revision'] ?? 0,
      });
      navigator.pop();
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    // Members no longer in the catalog stay listed, so they can be removed.
    final all = {...widget.exercises, ...members}.toList()
      ..sort(
        (a, b) => widget.names
            .exercise(context, a)
            .toLowerCase()
            .compareTo(widget.names.exercise(context, b).toLowerCase()),
      );
    return EntrySheet(
      title: widget.row == null ? s.newGroup : s.editGroup,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        TextField(
          key: const ValueKey('group-name'),
          controller: name,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: s.name,
            border: const OutlineInputBorder(),
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        if (all.isEmpty) Muted(s.noExercisesForGroup),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final id in all)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(widget.names.exercise(context, id)),
                  value: members.contains(id),
                  onChanged: (v) => setState(
                    () => v == true ? members.add(id) : members.remove(id),
                  ),
                ),
            ],
          ),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
