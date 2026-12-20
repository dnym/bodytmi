import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart' show PresentationLocale;
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'exercise_dataset.dart';
import 'effort.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'muscle_sets.dart' show editExerciseMuscles;
import 'profile.dart';
import 'removal.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'outline_model.dart';
import 'widgets.dart';
import 'workout_model.dart';

part 'workout_grid.dart';
part 'workout_options.dart';
part 'workout_outline.dart';

/// The latest revision of each id in a `<kind> list` result.
Map<String, Map<String, Object?>> latestRows(List<Object?> rows, String kind) {
  final out = <String, Map<String, Object?>>{};
  for (final r in rows) {
    final row = r! as Map<String, Object?>;
    final id = '${at(row, [kind, 'id'])}';
    if (((out[id]?['revision'] as int?) ?? 0) < (row['revision']! as int)) {
      out[id] = row;
    }
  }
  return out;
}

/// "2 min", "90 s", "1 min 30 s".
String restText(S s, int seconds) {
  if (seconds < 60) return s.secondsShort(seconds);
  if (seconds % 60 == 0) return s.minutesShort(seconds ~/ 60);
  return s.minutesSeconds(seconds ~/ 60, seconds % 60);
}

/// Workouts published in the profile, newest revision of each, with a
/// button for a new one. Shown on Start a program.
final class WorkoutsCard extends StatelessWidget {
  const WorkoutsCard({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => ProfileLoader<(List<Map<String, Object?>>, List<Map<String, Object?>>)>(
    load: (p) async {
      final archived = {
        for (final a in await p.call<List<Object?>>('store archived'))
          '${(a! as Map)['templateId']}',
      };
      final rows =
          latestRows(
            await p.call<List<Object?>>('store list'),
            'definition',
          ).values.toList()..sort(
            (a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()),
          );
      bool gone(Map<String, Object?> r) =>
          archived.contains('${at(r, ['definition', 'id'])}');
      return (rows.where((r) => !gone(r)).toList(), rows.where(gone).toList());
    },
    builder: (context, data) {
      final s = S.of(context);
      final (rows, archived) = data;
      return SectionCard(
        title: s.yourWorkouts,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rows.isEmpty) EmptyNote(s.noWorkoutsYet),
            for (final r in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_name(r)),
                subtitle: Text(
                  s.exerciseCount(
                    (at(r, ['definition', 'slots']) as List?)?.length ?? 0,
                  ),
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: s.moreOptions,
                  onSelected: (v) => switch (v) {
                    'duplicate' => openWorkoutEditor(
                      context,
                      existing: r,
                      copy: true,
                    ),
                    'archive' => _archive(context, r),
                    _ => _delete(context, r, archived: false),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'duplicate', child: Text(s.duplicate)),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(s.archiveWorkout),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(s.deleteWorkout),
                    ),
                  ],
                ),
                onTap: () => openWorkoutEditor(context, existing: r),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => openWorkoutEditor(context),
                icon: const Icon(Icons.add),
                label: Text(s.newWorkout),
              ),
            ),
            if (archived.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(s.archivedWorkouts(archived.length)),
                children: [
                  Muted(s.archivedWorkoutsNote),
                  for (final r in archived)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_name(r)),
                      trailing: PopupMenuButton<String>(
                        tooltip: s.moreOptions,
                        onSelected: (v) => v == 'restore'
                            ? _restore(context, r)
                            : _delete(context, r, archived: true),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'restore',
                            child: Text(s.restoreWorkout),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(s.deleteWorkout),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );

  static String _name(Map<String, Object?> r) =>
      '${at(r, ['definition', 'name']) ?? prettyId('${at(r, ['definition', 'id'])}')}';

  static String _id(Map<String, Object?> r) => '${at(r, ['definition', 'id'])}';

  static Future<void> _run(
    BuildContext context,
    Future<void> Function(ProfileClient p) action,
  ) async {
    final p = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(p);
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  static Future<void> _archive(BuildContext context, Map<String, Object?> r) =>
      _run(
        context,
        (p) => p.write<Object?>('store archive', {
          'templateId': _id(r),
          'at': isoInstant(DateTime.now()),
        }),
      );

  static Future<void> _restore(BuildContext context, Map<String, Object?> r) =>
      _run(
        context,
        (p) => p.write<Object?>('store unarchive', {'templateId': _id(r)}),
      );

  /// Deletes an unused workout outright. One with history is offered
  /// archiving instead; from the archived list it can be deleted with its
  /// history after a warning. Pinned workouts (programs...) stay.
  static Future<void> _delete(
    BuildContext context,
    Map<String, Object?> r, {
    required bool archived,
  }) async {
    final s = S.of(context);
    final p = ProfileScope.of(context);
    final name = _name(r);
    final Map<String, Object?> usage;
    try {
      usage = await p.call<Map<String, Object?>>('store usage', {
        'templateId': _id(r),
      });
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!context.mounted) return;
    final pinnedBy = [
      for (final key in const [
        'programs',
        'graphs',
        'links',
        'blueprintInstances',
      ])
        for (final id in (usage[key] as List?) ?? const []) prettyId('$id'),
    ];
    final sessions = usage['sessions'] as int? ?? 0;
    Future<bool> ask(
      String title,
      String body,
      String action, {
      bool danger = false,
    }) async =>
        await showDialog<bool>(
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
                style: danger
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      )
                    : null,
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
            ],
          ),
        ) ==
        true;
    if (pinnedBy.isNotEmpty) {
      if (archived) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(s.cannotDeleteWorkout(name)),
            content: Text(s.workoutPinnedBy(pinnedBy.join(', '))),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(s.ok),
              ),
            ],
          ),
        );
      } else if (await ask(
        s.cannotDeleteWorkout(name),
        '${s.workoutPinnedBy(pinnedBy.join(', '))} ${s.archiveInstead}',
        s.archiveWorkout,
      )) {
        if (context.mounted) await _archive(context, r);
      }
      return;
    }
    if (sessions == 0) {
      if (await ask(s.deleteWorkoutTitle(name), s.deleteUnusedBody, s.delete) &&
          context.mounted) {
        await _run(
          context,
          (p) => p.write<Object?>('store delete', {
            'templateId': _id(r),
            'confirm': true,
          }),
        );
      }
      return;
    }
    if (!archived) {
      if (await ask(
            s.workoutHasHistory(name),
            s.workoutHasHistoryBody(sessions),
            s.archiveWorkout,
          ) &&
          context.mounted) {
        await _archive(context, r);
      }
      return;
    }
    if (await ask(
          s.deleteWorkoutTitle(name),
          s.deleteWithHistoryBody(sessions),
          s.deleteForGood,
          danger: true,
        ) &&
        context.mounted) {
      await _run(
        context,
        (p) => p.write<Object?>('store delete', {
          'templateId': _id(r),
          'confirm': true,
          'withHistory': true,
        }),
      );
    }
  }
}

/// Opens the editor on a new workout, or on [existing] (a `store list`
/// row): in the simple view when it fits, else in the advanced view. Only
/// a workout neither can read is refused, with a dialog.
///
/// With [copy], [existing] opens as a new workout of its own ("… copy").
/// Returns the workout saved, or null when nothing was.
Future<({String id, int revision})?> openWorkoutEditor(
  BuildContext context, {
  Map<String, Object?>? existing,
  bool copy = false,
}) async {
  WorkoutDraft? draft;
  Outline? outline;
  final copyName = existing == null
      ? ''
      : S.of(context).copyOf('${at(existing, ['definition', 'name']) ?? ''}');
  if (existing != null) {
    draft = _editable(existing);
    if (draft == null) {
      try {
        outline = Outline.fromDefinition(
          existing['definition']! as Map<String, Object?>,
        );
      } on Object {
        outline = null;
      }
    }
    if (draft == null && outline == null) {
      final s = S.of(context);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.cannotEditWorkout),
          content: Text(s.cannotEditWorkoutBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.ok),
            ),
          ],
        ),
      );
      return null;
    }
  }
  if (copy) {
    // The same content under a name and an identity of its own.
    draft
      ?..id = ''
      ..name = copyName;
    outline
      ?..id = ''
      ..name = copyName;
  }
  if (!context.mounted) return null;
  return Navigator.of(context).push(
    MaterialPageRoute<({String id, int revision})>(
      builder: (_) => WorkoutEditorScreen(
        draft: draft,
        outline: outline,
        revision: copy ? null : existing?['revision'] as int?,
        existing: existing != null && !copy,
      ),
    ),
  );
}

WorkoutDraft? _editable(Map<String, Object?> row) {
  try {
    return decodeWorkout(row['definition']! as Map<String, Object?>);
  } on NotEditable {
    return null;
  }
}

final class _EditorData {
  _EditorData(
    this.exercises,
    this.implementations,
    this.equipment,
    this.presets,
    this.deloads,
    this.templateIds,
    this.names,
  );
  final Map<String, Map<String, Object?>> exercises; // id → entry
  final Map<String, Map<String, Object?>> implementations;
  final Map<String, Map<String, Object?>> equipment;
  final Map<String, Map<String, Object?>> presets; // id → revision row
  final Map<String, Map<String, Object?>> deloads; // id → deload, not archived
  final Set<String> templateIds;
  final CatalogNames names;

  List<MapEntry<String, Map<String, Object?>>> implementationsOf(String ex) => [
    for (final e in implementations.entries)
      if (e.value['exerciseId'] == ex) e,
  ];
}

final class WorkoutEditorScreen extends StatefulWidget {
  const WorkoutEditorScreen({
    super.key,
    this.draft,
    this.outline,
    this.revision,
    this.existing = false,
  });

  /// The workout to edit in the simple view; with neither this nor
  /// [outline] a new one starts.
  final WorkoutDraft? draft;

  /// The workout to edit in the advanced view.
  final Outline? outline;

  /// Editing a published workout (not a new one).
  final bool existing;

  /// Its published revision (the compare-and-set base), null when new.
  final int? revision;

  @override
  State<WorkoutEditorScreen> createState() => _WorkoutEditorScreenState();
}

final class _WorkoutEditorScreenState extends State<WorkoutEditorScreen> {
  late WorkoutDraft draft =
      widget.draft ??
      WorkoutDraft(
        id: widget.outline?.id ?? '',
        name: widget.outline?.name ?? '',
        blocks: [],
      );

  /// Non-null in the advanced view.
  late Outline? outline = widget.outline;
  late final name = TextEditingController(text: draft.name);

  /// Exercises typed in by name, not in the catalog: id → name. They are
  /// published to the catalog when the workout is saved.
  final custom = <String, String>{};
  bool busy = false;

  /// The workout as opened, to tell whether leaving would lose changes.
  late final String _opened = _snapshot();

  String _snapshot() {
    try {
      return jsonEncode({
        'name': name.text.trim(),
        'definition': outline?.definition() ?? encodeWorkout(draft),
      });
    } on Object {
      return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _opened;
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  /// Back with unsaved changes asks first.
  Future<void> _leave() async {
    final navigator = Navigator.of(context);
    if (_snapshot() == _opened || await confirmDiscard(context)) {
      navigator.pop();
    }
  }

  static Future<_EditorData> _load(ProfileClient p) async {
    Map<String, Map<String, Object?>> entries(
      Map<String, Map<String, Object?>> rows,
      String kind,
    ) => {
      for (final e in rows.entries)
        e.key: e.value[kind]! as Map<String, Object?>,
    };
    return _EditorData(
      entries(
        latestRows(await p.call('exercise list'), 'exercise'),
        'exercise',
      ),
      entries(
        latestRows(await p.call('implementation list'), 'implementation'),
        'implementation',
      ),
      entries(
        latestRows(await p.call('equipment list'), 'equipment'),
        'equipment',
      ),
      latestRows(await p.call('preset list'), 'preset'),
      await () async {
        final archived = {
          for (final id in await p.call<List<Object?>>('deload archived', {}))
            '$id',
        };
        return {
          for (final d in [
            for (final d in await p.call<List<Object?>>('deload list'))
              (d! as Map).cast<String, Object?>(),
          ])
            if (!archived.contains(d['id'])) '${d['id']}': d,
        };
      }(),
      latestRows(await p.call('store list'), 'definition').keys.toSet(),
      await CatalogNames.load(p),
    );
  }

  String _exerciseName(_EditorData d, String id) =>
      custom[id] ?? d.names.exercise(context, id);

  Future<void> _save(_EditorData d) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (name.text.trim().isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(s.workoutNeedsName)));
      return;
    }
    if (outline == null && draft.blocks.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(s.workoutNeedsExercise)));
      return;
    }
    draft.name = name.text.trim();
    final id = outline?.id ?? draft.id;
    final newId = id.isEmpty
        ? freshId(draft.name, d.templateIds, fallback: 'workout')
        : id;
    draft.id = newId;
    outline
      ?..id = newId
      ..name = draft.name;
    final Map<String, Object?> definition;
    try {
      definition = outline?.definition() ?? encodeWorkout(draft);
      WorkoutDefinition.fromJson(definition);
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    final used = {
      for (final e in outline?.slots ?? draft.exercises) e.exercise,
      for (final a in outline?.amraps ?? const <Node>[])
        for (final x
            in (at(a, ['roundDefinition', 'slots']) as List?) ?? const [])
          '${(x as Map)['exercise']}',
    };
    final profile = ProfileScope.of(context);
    setState(() => busy = true);
    try {
      for (final e in custom.entries) {
        if (!used.contains(e.key)) continue;
        if (d.exercises.containsKey(e.key)) continue;
        // Setting its muscles may already have published it.
        try {
          await profile.call<Object?>('exercise show', {'exerciseId': e.key});
          continue;
        } on BodyTmiException catch (x) {
          if (x.code != 'not_found') rethrow;
        }
        await profile.write('exercise publish', {
          'exercise': {'id': e.key, 'name': e.value},
          'expectedRevision': 0,
        });
      }
      final r = await profile.write<Map<String, Object?>>('store publish', {
        'definition': definition,
        'expectedRevision': widget.revision ?? 0,
      });
      navigator.pop((id: newId, revision: (r['revision'] as int?) ?? 1));
      messenger.showSnackBar(SnackBar(content: Text(s.workoutSavedPlain)));
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => busy = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// The range [e]'s double progression moves through, by target metric.
  (String, String)? _workRange(_EditorData d, Fmt f, ExerciseDraft e) {
    final preset = d.presets[e.preset?.id]?['preset'];
    if (preset is! Map || preset['ruleType'] != 'double') return null;
    final rule = preset['rule'];
    if (rule is! Map || rule.containsKey('leverStep')) return null;
    final metric = at(rule, ['lower', 'unit']) == 'rep' ? 'reps' : 'duration';
    if (!e.targets.containsKey(metric)) return null;
    return (
      metric,
      '${f.number(at(rule, ['lower', 'value']), digits: 0)}–'
          '${f.number(at(rule, ['upper', 'value']), digits: 0)}',
    );
  }

  /// The one group of work sets the exercise sheet can show among a
  /// straight block's [groups], or null when its sets are laid out in a way
  /// only the grid edits.
  static SetGroup? _workGroup(List<SetGroup>? groups) {
    if (groups == null) return null;
    final work = [
      for (final g in groups)
        if (g.role == 'work' && g.ramp == null) g,
    ];
    return work.length == 1 && !work.single.eachSide ? work.single : null;
  }

  Future<ExerciseDraft?> _editExercise(
    _EditorData d, {
    ExerciseDraft? existing,
    List<SetGroup>? groups,
  }) async {
    final work = _workGroup(groups);
    final backoffs = [
      for (final g in groups ?? const <SetGroup>[])
        if (g.role == 'backoff') g,
    ];
    final taken = draft.takenIds;
    if (existing != null) taken.remove(existing.slotId);
    final result = await showModalBottomSheet<_ExerciseResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ExerciseSheet(
        data: d,
        existing: existing,
        custom: custom,
        takenIds: taken,
        work: work,
        backoff: backoffs.length == 1 ? backoffs.single : null,
        otherBackoffs: backoffs.length > 1,
      ),
    );
    if (result == null) return null;
    if (work != null) result.applySets?.call(groups!, work);
    if (result.customName != null) {
      custom[result.exercise.exercise] = result.customName!;
    }
    return result.exercise;
  }

  Future<void> _addExercise(_EditorData d) async {
    // The next exercise usually has the sets, rest and effort of the one
    // before it.
    SetGroup? before;
    for (final b in draft.blocks) {
      before = _workGroup(b.superset ? null : b.groups) ?? before;
    }
    final groups = [
      SetGroup(
        id: '',
        effortId: '',
        count: before?.count ?? 3,
        restBetween: before == null || before.count == 1
            ? 120
            : before.restBetween,
        rpe: before?.rpe,
      ),
    ];
    final e = await _editExercise(d, groups: groups);
    if (e == null) return;
    setState(
      () => draft.blocks.add(
        BlockDraft.straight(
          id: '',
          exercise: e,
          groups: groups,
          wrapped: groups.length > 1,
        )..restAfterFollows = true,
      ),
    );
  }

  Future<void> _addSuperset(_EditorData d) async {
    final first = await _editExercise(d);
    if (first == null || !mounted) return;
    final second = await _editExercise(d);
    if (second == null) return;
    setState(
      () => draft.blocks.add(
        BlockDraft.superset(
          id: '',
          sequenceId: '',
          effortIds: [],
          exercises: [first, second],
        )..restAfterFollows = true,
      ),
    );
  }

  /// Switches between the simple and the advanced view. The simple view
  /// takes the workout only when it fits its shape.
  void _setAdvanced(bool advanced) {
    final s = S.of(context);
    if (advanced == (outline != null)) return;
    if (advanced) {
      if (draft.blocks.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workoutNeedsExercise)));
        return;
      }
      setState(
        () =>
            outline = Outline.fromDefinition(encodeWorkout(draft))
              ..name = name.text,
      );
      return;
    }
    try {
      final o = outline!;
      final simple = decodeWorkout({
        ...o.definition(),
        'id': o.id.isEmpty ? 'workout' : o.id,
      })..id = o.id;
      setState(() {
        draft = simple;
        outline = null;
      });
    } on NotEditable {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.needsAdvancedView)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: _scaffold(context, s),
    );
  }

  Widget _scaffold(BuildContext context, S s) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing ? s.editWorkout : s.newWorkout),
      ),
      body: ProfileLoader<_EditorData>(
        load: _load,
        builder: (context, d) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: s.name,
                hintText: s.workoutNameHint,
                border: const OutlineInputBorder(),
              ),
            ),
            if (widget.revision != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Muted(s.editPublishesRevision(widget.revision! + 1)),
              ),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(s.simpleView)),
                ButtonSegment(value: true, label: Text(s.advancedView)),
              ],
              selected: {outline != null},
              showSelectedIcon: false,
              onSelectionChanged: (v) => _setAdvanced(v.single),
            ),
            const SizedBox(height: 8),
            if (outline case final o?)
              _OutlineEditor(
                outline: o,
                data: d,
                custom: custom,
                changed: () => setState(() {}),
              )
            else ...[
              for (final (i, b) in draft.blocks.indexed) _blockCard(d, i, b),
              if (draft.blocks.isEmpty)
                SectionCard(child: EmptyNote(s.workoutEmpty)),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _addExercise(d),
                    icon: const Icon(Icons.add),
                    label: Text(s.addExercise),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _addSuperset(d),
                    icon: const Icon(Icons.swap_vert),
                    label: Text(s.addSuperset),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => _save(d),
              child: Text(s.saveWorkout),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blockCard(_EditorData d, int index, BlockDraft b) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final last = index == draft.blocks.length - 1;
    return SectionCard(
      title: b.superset
          ? s.superset
          : _exerciseName(d, b.exercises.single.exercise),
      trailing: PopupMenuButton<String>(
        tooltip: s.moreOptions,
        onSelected: (v) async {
          final blocks = draft.blocks;
          if (v == 'duplicate') {
            final copy = duplicateBlock(b, draft.takenIds);
            setState(() => blocks.insert(index + 1, copy));
            // A copy is usually the same setup with another exercise.
            if (!copy.superset) {
              final edited = await _editExercise(
                d,
                existing: copy.exercises.single,
                groups: copy.groups,
              );
              if (edited != null && mounted) {
                // A new exercise gets a slot named after it.
                if (edited.exercise != b.exercises.single.exercise) {
                  final taken = draft.takenIds..remove(edited.slotId);
                  edited.slotId = freshId(edited.exercise, taken);
                }
                setState(() => copy.exercises[0] = edited);
              }
            }
            return;
          }
          setState(() {
            switch (v) {
              case 'up':
                blocks.insert(index - 1, blocks.removeAt(index));
              case 'down':
                blocks.insert(index + 1, blocks.removeAt(index));
              case 'delete':
                blocks.removeAt(index);
            }
          });
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'duplicate', child: Text(s.duplicate)),
          if (index > 0) PopupMenuItem(value: 'up', child: Text(s.moveUp)),
          if (!last) PopupMenuItem(value: 'down', child: Text(s.moveDown)),
          PopupMenuItem(value: 'delete', child: Text(s.remove)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (ei, e) in b.exercises.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                b.superset
                    ? '${String.fromCharCode(65 + ei)}. ${_exerciseName(d, e.exercise)}'
                    : _exerciseDetail(d, e),
              ),
              subtitle: b.superset
                  ? Text('${_exerciseDetail(d, e)} · ${_targets(f, e.targets)}')
                  : null,
              trailing: const Icon(Icons.edit_outlined, size: 20),
              onTap: () async {
                final edited = await _editExercise(
                  d,
                  existing: e,
                  groups: b.superset ? null : b.groups,
                );
                if (edited != null) {
                  setState(() {
                    b.exercises[ei] = edited;
                    if (b.groups.length > 1) b.wrapped = true;
                  });
                }
              },
            ),
          if (b.superset) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                s.roundsWithRest(
                  b.rounds,
                  restLabel(s, b.restBetween, b.restBetweenMax),
                ),
              ),
              trailing: const Icon(Icons.edit_outlined, size: 20),
              onTap: () => _editSuperset(b),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final e = await _editExercise(d);
                  if (e != null) setState(() => b.exercises.add(e));
                },
                icon: const Icon(Icons.add),
                label: Text(s.addToSuperset),
              ),
            ),
          ] else
            _SetGrid(
              key: ObjectKey(b),
              exercise: b.exercises.single,
              block: b,
              workRange: _workRange(d, f, b.exercises.single),
              changed: () => setState(() {}),
              editRamp: (g) => _editGroup(b, b.groups.indexOf(g)),
              addWarmups: () => _editGroup(
                b,
                null,
                initial: SetGroup(
                  id: '',
                  effortId: '',
                  role: 'warmup',
                  ramp: {
                    'scheme': {'mode': 'percent'},
                  },
                ),
              ),
            ),
          if (!last) _blockRestTile(b),
        ],
      ),
    );
  }

  Widget _blockRestTile(BlockDraft b) {
    final s = S.of(context);
    final (seconds, max, manual, hard, failed) = b.effectiveRestAfter;
    final (between, betweenMax, betweenHard, betweenFailed) = b.restBetweenSets;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.timer_outlined, size: 20),
      title: Text(
        seconds > 0 || manual
            ? s.restBeforeNext(
                    restLabel(s, seconds, max, manual, hard, failed),
                  ) +
                  (b.restAfterFollows ? s.sameRestSuffix : '')
            : s.noRestBeforeNext,
      ),
      trailing: const Icon(Icons.edit_outlined, size: 20),
      onTap: () async {
        final v = await showModalBottomSheet<(RestValue, bool)>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _RestSheet(
            title: s.restBeforeNextTitle,
            initial: (
              seconds: b.restAfter,
              max: b.restAfterMax,
              manual: b.restAfterManual,
              hard: b.restAfterHard,
              failed: b.restAfterFailed,
            ),
            follows: b.restAfterFollows,
            between: between > 0
                ? restLabel(
                    s,
                    between,
                    betweenMax,
                    false,
                    betweenHard,
                    betweenFailed,
                  )
                : null,
          ),
        );
        if (v == null) return;
        setState(() {
          b.restAfterFollows = v.$2;
          if (!v.$2) {
            b.restAfter = v.$1.seconds;
            b.restAfterMax = v.$1.max;
            b.restAfterManual = v.$1.manual;
            b.restAfterHard = v.$1.hard;
            b.restAfterFailed = v.$1.failed;
          }
        });
      },
    );
  }

  String _exerciseDetail(_EditorData d, ExerciseDraft e) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final line = _exerciseParts(d, e, s, f).join(' · ');
    return line.isEmpty ? line : line[0].toUpperCase() + line.substring(1);
  }

  List<String> _exerciseParts(_EditorData d, ExerciseDraft e, S s, Fmt f) {
    return [
      if (d.implementations.containsKey(e.implementation))
        d.names.implementation(context, e.implementation),
      if (e.equipment != null) d.names.equipment(context, e.equipment!),
      if (!_inStraightBlock(e)) _targets(f, e.targets),
      if (e.preset != null)
        s.progressesWith(
          '${at(d.presets[e.preset!.id], ['preset', 'name']) ?? e.preset!.id}',
        ),
      // The exercise's own step, beside the rule it is used with.
      if (e.preset != null)
        if (e.progress['step'] case final Map step)
          e.progress['equipmentStep'] == true
              ? s.stepEquipment
              : s.progressionStepNote(
                  f.quantity(step['entered'] ?? step, digits: 3),
                ),
    ];
  }

  // Straight blocks show targets on their group lines instead.
  bool _inStraightBlock(ExerciseDraft e) =>
      draft.blocks.any((x) => !x.superset && x.exercises.single == e);

  static String _targets(Fmt f, Map<String, QuantityJson> t) {
    final s = f.s;
    final reps = t['reps'];
    final weight = t['mass'] ?? t['load'];
    final duration = t['duration'];
    return [
      if (reps != null) s.reps(f.number(reps['value'], digits: 2)),
      if (duration != null) f.quantity(duration, digits: 2),
      if (weight != null) f.quantity(weight, digits: 2),
      for (final e in t.entries)
        if (!const {'reps', 'mass', 'load', 'duration'}.contains(e.key))
          '${s.metric(e.key)} ${f.quantity(e.value, digits: 2)}',
    ].join(' · ');
  }

  Future<void> _editSuperset(BlockDraft b) async {
    final r = await showModalBottomSheet<(int, RestValue, bool)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SupersetSheet(block: b),
    );
    if (r == null) return;
    setState(() {
      b.rounds = r.$1;
      b.restBetween = r.$2.seconds;
      b.restBetweenMax = r.$2.max;
      b.restBetweenHard = r.$2.hard;
      b.restBetweenFailed = r.$2.failed;
      if (r.$3 && b.exercises.length > 2) {
        b.exercises.removeLast();
        if (b.effortIds.length > b.exercises.length) b.effortIds.removeLast();
      }
    });
  }

  Future<void> _editGroup(BlockDraft b, int? index, {SetGroup? initial}) async {
    final e = b.exercises.single;
    final g = index == null
        ? initial ?? SetGroup(id: '', effortId: '', role: 'work')
        : b.groups[index];
    final r = await showModalBottomSheet<_GroupResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _GroupSheet(
        exercise: e,
        group: g,
        isNew: index == null,
        canDelete: index != null && b.groups.length > 1,
        hasNext: index == null || index < b.groups.length - 1,
      ),
    );
    if (r == null) return;
    setState(() {
      if (r.delete) {
        b.groups.removeAt(index!);
        return;
      }
      g
        ..role = r.role
        ..count = r.count
        ..restBetween = r.restBetween.seconds
        ..restBetweenMax = r.restBetween.max
        ..restBetweenHard = r.restBetween.hard
        ..restBetweenFailed = r.restBetween.failed
        ..restAfter = r.restAfter.seconds
        ..restAfterMax = r.restAfter.max
        ..restAfterManual = r.restAfter.manual
        ..restAfterHard = r.restAfter.hard
        ..restAfterFailed = r.restAfter.failed
        ..targets = r.targets
        ..objectives = r.objectives
        ..eachSide = r.eachSide
        ..rpe = r.rpe
        ..ramp = r.ramp;
      if (index == null) {
        final first = b.groups.indexWhere((x) => x.role != 'warmup');
        if (g.role == 'warmup' && first >= 0) {
          // Warm-ups go before the sets they warm up for, resting before
          // the first of them.
          if (g.restAfter == 0 && !g.restAfterManual) {
            g.restAfter = g.restBetween > 0 ? g.restBetween : 120;
          }
          b.groups.insert(first, g);
        } else {
          // The group before the new one rests as long as between its sets
          // unless it already has its own rest.
          final prev = b.groups.last;
          if (prev.restAfter == 0) prev.restAfter = prev.restBetween;
          b.groups.add(g);
        }
      }
    });
  }
}

// ---------------------------------------------------------------- exercise

final class _ExerciseResult {
  _ExerciseResult(this.exercise, this.customName, this.applySets);
  final ExerciseDraft exercise;
  final String? customName;

  /// Writes what the sheet says about the sets into the block's groups:
  /// the work sets into their group, back-off sets after it.
  final void Function(List<SetGroup> groups, SetGroup work)? applySets;
}

/// The progression choice "add weight at the top of the range".
const _byRange = '\u0001range';

/// What a set is measured by.
enum TargetKind { repsWeight, reps, time, timeWeight, other }

TargetKind targetKind(Map<String, QuantityJson> t) {
  if (t.containsKey('duration')) {
    // Time with a weight held or carried.
    return t.containsKey('mass') || t.containsKey('load')
        ? TargetKind.timeWeight
        : TargetKind.time;
  }
  if (t.containsKey('reps') &&
      (t.containsKey('mass') || t.containsKey('load'))) {
    return TargetKind.repsWeight;
  }
  if (t.containsKey('reps')) return TargetKind.reps;
  return t.isEmpty ? TargetKind.repsWeight : TargetKind.other;
}

final class _ExerciseSheet extends StatefulWidget {
  const _ExerciseSheet({
    required this.data,
    required this.custom,
    required this.takenIds,
    this.existing,
    this.work,
    this.backoff,
    this.otherBackoffs = false,
  });
  final _EditorData data;
  final Map<String, String> custom;
  final Set<String> takenIds;
  final ExerciseDraft? existing;

  /// The exercise's work sets when they are one group the sheet can show
  /// (how many, the rest between them, a rep range, the target effort);
  /// null where the sets are laid out some other way (supersets, several
  /// work groups), which the grid edits.
  final SetGroup? work;

  /// The block's one group of back-off sets, and whether it has several
  /// (which the grid edits).
  final SetGroup? backoff;
  final bool otherBackoffs;

  @override
  State<_ExerciseSheet> createState() => _ExerciseSheetState();
}

final class _ExerciseSheetState extends State<_ExerciseSheet> {
  late String? exercise = widget.existing?.exercise;
  String? customName;

  /// The name of an exercise just copied from the library (not yet in the
  /// loaded catalog).
  String? displayName;
  late String? implementation = widget.existing?.implementation;
  late String? equipment = widget.existing?.equipment;
  late TargetKind kind = targetKind(widget.existing?.targets ?? const {});
  late final String massKey =
      widget.existing?.targets.containsKey('load') == true ? 'load' : 'mass';
  final reps = TextEditingController();
  final weight = TextEditingController();
  final duration = TextEditingController();
  late final note = TextEditingController(
    text: '${widget.existing?.extra['setupNote'] ?? ''}',
  );
  late final prep = TextEditingController(
    text: switch ((widget.existing?.extra['timing']
        as Map?)?['preparationMilliseconds']) {
      final int ms when ms > 0 => '${ms ~/ 1000}',
      _ => '',
    },
  );
  late String unit = '${widget.existing?.targets[massKey]?['unit'] ?? 'kg'}';
  late bool prefill =
      widget.existing == null || widget.existing!.prefill.contains(massKey);

  /// The progression is the range typed here (a double progression made
  /// or found when the sheet closes), not a rule picked by name.
  late bool rangeProgress = _plainRange(widget.existing?.preset?.id);
  late String? preset = rangeProgress ? null : widget.existing?.preset?.id;
  bool _choseProgression = false;

  bool _plainRange(String? id) {
    final row = id == null ? null : widget.data.presets[id];
    final rule = at(row, ['preset', 'rule']);
    return at(row, ['preset', 'ruleType']) == 'double' &&
        rule is Map &&
        !rule.containsKey('leverStep');
  }

  bool get _rangeAllowed =>
      kind == TargetKind.repsWeight || kind == TargetKind.timeWeight;

  /// The top of the range (reps or seconds), the sets and the rest between
  /// them, and seconds added per workout to a time target.
  final repsTo = TextEditingController();
  final durationTo = TextEditingController();
  late final sets = TextEditingController(text: '${widget.work?.count ?? 3}');
  late final rest = TextEditingController(
    text: switch (widget.work) {
      null => '120',
      // One set rests before whatever follows it.
      final g when g.count == 1 && g.restAfter > 0 => '${g.restAfter}',
      final g => '${g.restBetween}',
    },
  );
  final more = TextEditingController(text: '5');
  late String? rpe = widget.work?.rpe;

  /// Back-off sets after the work sets: how many, their share of the first
  /// work set's weight, and their reps.
  late final backSets = TextEditingController(
    text: widget.backoff == null ? '' : '${widget.backoff!.count}',
  );
  final backPercent = TextEditingController(text: '90');
  final backReps = TextEditingController();
  final backRepsTo = TextEditingController();
  late String? backRpe = widget.backoff?.rpe;

  /// Rest between the back-off sets; empty means the rest of the sets above.
  late final backRest = TextEditingController(
    text:
        widget.backoff == null || '${widget.backoff!.restBetween}' == rest.text
        ? ''
        : '${widget.backoff!.restBetween}',
  );

  /// The sheet shows back-off sets it can read: none yet, or one group at
  /// a share of the first work set.
  bool get _backoffHere {
    if (widget.work == null || widget.otherBackoffs) return false;
    if (kind != TargetKind.repsWeight) return false;
    final b = widget.backoff;
    if (b == null) return true;
    return b.ramp == null &&
        !b.eachSide &&
        at(b.relative, [massKey, 'of']) == 'firstWork' &&
        !b.relative.containsKey('reps') &&
        (b.objectives['reps'] == null ||
            at(b.objectives, ['reps', 'mode']) == 'range');
  }

  bool get _backoffAsked =>
      backSets.text.trim().isNotEmpty && backSets.text.trim() != '0';

  /// What the exercise gives a double progression: how much the weight
  /// goes up, whether the equipment used gives the step and the heaviest
  /// weight, and a deload.
  final step = TextEditingController();
  late bool equipmentStep = widget.existing?.progress['equipmentStep'] == true;
  late bool equipmentMaximum =
      widget.existing?.progress['equipmentMaximum'] == true;
  late String? deload = widget.existing?.progress['deload'] as String?;

  /// What the instances of the chosen equipment can load, for [_stepsFor].
  List<
    ({String name, Map<String, Object?> smallest, Map<String, Object?> highest})
  >
  _steps = const [];
  String? _stepsFor;

  String? get _ruleType => rangeProgress
      ? 'double'
      : preset == null
      ? null
      : at(widget.data.presets[preset], ['preset', 'ruleType']) as String?;

  /// Whether the exercise gives the chosen rule its weight step here: a
  /// double or threshold progression on reps with a weight, or a double
  /// progression on time with a weight. A rule that
  /// moves other levers keeps the steps the workout already has.
  /// A rule saved before rules were reduced to their scheme holds its own
  /// step and deload, and takes nothing from the exercise.
  bool get _completeRule {
    if (rangeProgress) return false;
    final rule = at(widget.data.presets[preset], ['preset', 'rule']);
    return rule is Map &&
        (rule.containsKey('leverStep') ||
            rule.containsKey('increments') ||
            rule.containsKey('deloadAfter') && _ruleType == 'ordinal');
  }

  bool get _double =>
      !_completeRule &&
      (_ruleType == 'double' || _ruleType == 'threshold') &&
      (kind == TargetKind.repsWeight ||
          (kind == TargetKind.timeWeight && _ruleType == 'double')) &&
      (widget.existing?.preset?.id != preset ||
          widget.existing?.progress['steps'] == null);

  /// A staged scheme decides itself what follows its last stage.
  bool get _ownDeload =>
      at(widget.data.presets[preset], ['preset', 'rule', 'stages']) == null;

  /// A level ladder takes only a deload, when it names a level to go back
  /// to.
  bool get _ladderDeload =>
      !_completeRule &&
      _ruleType == 'ordinal' &&
      at(widget.data.presets[preset], ['preset', 'rule', 'deloadLevel']) !=
          null;

  bool get _deloadHere => (_double && _ownDeload) || _ladderDeload;

  Future<void> _loadSteps() async {
    final wanted = _double ? equipment : null;
    if (wanted == _stepsFor) return;
    _stepsFor = wanted;
    if (wanted == null) {
      if (mounted) setState(() => _steps = const []);
      return;
    }
    final profile = ProfileScope.of(context);
    final found =
        <
          ({
            String name,
            Map<String, Object?> smallest,
            Map<String, Object?> highest,
          })
        >[];
    try {
      for (final row in await profile.call<List<Object?>>(
        'instance inventory',
      )) {
        final instance = (row! as Map)['instance']! as Map;
        if (instance['equipmentId'] != wanted) continue;
        final steps = await profile.call<Map<String, Object?>>(
          'instance steps',
          {'instanceId': instance['id']},
        );
        if (steps['smallestStep'] case final Map<String, Object?> smallest) {
          found.add((
            name: '${instance['name'] ?? prettyId('${instance['id']}')}',
            smallest: smallest,
            highest: steps['highest']! as Map<String, Object?>,
          ));
        }
      }
    } on BodyTmiException {
      // Shown without the equipment's steps.
    }
    if (mounted && _stepsFor == wanted) setState(() => _steps = found);
  }

  /// The instances the typed fixed step cannot be loaded on.
  List<String> _notLoadable(S s, Fmt f) {
    final typed = double.tryParse(
      parseDecimal(f.locale, step.text.trim()) ?? '',
    );
    if (typed == null || typed <= 0 || equipmentStep) return const [];
    final kilograms = unit == 'lb' ? typed * 0.45359237 : typed;
    return [
      for (final i in _steps)
        if (double.tryParse('${i.smallest['value']}') case final smallest?
            when smallest > 0 &&
                ((kilograms / smallest) - (kilograms / smallest).round())
                        .abs() >
                    1e-6)
          s.stepNotLoadable(
            '${step.text.trim()} $unit',
            i.name,
            f.quantity(i.smallest, digits: 3),
          ),
    ];
  }

  /// Slot fields edited under More options, and the metrics other than
  /// weight that start from last time.
  late Map<String, Object?> extra = {...?widget.existing?.extra};
  late Set<String> otherPrefill = {
    for (final p in widget.existing?.prefill ?? const <String>[])
      if (p != massKey) p,
  };
  String? problem;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final f = Fmt.of(context);
    final t = widget.existing?.targets ?? const {};
    String shown(QuantityJson? q) =>
        q == null ? '' : f.number(q['value'], digits: 3);
    reps.text = shown(t['reps']);
    weight.text = shown(t[massKey]);
    duration.text = shown(t['duration']);
    if (rangeProgress) {
      final rule =
          at(widget.data.presets[widget.existing!.preset!.id], [
                'preset',
                'rule',
              ])!
              as Map;
      String part(String key) => f.number(at(rule, [key, 'value']), digits: 3);
      if (kind == TargetKind.timeWeight) {
        duration.text = part('lower');
        durationTo.text = part('upper');
        more.text = part('step');
      } else {
        reps.text = part('lower');
        repsTo.text = part('upper');
      }
    } else if (widget.work?.objectives['reps'] case final Map o
        when o['mode'] == 'range') {
      reps.text = f.number(at(o, ['minimum', 'value']), digits: 0);
      repsTo.text = f.number(at(o, ['maximum', 'value']), digits: 0);
    }
    // A range typed where no progression is chosen progresses through it,
    // unless told otherwise.
    for (final c in [repsTo, durationTo]) {
      c.addListener(() {
        if (_choseProgression) return;
        final wanted =
            _rangeAllowed &&
            (kind == TargetKind.timeWeight ? durationTo : repsTo).text
                .trim()
                .isNotEmpty;
        if (wanted && !rangeProgress && preset == null) {
          setState(() => rangeProgress = true);
        } else if (!wanted && rangeProgress && widget.existing == null) {
          setState(() => rangeProgress = false);
        }
      });
    }
    if (widget.backoff case final b? when _backoffHere) {
      final factor = double.tryParse('${at(b.relative, [massKey, 'factor'])}');
      if (factor != null) {
        backPercent.text = f.number('${factor * 100}', digits: 1);
      }
      if (b.objectives['reps'] case final Map o) {
        backReps.text = f.number(at(o, ['minimum', 'value']), digits: 0);
        backRepsTo.text = f.number(at(o, ['maximum', 'value']), digits: 0);
      } else {
        backReps.text = shown(b.targets['reps'] ?? t['reps']);
      }
    }
    backSets.addListener(() => setState(() {}));
    final own = widget.existing?.progress['step'] as Map?;
    step.text = own == null
        ? (unit == 'lb' ? '5' : '2.5')
        : f.number(
            (own['entered'] as Map?)?['value'] ?? own['value'],
            digits: 3,
          );
    _loadSteps();
  }

  @override
  void dispose() {
    step.dispose();
    repsTo.dispose();
    durationTo.dispose();
    sets.dispose();
    rest.dispose();
    backSets.dispose();
    backRest.dispose();
    backPercent.dispose();
    backReps.dispose();
    backRepsTo.dispose();
    more.dispose();
    reps.dispose();
    weight.dispose();
    duration.dispose();
    note.dispose();
    prep.dispose();
    super.dispose();
  }

  String _name(String id) =>
      widget.custom[id] ??
      (id == exercise ? customName ?? displayName : null) ??
      widget.data.names.exercise(context, id);

  Future<void> _pickExercise() async {
    final picked = await showModalBottomSheet<_Picked>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExercisePicker(data: widget.data, custom: widget.custom),
    );
    if (picked == null) return;
    setState(() {
      exercise = picked.id;
      customName = picked.customName;
      displayName = picked.displayName;
      _justAdopted = picked.libraryId;
      final impls = widget.data.implementationsOf(picked.id);
      implementation =
          picked.implementation ??
          (impls.isEmpty ? 'standard' : impls.first.key);
    });
  }

  /// The library ID of the chosen exercise, when it came from there.
  String? get _libraryId {
    final e = exercise;
    if (e == null) return null;
    final entry = widget.data.exercises[e];
    if (entry != null) {
      return at(entry, ['source', 'dataset']) == 'openexercisedb'
          ? '${at(entry, ['source', 'id'])}'
          : null;
    }
    return _justAdopted;
  }

  String? _justAdopted;

  /// Muscles saved here, newer than the editor's loaded catalog.
  final _muscles = <String, Map<String, Object?>?>{};

  String _musclesSummary(S s, String id) {
    final m = _muscles.containsKey(id)
        ? _muscles[id]
        : widget.data.exercises[id]?['muscles'] as Map<String, Object?>?;
    final primary = [
      for (final x in (m?['primary'] as List?) ?? const []) '$x',
    ];
    if (primary.isEmpty) return s.musclesNotSet;
    final secondary = [
      for (final x in (m?['secondary'] as List?) ?? const []) '$x',
    ];
    String names(List<String> ids) => ids.map(s.muscleGroup).join(', ');
    return [
      '${s.mainMuscle}: ${names(primary)}',
      if (secondary.isNotEmpty) '${s.alsoWorks}: ${names(secondary)}',
    ].join(' · ');
  }

  Future<void> _editMuscles(String id) async {
    final profile = ProfileScope.of(context);
    await editExerciseMuscles(context, id, name: _name(id));
    try {
      final shown = await profile.call<Map<String, Object?>>('exercise show', {
        'exerciseId': id,
      });
      if (mounted) {
        setState(
          () => _muscles[id] =
              (shown['exercise']! as Map)['muscles'] as Map<String, Object?>?,
        );
      }
    } on BodyTmiException {
      // Not saved.
    }
  }

  String _optionsSummary(S s) {
    final parts = [
      if (extra['categories'] case final Map c)
        for (final k in c.keys) prettyId('$k'),
      if (at(extra, ['timing', 'tempo']) != null) s.tempoLabel,
      if (extra['effectiveMass'] != null) s.bodyweightLoad,
      if (extra['convention'] != null) s.weightEntered,
    ];
    return parts.isEmpty ? s.moreOptionsNote : parts.join(' · ');
  }

  Set<String> get _metrics => switch (kind) {
    TargetKind.repsWeight => {'reps', massKey},
    TargetKind.reps => {'reps'},
    TargetKind.time => {'duration'},
    TargetKind.timeWeight => {'duration', massKey},
    TargetKind.other => widget.existing!.targets.keys.toSet(),
  };

  // A double progression is only a range, of reps or of time: it fits
  // those with a weight to raise.
  List<MapEntry<String, Map<String, Object?>>> get _presets => [
    for (final e in widget.data.presets.entries)
      if (switch (at(e.value, ['preset', 'ruleType'])) {
        // A plain range is typed on the exercise, not picked by name.
        'double' =>
          !_plainRange(e.key) &&
              kind ==
                  (at(e.value, ['preset', 'rule', 'lower', 'unit']) == 'rep'
                      ? TargetKind.repsWeight
                      : TargetKind.timeWeight),
        // A threshold rule needs a step from the exercise, which this
        // sheet gives for reps with a weight; one already chosen stays.
        'threshold' =>
          (kind == TargetKind.repsWeight ||
                  widget.existing?.preset?.id == e.key ||
                  at(e.value, ['preset', 'rule', 'increments']) != null) &&
              ruleMetrics(at(e.value, ['preset', 'rule']))
                  .every(_metrics.contains),
        _ => ruleMetrics(
          at(e.value, ['preset', 'rule']),
        ).every(_metrics.contains),
      })
        e,
  ];

  bool _saving = false;

  /// The range typed for [from]–[to] as (low, high), high null when only
  /// one number was given; null (with [problem] set) when it is not valid.
  (int, int?)? _range(
    TextEditingController from,
    TextEditingController to,
    String missing,
    String badRange,
  ) {
    final lo = int.tryParse(from.text.trim());
    if (lo == null || lo < 1) {
      setState(() => problem = missing);
      return null;
    }
    final text = to.text.trim();
    if (text.isEmpty) return (lo, null);
    final hi = int.tryParse(text);
    if (hi == null || hi <= lo) {
      setState(() => problem = badRange);
      return null;
    }
    return (lo, hi);
  }

  /// The saved double progression with exactly this range, made now when
  /// there is none: ranges are typed on the exercise, never picked by name.
  Future<Map<String, Object?>> _rangeRule(
    S s,
    int lo,
    int hi,
    int? secondsMore,
  ) async {
    final unit = secondsMore == null ? 'rep' : 's';
    bool same(Object? q, int n) =>
        q is Map &&
        q['unit'] == unit &&
        double.tryParse('${q['value']}') == n.toDouble();
    for (final e in widget.data.presets.entries) {
      final rule = at(e.value, ['preset', 'rule']);
      if (_plainRange(e.key) &&
          rule is Map &&
          same(rule['lower'], lo) &&
          same(rule['upper'], hi) &&
          (secondsMore == null
              ? rule['step'] == null
              : same(rule['step'], secondsMore))) {
        return e.value;
      }
    }
    final title = secondsMore == null
        ? s.rangeName('$lo', '$hi')
        : (secondsMore == 0 ? s.fixedTimeName : s.timeRangeName)('$lo', '$hi');
    final row = await ProfileScope.of(context)
        .write<Map<String, Object?>>('preset publish', {
          'preset': {
            'id': freshId(
              title,
              widget.data.presets.keys.toSet(),
              fallback: 'progression',
            ),
            'name': title,
            'ruleType': 'double',
            'rule': {
              'lower': {'value': '$lo', 'unit': unit},
              'upper': {'value': '$hi', 'unit': unit},
              if (secondsMore != null)
                'step': {'value': '$secondsMore', 'unit': unit},
            },
          },
          'expectedRevision': 0,
        });
    widget.data.presets['${at(row, ['preset', 'id'])}'] = row;
    return row;
  }

  Future<void> _done() async {
    if (_saving) return;
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    if (exercise == null) {
      setState(() => problem = s.chooseExercise);
      return;
    }
    String? decimal(TextEditingController c) =>
        parseDecimal(locale, c.text.trim());
    final existing = widget.existing;
    final targets = <String, QuantityJson>{
      // Metrics the editor does not show stay as they are.
      for (final e in (existing?.targets ?? const {}).entries)
        if (!const {'reps', 'mass', 'load', 'duration'}.contains(e.key))
          e.key: e.value,
    };
    // Where a range progresses, the target already reached inside it stays.
    String start(String metric, int lo, int? hi) {
      final now = double.tryParse('${existing?.targets[metric]?['value']}');
      return rangeProgress && hi != null && now != null && now > lo && now <= hi
          ? '${existing!.targets[metric]!['value']}'
          : '$lo';
    }

    (int, int?)? repRange, timeRange;
    if (_metrics.contains('reps')) {
      repRange = _range(reps, repsTo, s.enterReps, s.enterRepRange);
      if (repRange == null) return;
      targets['reps'] = {
        'value': start('reps', repRange.$1, repRange.$2),
        'unit': 'rep',
      };
    }
    if (_metrics.contains(massKey)) {
      final v = decimal(weight);
      if (v == null) {
        setState(() => problem = s.enterWeightTarget);
        return;
      }
      targets[massKey] = {'value': v, 'unit': unit};
    }
    if (_metrics.contains('duration')) {
      timeRange = _range(
        duration,
        durationTo,
        s.enterDurationSeconds,
        s.enterTimeRange,
      );
      if (timeRange == null) return;
      targets['duration'] = {
        'value': start('duration', timeRange.$1, timeRange.$2),
        'unit': 's',
      };
    }
    if (kind == TargetKind.other) {
      targets.addAll(widget.existing!.targets);
    }
    final count = int.tryParse(sets.text.trim());
    final pause = rest.text.trim().isEmpty ? 0 : int.tryParse(rest.text.trim());
    if (widget.work != null) {
      if (count == null || count < 1 || count > 50) {
        setState(() => problem = s.enterSets);
        return;
      }
      if (pause == null || pause < 0 || pause > 3600) {
        setState(() => problem = s.enterRestSeconds);
        return;
      }
    }
    // Back-off sets, when the sheet shows them.
    final backHere = _backoffHere;
    var backCount = 0;
    String? backFactor;
    (int, int?)? backRange;
    int? backPause;
    if (backHere && _backoffAsked) {
      final n = int.tryParse(backSets.text.trim());
      if (n == null || n < 1 || n > 20) {
        setState(() => problem = s.enterBackoffSets);
        return;
      }
      final p = double.tryParse(decimal(backPercent) ?? '');
      if (p == null || p <= 0 || p > 200) {
        setState(() => problem = s.enterBackoffPercent);
        return;
      }
      backRange = _range(backReps, backRepsTo, s.enterReps, s.enterRepRange);
      if (backRange == null) return;
      if (backRest.text.trim().isNotEmpty) {
        backPause = int.tryParse(backRest.text.trim());
        if (backPause == null || backPause < 0 || backPause > 3600) {
          setState(() => problem = s.enterRestSeconds);
          return;
        }
      }
      backCount = n;
      backFactor = (p / 100)
          .toStringAsFixed(4)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    }
    final sameSlot = existing != null && existing.exercise == exercise;
    Map<String, Object?>? row = preset == null
        ? null
        : widget.data.presets[preset];
    if (rangeProgress) {
      final range = kind == TargetKind.timeWeight ? timeRange! : repRange!;
      if (range.$2 == null) {
        setState(
          () => problem = kind == TargetKind.timeWeight
              ? s.enterTimeRange
              : s.enterRepRange,
        );
        return;
      }
      int? added;
      if (kind == TargetKind.timeWeight) {
        added = int.tryParse(more.text.trim());
        if (added == null || added < 0 || added > range.$2! - range.$1) {
          setState(() => problem = s.enterTimeStep);
          return;
        }
      }
      setState(() => _saving = true);
      try {
        row = await _rangeRule(s, range.$1, range.$2!, added);
      } on BodyTmiException catch (e) {
        if (mounted) {
          setState(() {
            _saving = false;
            problem = e.message;
          });
        }
        return;
      }
      if (!mounted) return;
      _saving = false;
    }
    final chosen = row == null ? null : '${at(row, ['preset', 'id'])}';
    final progress = <String, Object?>{};
    if (row != null && _double) {
      final by = decimal(step);
      if (by == null || (double.tryParse(by) ?? 0) <= 0) {
        setState(() => problem = s.enterWeightStep);
        return;
      }
      progress.addAll({
        // Metrics the workout names stay as long as they are targets.
        for (final key in [if (_ruleType == 'double') 'objective', 'lever'])
          if (existing?.progress[key] case final String metric
              when targets.containsKey(metric))
            key: metric,
        'step': {'value': by, 'unit': unit},
        if (equipment != null && equipmentStep) 'equipmentStep': true,
        if (equipment != null && equipmentMaximum) 'equipmentMaximum': true,
        if (_ownDeload) 'deload': ?deload,
      });
    } else if (row != null && _ruleType == 'ordinal') {
      if (_ladderDeload && deload != null) progress['deload'] = deload;
    } else if (row != null && existing?.preset?.id == chosen) {
      // Steps this sheet does not edit (other levers) stay as they are.
      progress.addAll(existing!.progress);
    }
    final pinned = row == null
        ? null
        : (existing?.preset?.id == chosen
              ? existing!.preset
              : (id: chosen!, revision: row['revision']! as int));
    // What the sheet says about the work sets, for their group.
    final rangeNote = !rangeProgress && repRange?.$2 != null ? repRange : null;
    final effort = rpe;
    final backEffort = backRpe;
    final backUnit = unit;
    void applyBackoff(List<SetGroup> groups, SetGroup g) {
      if (!backHere) return;
      var b = widget.backoff;
      if (backCount == 0) {
        if (b != null && groups.remove(b)) {
          // What followed the back-off sets now follows the work sets.
          g
            ..restAfter = b.restAfter
            ..restAfterMax = b.restAfterMax
            ..restAfterManual = b.restAfterManual
            ..restAfterHard = b.restAfterHard
            ..restAfterFailed = b.restAfterFailed;
        }
        return;
      }
      if (b == null) {
        b = SetGroup(
          id: '',
          effortId: '',
          role: 'backoff',
          restAfter: g.restAfter,
          restAfterMax: g.restAfterMax,
          restAfterManual: g.restAfterManual,
          restAfterHard: g.restAfterHard,
          restAfterFailed: g.restAfterFailed,
        );
        groups.insert(groups.indexOf(g) + 1, b);
        g
          ..restAfter = pause!
          ..restAfterMax = null
          ..restAfterManual = false
          ..restAfterHard = null
          ..restAfterFailed = null;
      }
      b
        ..count = backCount
        ..restBetween = backPause ?? pause!
        ..rpe = backEffort;
      if (backCount > 1) b.bare = false;
      b.targets
        ..remove(massKey)
        ..['reps'] = {'value': '${backRange!.$1}', 'unit': 'rep'};
      b.relative[massKey] = {
        'of': 'firstWork',
        'factor': backFactor,
        'roundTo':
            at(b.relative, [massKey, 'roundTo']) ??
            {'value': backUnit == 'lb' ? '5' : '2.5', 'unit': backUnit},
      };
      if (backRange.$2 case final top?) {
        b.objectives['reps'] = {
          'mode': 'range',
          'minimum': {'value': '${backRange.$1}', 'unit': 'rep'},
          'maximum': {'value': '$top', 'unit': 'rep'},
          'upperMeaning': 'desiredCeiling',
        };
      } else {
        b.objectives.remove('reps');
      }
    }

    void applySets(List<SetGroup> groups, SetGroup g) {
      // The rest before the next group of sets follows unless it was set
      // apart from the rest between these sets.
      if (g.restAfter > 0 &&
          !g.restAfterManual &&
          (g.count == 1 || g.restAfter == g.restBetween)) {
        g.restAfter = pause!;
      }
      g
        ..count = count!
        ..restBetween = pause!
        ..rpe = effort;
      if (count > 1) g.bare = false;
      if (rangeNote != null) {
        g.objectives['reps'] = {
          'mode': 'range',
          'minimum': {'value': '${rangeNote.$1}', 'unit': 'rep'},
          'maximum': {'value': '${rangeNote.$2}', 'unit': 'rep'},
          'upperMeaning': 'progressionThreshold',
        };
        g.targets.remove('reps');
      } else if ((g.objectives['reps'] as Map?)?['mode'] == 'range') {
        g.objectives.remove('reps');
      }
      applyBackoff(groups, g);
    }

    final draft =
        (existing?.copy() ??
              ExerciseDraft(slotId: '', exercise: '', implementation: ''))
          ..slotId = sameSlot
              ? existing.slotId
              : freshId(exercise!, widget.takenIds, fallback: 'exercise')
          ..exercise = exercise!
          ..implementation = implementation ?? 'standard'
          ..equipment = equipment
          ..targets = targets
          ..preset = pinned
          ..progress = progress
          ..prefill = [
            if (prefill && targets.containsKey(massKey)) massKey,
            for (final p in otherPrefill)
              if (targets.containsKey(p)) p,
          ]
          ..extra = {...extra};
    final timing = draft.extra['timing'];
    // Timing on a target metric needs that target; an open-ended clock
    // (tempo on rep sets) must not be one.
    if (timing is Map &&
        timing['openEnded'] != true &&
        !targets.containsKey(timing['metric'])) {
      draft.extra.remove('timing');
    }
    if (timing is Map &&
        timing['openEnded'] == true &&
        targets.containsKey(timing['metric'])) {
      draft.extra.remove('timing');
    }
    final text = note.text.trim();
    if (text.isEmpty) {
      draft.extra.remove('setupNote');
    } else {
      draft.extra['setupNote'] = text;
    }
    if (targets.containsKey('duration')) {
      final seconds = prep.text.trim().isEmpty
          ? 0
          : int.tryParse(prep.text.trim());
      if (seconds == null || seconds < 0 || seconds > 600) {
        setState(() => problem = s.enterRestSeconds);
        return;
      }
      final existing = draft.extra['timing'] as Map?;
      if (existing != null) {
        draft.extra['timing'] = {
          ...existing.cast<String, Object?>(),
          'preparationMilliseconds': seconds * 1000,
        };
      } else if (seconds > 0) {
        draft.extra['timing'] = {
          'metric': 'duration',
          'preparationMilliseconds': seconds * 1000,
        };
      }
      // Working through a range of time: the clock counts on past the
      // target until the set is ended, so a longer hold is what is logged.
      final ranged =
          row != null && _ruleType == 'double' && kind == TargetKind.timeWeight;
      final now = (draft.extra['timing'] as Map?)?.cast<String, Object?>();
      if (ranged) {
        draft.extra['timing'] = {
          'metric': 'duration',
          ...?now,
          'overrun': 'continue',
        }..remove('confirmOnTarget');
      } else if (now != null && now['overrun'] == 'continue') {
        now.remove('overrun');
        if (now.keys.every((k) => k == 'metric') ||
            (now.length == 2 && now['preparationMilliseconds'] == 0)) {
          draft.extra.remove('timing');
        } else {
          draft.extra['timing'] = now;
        }
      }
    }
    Navigator.pop(
      context,
      _ExerciseResult(
        draft,
        customName,
        widget.work == null ? null : applySets,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = widget.data;
    final impls = exercise == null ? const [] : d.implementationsOf(exercise!);
    final presets = _presets;
    if (preset != null && !presets.any((p) => p.key == preset)) preset = null;
    if (!_rangeAllowed) rangeProgress = false;
    return EntrySheet(
      title: widget.existing == null ? s.addExercise : s.editExercise,
      tall: true,
      action: s.done,
      onAction: _done,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.exercise),
          subtitle: Text(exercise == null ? s.tapToChoose : _name(exercise!)),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickExercise,
        ),
        if (_libraryId case final id?)
          ExerciseInfo(key: ValueKey(id), datasetId: id)
        else if (exercise case final id?)
          ListTile(
            key: const ValueKey('exercise-muscles'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.musclesTitle),
            subtitle: Text(_musclesSummary(s, id)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editMuscles(id),
          ),
        if (impls.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              key: ValueKey('impl/$exercise'),
              initialValue: impls.any((e) => e.key == implementation)
                  ? implementation
                  : impls.first.key,
              decoration: InputDecoration(
                labelText: s.implementation,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final e in impls)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(localName(context, e.value)),
                  ),
              ],
              onChanged: (v) => setState(() => implementation = v),
            ),
          ),
        if (kind != TargetKind.other)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SegmentedButton<TargetKind>(
              segments: [
                ButtonSegment(
                  value: TargetKind.repsWeight,
                  label: Text(s.repsAndWeight),
                ),
                ButtonSegment(value: TargetKind.reps, label: Text(s.repsOnly)),
                ButtonSegment(value: TargetKind.time, label: Text(s.timed)),
              ],
              selected: {
                kind == TargetKind.timeWeight ? TargetKind.time : kind,
              },
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => kind = v.single),
            ),
          ),
        if (kind == TargetKind.time || kind == TargetKind.timeWeight)
          SwitchListTile(
            key: const ValueKey('with-weight'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.timedWithWeight),
            subtitle: Text(s.timedWithWeightNote),
            value: kind == TargetKind.timeWeight,
            onChanged: (v) => setState(
              () => kind = v ? TargetKind.timeWeight : TargetKind.time,
            ),
          ),
        if (widget.work != null) ...[
          SectionLabel(s.setsHeading),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(
                  key: const ValueKey('sets'),
                  controller: sets,
                  label: s.setsField,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CountField(
                  key: const ValueKey('rest'),
                  controller: rest,
                  label: s.restSecondsField,
                ),
              ),
            ],
          ),
        ],
        if (_metrics.contains('reps'))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(
                  key: const ValueKey('reps'),
                  controller: reps,
                  label: s.metric('reps'),
                ),
              ),
              if (widget.work != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(
                    key: const ValueKey('reps-to'),
                    controller: repsTo,
                    label: s.upToOptional,
                    helper: s.repRangeHelp,
                  ),
                ),
              ],
            ],
          ),
        if (_metrics.contains('duration'))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(
                  key: const ValueKey('duration'),
                  controller: duration,
                  label: s.durationSeconds,
                ),
              ),
              if (kind == TargetKind.timeWeight) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(
                    key: const ValueKey('duration-to'),
                    controller: durationTo,
                    label: s.upToOptional,
                    helper: s.timeRangeHelp,
                  ),
                ),
              ],
            ],
          ),
        if (_metrics.contains(massKey))
          Row(
            children: [
              Expanded(
                child: DecimalField(
                  controller: weight,
                  label: s.metric('mass'),
                  suffix: unit,
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'kg', label: Text('kg')),
                    ButtonSegment(value: 'lb', label: Text('lb')),
                  ],
                  selected: {unit},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() => unit = v.single),
                ),
              ),
            ],
          ),
        if (widget.work != null)
          EffortTargetField(
            key: ValueKey('effort/$rpe'),
            value: rpe,
            onChanged: (v) => setState(() => rpe = v),
          ),
        if (_backoffHere) ...[
          const SizedBox(height: 4),
          SectionLabel(s.backoffSets),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(
                  key: const ValueKey('backoff-sets'),
                  controller: backSets,
                  label: s.howMany,
                  helper: _backoffAsked ? null : s.backoffSetsHelp,
                ),
              ),
              if (_backoffAsked) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: DecimalField(
                    key: const ValueKey('backoff-percent'),
                    controller: backPercent,
                    label: s.backoffPercent,
                    suffix: '%',
                  ),
                ),
              ],
            ],
          ),
          if (_backoffAsked) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CountField(
                    key: const ValueKey('backoff-reps'),
                    controller: backReps,
                    label: s.metric('reps'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(
                    key: const ValueKey('backoff-reps-to'),
                    controller: backRepsTo,
                    label: s.upToOptional,
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: CountField(
                    key: const ValueKey('backoff-rest'),
                    controller: backRest,
                    label: s.restSecondsField,
                    helper: s.backoffRestHelp,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: EffortTargetField(
                    key: ValueKey('backoff-effort/$backRpe'),
                    value: backRpe,
                    plain: true,
                    onChanged: (v) => setState(() => backRpe = v),
                  ),
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 4),
        SectionLabel(s.progression),
        const SizedBox(height: 8),
        KeyedSubtree(
          key: const ValueKey('progression-choice'),
          child: DropdownButtonFormField<String?>(
            isExpanded: true,
            key: ValueKey('preset/$kind${rangeProgress ? '/range' : ''}'),
            initialValue: rangeProgress ? _byRange : preset,
            decoration: InputDecoration(
              labelText: s.progression,
              helperText: rangeProgress
                  ? (kind == TargetKind.timeWeight
                        ? s.byTimeRangeHelp
                        : s.byRepRangeHelp)
                  : null,
              helperMaxLines: 4,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text(s.noProgression)),
              if (_rangeAllowed)
                DropdownMenuItem(value: _byRange, child: Text(s.byRange)),
              for (final p in presets)
                DropdownMenuItem(
                  value: p.key,
                  child: Text('${at(p.value, ['preset', 'name']) ?? p.key}'),
                ),
            ],
            onChanged: (v) {
              setState(() {
                _choseProgression = true;
                rangeProgress = v == _byRange;
                preset = rangeProgress ? null : v;
              });
              _loadSteps();
            },
          ),
        ),
        if (rangeProgress && kind == TargetKind.timeWeight) ...[
          const SizedBox(height: 10),
          CountField(
            key: const ValueKey('range-step'),
            controller: more,
            label: s.secondsMore,
            helper: s.secondsMoreHelp,
          ),
        ],
        if (_double) ...[
          const SizedBox(height: 10),
          DecimalField(
            key: const ValueKey('progression-step'),
            controller: step,
            label: s.weightStep,
            suffix: unit,
          ),
          if (equipment != null) ...[
            DropdownButtonFormField<bool>(
              isExpanded: true,
              key: const ValueKey('step-by'),
              initialValue: equipmentStep,
              decoration: InputDecoration(
                labelText: s.stepBy,
                helperText: equipmentStep ? s.stepEquipmentHelp : null,
                helperMaxLines: 4,
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(value: false, child: Text(s.stepFixed)),
                DropdownMenuItem(value: true, child: Text(s.stepEquipment)),
              ],
              onChanged: (v) => setState(() => equipmentStep = v ?? false),
            ),
            for (final i in _steps)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Muted(
                  s.equipmentSteps(
                    i.name,
                    Fmt.of(context).quantity(i.smallest, digits: 3),
                    Fmt.of(context).quantity(i.highest, digits: 3),
                  ),
                ),
              ),
            for (final warning in _notLoadable(s, Fmt.of(context)))
              ProblemText(warning),
            CheckboxListTile(
              key: const ValueKey('equipment-maximum'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(s.equipmentMaximum),
              subtitle: Text(s.equipmentMaximumHelp),
              value: equipmentMaximum,
              onChanged: (v) => setState(() => equipmentMaximum = v ?? false),
            ),
          ],
        ],
        if (_deloadHere) const SizedBox(height: 10),
        if (_deloadHere)
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: ValueKey('deload/$deload'),
            initialValue: deload,
            decoration: InputDecoration(
              labelText: s.deloadField,
              helperText: _ruleType == 'ordinal' ? s.ladderDeloadHelp : null,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text(s.noDeload)),
              for (final d in {
                ...widget.data.deloads,
                // One archived since stays shown while it is the choice.
                if (deload != null && !widget.data.deloads.containsKey(deload))
                  deload!: <String, Object?>{'id': deload},
              }.entries)
                DropdownMenuItem(
                  value: d.key,
                  child: Text(
                    '${d.value['name'] ?? (d.value['after'] == null ? prettyId(d.key) : s.deloadName('${d.value['after']}', '${d.value['percent']}'))}',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => deload = v),
          ),
        if (_deloadHere)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('new-deload'),
              onPressed: () async {
                final saved = await newDeload(
                  context,
                  taken: widget.data.deloads.keys.toSet(),
                );
                if (saved == null) return;
                setState(() {
                  widget.data.deloads['${saved['id']}'] = saved;
                  deload = '${saved['id']}';
                });
              },
              icon: const Icon(Icons.add),
              label: Text(s.newDeloadEllipsis),
            ),
          ),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const ValueKey('details'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: Text(s.exerciseDetails),
            subtitle: Text(s.exerciseDetailsNote),
            children: [
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: equipment,
                  decoration: InputDecoration(
                    labelText: s.equipment,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(value: null, child: Text(s.noEquipment)),
                    for (final e in d.equipment.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(localName(context, e.value)),
                      ),
                    if (equipment != null &&
                        !d.equipment.containsKey(equipment))
                      DropdownMenuItem(
                        value: equipment,
                        child: Text(prettyId(equipment!)),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() => equipment = v);
                    _loadSteps();
                  },
                ),
              ),
              if (_metrics.contains(massKey))
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.startFromLastWeight),
                  subtitle: Text(s.startFromLastWeightNote),
                  value: prefill,
                  onChanged: (v) => setState(() => prefill = v),
                ),
              if (_metrics.contains('duration'))
                CountField(
                  controller: prep,
                  label: s.prepSeconds,
                  helper: s.prepSecondsHelp,
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: s.setupNoteField,
                    helperText: s.setupNoteHelp,
                    helperMaxLines: 3,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.tune),
                title: Text(s.moreOptionsTitle),
                subtitle: Text(_optionsSummary(s)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final r = await showModalBottomSheet<_SlotOptions>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => _SlotOptionsSheet(
                      extra: extra,
                      metrics: _metrics,
                      massKey: massKey,
                      prefill: otherPrefill,
                    ),
                  );
                  if (r != null) {
                    setState(() {
                      extra = r.extra;
                      otherPrefill = r.prefill;
                    });
                  }
                },
              ),
            ],
          ),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Picks a catalog exercise, or names a new one. Returns (id, new name).
/// What the exercise picker chose: a catalog exercise (with a display name
/// and implementation when it was just copied from the library), or a new
/// custom one ([customName], published when the workout is saved).
typedef _Picked = ({
  String id,
  String? customName,
  String? displayName,
  String? implementation,
  String? libraryId,
});

final class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker({required this.data, required this.custom});
  final _EditorData data;
  final Map<String, String> custom;

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

/// A typed name with its first letter as a capital.
String _titled(String typed) {
  final name = typed.trim();
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}

final class _ExercisePickerState extends State<_ExercisePicker> {
  final query = TextEditingController();

  /// The library's muscle groups (id, name), and the one chosen.
  List<(String, String)> groups = [];
  String? group;
  List<Map<String, Object?>> library = [];

  /// The query the library results answer, to tell "no match" from "still
  /// searching".
  String searched = '';
  bool adopting = false;
  int _search = 0;

  /// Your exercises archived (folded away) or deleted while picking.
  Set<String> archived = {};
  final removed = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (groups.isNotEmpty) return;
    final profile = ProfileScope.of(context);
    () async {
      try {
        final ids = await profile.call<List<Object?>>('exercise archived');
        if (mounted) setState(() => archived = {for (final x in ids) '$x'});
      } on BodyTmiException {
        // Without the list, nothing is folded away.
      }
      try {
        final info = await profile.pure<Map<String, Object?>>(
          'exercise dataset-info',
          {'dataset': await exerciseDataset()},
        );
        if (!mounted) return;
        setState(
          () => groups = [
            for (final g in (info['groups'] as List?) ?? const [])
              if (((g as Map)['exercises'] as int? ?? 0) > 0)
                ('${g['id']}', '${g['name']}'),
          ],
        );
      } on Object {
        // Without the library, the picker still offers your exercises.
      }
    }();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  String _fold(String t) => t.toLowerCase().trim();

  /// Searches the library for the query (or lists the chosen group).
  Future<void> _searchLibrary() async {
    final q = query.text.trim();
    final n = ++_search;
    if (q.isEmpty && group == null) {
      setState(() => library = []);
      return;
    }
    try {
      final r = await ProfileScope.of(context)
          .pure<Map<String, Object?>>('exercise dataset-search', {
            'dataset': await exerciseDataset(),
            'query': q,
            'group': ?group,
            'limit': q.isEmpty ? 1000 : 60,
          });
      if (!mounted || n != _search) return;
      setState(() {
        searched = q;
        library = [
          for (final x in (r['results'] as List?) ?? const [])
            (x as Map).cast<String, Object?>(),
        ];
      });
    } on Object {
      if (mounted) setState(() => library = []);
    }
  }

  /// Catalog exercises already copied from the library, by library ID.
  Map<String, String> get _adopted => {
    for (final e in widget.data.exercises.entries)
      if (at(e.value, ['source', 'dataset']) == 'openexercisedb')
        '${at(e.value, ['source', 'id'])}': e.key,
  };

  Future<void> _pickLibrary(Map<String, Object?> item) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = '${item['name']}';
    final had = _adopted['${item['id']}'];
    if (had != null) {
      navigator.pop<_Picked>((
        id: had,
        customName: null,
        displayName: name,
        implementation: item['primaryEquipment'] as String?,
        libraryId: '${item['id']}',
      ));
      return;
    }
    setState(() => adopting = true);
    try {
      final r = await ProfileScope.of(context).write<Map<String, Object?>>(
        'exercise adopt',
        {'dataset': await exerciseDataset(), 'id': item['id']},
      );
      navigator.pop<_Picked>((
        id: '${at(r, ['exercise', 'id'])}',
        customName: null,
        displayName: '${at(r, ['exercise', 'name']) ?? name}',
        implementation: r['implementation'] as String?,
        libraryId: '${item['id']}',
      ));
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => adopting = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final q = _fold(query.text);
    final all = <String, String>{
      for (final e in widget.data.exercises.entries)
        e.key: localName(context, e.value),
      ...widget.custom,
    };
    final shown = [
      for (final e in all.entries)
        if (!archived.contains(e.key) && !removed.contains(e.key))
          if (q.isEmpty ||
              _fold(e.value).contains(q) ||
              ((widget.data.exercises[e.key]?['labels'] as Map?)?.values.any(
                    (l) => ((l as Map)['aliases'] as List? ?? const []).any(
                      (a) => _fold('$a').contains(q),
                    ),
                  ) ??
                  false))
            e,
    ]..sort((a, b) => _fold(a.value).compareTo(_fold(b.value)));
    final folded = [
      for (final e in all.entries)
        if (archived.contains(e.key) && !removed.contains(e.key)) e,
    ]..sort((a, b) => _fold(a.value).compareTo(_fold(b.value)));
    Widget? menu(String id, String name, {required bool isArchived}) =>
        widget.data.exercises.containsKey(id)
        ? CatalogRecordMenu(
            kind: 'exercise',
            id: id,
            name: name,
            archived: isArchived,
            onChanged: (action) => setState(() {
              if (action == 'delete') removed.add(id);
              if (action == 'archive') archived = {...archived, id};
              if (action == 'restore') {
                archived = {...archived}..remove(id);
              }
            }),
          )
        : null;
    final exact = all.values.any((n) => _fold(n) == q);
    final adopted = _adopted;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: query,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.searchExercises,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                setState(() {});
                _searchLibrary();
              },
            ),
            if (adopting) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                children: [
                  if (q.isNotEmpty && !exact)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text(s.newExerciseNamed(_titled(query.text))),
                      onTap: () {
                        final name = _titled(query.text);
                        final taken = {...all.keys};
                        Navigator.pop<_Picked>(context, (
                          id: freshId(name, taken, fallback: 'exercise'),
                          customName: name,
                          displayName: null,
                          implementation: null,
                          libraryId: null,
                        ));
                      },
                    ),
                  if (shown.isNotEmpty && group == null) ...[
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.yourExercises.toUpperCase(),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    for (final e in shown)
                      ListTile(
                        title: Text(e.value),
                        trailing: menu(e.key, e.value, isArchived: false),
                        onTap: () => Navigator.pop<_Picked>(context, (
                          id: e.key,
                          customName: widget.custom[e.key],
                          displayName: null,
                          implementation: null,
                          libraryId: null,
                        )),
                      ),
                  ],
                  if (folded.isNotEmpty && q.isEmpty && group == null)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(s.archivedItems(folded.length)),
                      children: [
                        for (final e in folded)
                          ListTile(
                            title: Text(e.value),
                            trailing: menu(e.key, e.value, isArchived: true),
                          ),
                      ],
                    ),
                  if (groups.isNotEmpty) ...[
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.exerciseLibrary.toUpperCase(),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      subtitle: Text(s.exerciseLibraryNote),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (id, name) in groups)
                          // While a name is typed the results come first:
                          // only a chosen group's chip stays.
                          if (query.text.trim().isEmpty || id == group)
                            ChoiceChip(
                              label: Text(name),
                              selected: group == id,
                              onSelected: (on) {
                                setState(() => group = on ? id : null);
                                _searchLibrary();
                              },
                            ),
                      ],
                    ),
                    if (library.isEmpty &&
                        searched == query.text.trim() &&
                        searched.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Muted(s.noLibraryMatches),
                      ),
                    for (final item in library)
                      ListTile(
                        title: Text('${item['name']}'),
                        subtitle: Text(
                          [
                            if (item['primaryEquipment'] case final String q)
                              prettyId(q),
                            for (final g
                                in (item['groups'] as List?) ?? const [])
                              groups
                                      .where((x) => x.$1 == g)
                                      .map((x) => x.$2)
                                      .firstOrNull ??
                                  '$g',
                          ].join(' · '),
                        ),
                        trailing: adopted.containsKey('${item['id']}')
                            ? const Icon(Icons.check, size: 18)
                            : null,
                        onTap: adopting ? null : () => _pickLibrary(item),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- rests

/// A rest: seconds (0 = none), the upper end of a range, or until ready.
typedef RestValue = ({
  int seconds,
  int? max,
  bool manual,
  int? hard,
  int? failed,
});

const RestValue noRest = (
  seconds: 0,
  max: null,
  manual: false,
  hard: null,
  failed: null,
);

/// "Warm-ups · 55 % × 4, 70 % × 3" and the like for a generated ramp.
String rampLine(Fmt f, Map<String, Object?> ramp, int rest) {
  final s = f.s;
  final scheme = (ramp['scheme'] as Map).cast<String, Object?>();
  String mass(Object? q) =>
      '${f.number((q as Map)['value'], digits: 3)} ${q['unit']}';
  final drop = scheme['repsDrop'] == null
      ? ''
      : ' (${s.repsDropShort(scheme['repsDrop']! as int)})';
  final what = switch (scheme['mode']) {
    'percent' => [
      for (final step in scheme['steps']! as List)
        '${f.number((step as Map)['percent'], digits: 3)} % × ${step['reps']}',
    ].join(', '),
    'increment' => s.rampIncrement(
      mass(scheme['start']),
      mass(scheme['step']),
      '${scheme['reps']}$drop',
    ),
    _ => s.rampCount(
      scheme['sets']! as int,
      mass(scheme['start']),
      '${scheme['reps']}$drop',
    ),
  };
  return [
    '${s.warmupsGenerated} · $what',
    if (rest > 0) s.restLower(restText(s, rest)),
  ].join(' · ');
}

/// "2 min", "2–3 min", "90 s–2 min" or "until ready", with the lengths
/// after a hard or failed set: "2 min (hard 3 min · failed 4 min)".
String restLabel(
  S s,
  int seconds,
  int? max, [
  bool manual = false,
  int? hard,
  int? failed,
]) {
  if (manual) return s.untilReady;
  final String base;
  if (max == null || max <= seconds) {
    base = restText(s, seconds);
  } else if (seconds % 60 == 0 && max % 60 == 0) {
    base = s.minutesRange(seconds ~/ 60, max ~/ 60);
  } else {
    base = '${restText(s, seconds)}–${restText(s, max)}';
  }
  final more = [
    if (hard != null) s.hardRest(restText(s, hard)),
    if (failed != null) s.failedRest(restText(s, failed)),
  ];
  return more.isEmpty ? base : '$base (${more.join(' · ')})';
}

/// Rest input: seconds and an optional "up to" for a range, and optionally
/// "until ready" (no clock).
final class _RestInput {
  _RestInput(RestValue v)
    : seconds = TextEditingController(
        text: v.seconds > 0 ? '${v.seconds}' : '',
      ),
      max = TextEditingController(text: v.max == null ? '' : '${v.max}'),
      hard = TextEditingController(text: v.hard == null ? '' : '${v.hard}'),
      failed = TextEditingController(
        text: v.failed == null ? '' : '${v.failed}',
      ),
      manual = v.manual,
      outcomes = v.hard != null || v.failed != null;
  final TextEditingController seconds, max, hard, failed;
  bool manual;

  /// The fields for longer rests after a hard or failed set are shown.
  bool outcomes;

  void dispose() {
    seconds.dispose();
    max.dispose();
    hard.dispose();
    failed.dispose();
  }

  /// The value, or null when the fields don't make a rest.
  RestValue? read() {
    if (manual) {
      return (seconds: 0, max: null, manual: true, hard: null, failed: null);
    }
    final a = seconds.text.trim(), b = max.text.trim();
    final low = a.isEmpty ? 0 : int.tryParse(a);
    final high = b.isEmpty ? null : int.tryParse(b);
    if (low == null || low < 0 || (b.isNotEmpty && high == null)) return null;
    if (high != null && (low == 0 || high <= low)) return null;
    int? optional(TextEditingController c) {
      final text = c.text.trim();
      return text.isEmpty || !outcomes ? null : int.tryParse(text) ?? -1;
    }

    final h = optional(hard), f = optional(failed);
    if ((h ?? 1) < 1 || (f ?? 1) < 1) return null;
    if ((h != null || f != null) && low == 0) return null;
    return (seconds: low, max: high, manual: false, hard: h, failed: f);
  }

  Widget fields(
    BuildContext context,
    String label, {
    bool allowManual = false,
    bool allowOutcomes = true,
    required VoidCallback changed,
  }) {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (allowManual)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.restUntilReady),
            subtitle: Text(s.restUntilReadyNote),
            value: manual,
            onChanged: (v) {
              manual = v;
              changed();
            },
          ),
        if (!manual) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(controller: seconds, label: label),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: CountField(
                  controller: max,
                  label: s.restUpTo,
                  helper: s.restUpToHelp,
                ),
              ),
            ],
          ),
          if (allowOutcomes)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.restByOutcome),
              subtitle: Text(s.restByOutcomeNote),
              value: outcomes,
              onChanged: (v) {
                outcomes = v;
                changed();
              },
            ),
          if (outcomes && allowOutcomes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CountField(controller: hard, label: s.afterHardSet),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(
                    controller: failed,
                    label: s.afterFailedSet,
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- set groups

final class _GroupResult {
  _GroupResult({
    required this.role,
    required this.count,
    required this.restBetween,
    required this.restAfter,
    required this.targets,
    required this.objectives,
    required this.eachSide,
    required this.rpe,
    this.ramp,
  }) : delete = false;
  _GroupResult.deleted()
    : role = '',
      count = 0,
      restBetween = noRest,
      restAfter = noRest,
      targets = const {},
      objectives = const {},
      eachSide = false,
      rpe = null,
      ramp = null,
      delete = true;
  final String role;
  final int count;
  final RestValue restBetween, restAfter;
  final Map<String, QuantityJson> targets;
  final Map<String, Object?> objectives;
  final bool eachSide;
  final String? rpe;
  final Map<String, Object?>? ramp;
  final bool delete;
}

/// How a group of warm-ups is given: fixed sets, or generated from the
/// first work set (percentages, start + step, start + number of sets).
enum _WarmupMode { fixed, percent, increment, count }

/// How the reps of a group are given.
enum _RepsMode { target, range, max }

final class _GroupSheet extends StatefulWidget {
  const _GroupSheet({
    required this.exercise,
    required this.group,
    required this.isNew,
    required this.canDelete,
    required this.hasNext,
  });
  final ExerciseDraft exercise;
  final SetGroup group;
  final bool isNew;
  final bool canDelete;
  final bool hasNext;

  @override
  State<_GroupSheet> createState() => _GroupSheetState();
}

final class _GroupSheetState extends State<_GroupSheet> {
  late String role = widget.group.role;
  late final count = TextEditingController(text: '${widget.group.count}');
  late final rest = _RestInput((
    seconds: widget.group.restBetween,
    max: widget.group.restBetweenMax,
    manual: false,
    hard: widget.group.restBetweenHard,
    failed: widget.group.restBetweenFailed,
  ));
  late final restAfter = _RestInput((
    seconds: widget.group.restAfter,
    max: widget.group.restAfterMax,
    manual: widget.group.restAfterManual,
    hard: widget.group.restAfterHard,
    failed: widget.group.restAfterFailed,
  ));
  late bool eachSide = widget.group.eachSide;
  late String? rpe = widget.group.rpe;

  // Generated warm-ups.
  late final Map<String, Object?>? _scheme =
      (widget.group.ramp?['scheme'] as Map?)?.cast<String, Object?>();
  late _WarmupMode warmup = switch (_scheme?['mode']) {
    'percent' => _WarmupMode.percent,
    'increment' => _WarmupMode.increment,
    'count' => _WarmupMode.count,
    _ => _WarmupMode.fixed,
  };

  /// The exercise's weight unit, when it has one weight and one rep target
  /// (what generated warm-ups need).
  late final String? _massUnit = () {
    final mass = [
      for (final q in widget.exercise.targets.values)
        if (const {'kg', 'lb', 'g'}.contains(q['unit'])) '${q['unit']}',
    ];
    final reps = widget.exercise.targets.values.where(
      (q) => q['unit'] == 'rep',
    );
    return mass.length == 1 && reps.length == 1 ? mass.single : null;
  }();
  bool get _ramp => role == 'warmup' && warmup != _WarmupMode.fixed;
  late final rampStart = TextEditingController();
  late final rampStep = TextEditingController();
  late final rampSets = TextEditingController(text: '${_scheme?['sets'] ?? 4}');
  late final rampReps = TextEditingController(text: '${_scheme?['reps'] ?? 5}');
  late final rampDrop = TextEditingController(
    text: _scheme?['repsDrop'] == null ? '' : '${_scheme!['repsDrop']}',
  );
  late final roundTo = TextEditingController();
  late final List<(TextEditingController, TextEditingController)> percents = [
    for (final step
        in (_scheme?['steps'] as List?) ??
            // Ribeiro et al. 2020 (IJERPH 17:6882): 6 reps at 40 % and 6
            // at 80 % of the training load beat lighter warm-ups.
            const [
              {'reps': 6, 'percent': '40'},
              {'reps': 6, 'percent': '80'},
            ])
      (
        TextEditingController(text: '${(step as Map)['reps']}'),
        TextEditingController(text: '${step['percent']}'),
      ),
  ];

  late _RepsMode reps = switch ((widget.group.objectives['reps']
      as Map?)?['mode']) {
    'range' => _RepsMode.range,
    'maxEffort' => _RepsMode.max,
    _ => _RepsMode.target,
  };
  final repsLow = TextEditingController();
  final repsHigh = TextEditingController();

  /// One override field per target the exercise has (empty = its target).
  late final overrides = {
    for (final m in widget.exercise.targets.keys) m: TextEditingController(),
  };
  String? problem;
  bool _filled = false;

  bool get _hasReps =>
      widget.exercise.targets.containsKey('reps') ||
      widget.group.objectives.containsKey('reps');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final f = Fmt.of(context);
    for (final e in overrides.entries) {
      final q = widget.group.targets[e.key];
      if (q != null) e.value.text = f.number(q['value'], digits: 3);
    }
    final unit = _massUnit ?? 'kg';
    final lb = unit == 'lb';
    String mass(Object? q, String fallback) =>
        f.number(q is Map ? q['value'] : fallback, digits: 3);
    rampStart.text = mass(_scheme?['start'], lb ? '45' : '20');
    rampStep.text = mass(_scheme?['step'], lb ? '45' : '20');
    roundTo.text = mass(widget.group.ramp?['roundTo'], lb ? '5' : '2.5');
    for (final (_, p) in percents) {
      p.text = f.number(p.text, digits: 3);
    }
    final range = widget.group.objectives['reps'] as Map?;
    if (range?['mode'] == 'range') {
      repsLow.text = f.number(at(range, ['minimum', 'value']), digits: 0);
      repsHigh.text = f.number(at(range, ['maximum', 'value']), digits: 0);
    }
  }

  @override
  void dispose() {
    for (final c in [
      count,
      repsLow,
      repsHigh,
      ...overrides.values,
      rampStart,
      rampStep,
      rampSets,
      rampReps,
      rampDrop,
      roundTo,
      for (final (a, b) in percents) ...[a, b],
    ]) {
      c.dispose();
    }
    rest.dispose();
    restAfter.dispose();
    super.dispose();
  }

  /// The generated warm-up node fields, or null after showing a problem.
  Map<String, Object?>? _readRamp(S s, PresentationLocale locale) {
    final unit = _massUnit!;
    Map<String, Object?>? mass(TextEditingController c) {
      final v = parseDecimal(locale, c.text.trim());
      if (v == null || (double.tryParse(v) ?? -1) < 0) return null;
      return {'value': v, 'unit': unit};
    }

    int? whole(TextEditingController c, {int min = 1}) {
      final v = int.tryParse(c.text.trim());
      return v == null || v < min ? null : v;
    }

    final round = mass(roundTo);
    if (round == null || double.parse('${round['value']}') <= 0) {
      setState(() => problem = s.enterRoundTo);
      return null;
    }
    final drop = rampDrop.text.trim().isEmpty ? null : whole(rampDrop);
    if (rampDrop.text.trim().isNotEmpty && drop == null) {
      setState(() => problem = s.enterRepsDrop);
      return null;
    }
    final Map<String, Object?> scheme;
    switch (warmup) {
      case _WarmupMode.percent:
        final steps = <Map<String, Object?>>[];
        for (final (r, p) in percents) {
          final reps = whole(r);
          final pct = parseDecimal(locale, p.text.trim());
          final v = double.tryParse(pct ?? '');
          if (reps == null || v == null || v <= 0 || v >= 100) {
            setState(() => problem = s.enterWarmupPercents);
            return null;
          }
          steps.add({'reps': reps, 'percent': pct});
        }
        if (steps.isEmpty) {
          setState(() => problem = s.enterWarmupPercents);
          return null;
        }
        scheme = {'mode': 'percent', 'steps': steps};
      case _WarmupMode.increment || _WarmupMode.count:
        final start = mass(rampStart);
        final reps = whole(rampReps);
        final step = mass(rampStep);
        final sets = whole(rampSets);
        if (start == null ||
            reps == null ||
            (warmup == _WarmupMode.increment &&
                (step == null || double.parse('${step['value']}') <= 0)) ||
            (warmup == _WarmupMode.count && (sets == null || sets > 20))) {
          setState(() => problem = s.enterWarmupFields);
          return null;
        }
        scheme = warmup == _WarmupMode.increment
            ? {
                'mode': 'increment',
                'start': start,
                'step': step,
                'reps': reps,
                'repsDrop': ?drop,
              }
            : {
                'mode': 'count',
                'start': start,
                'sets': sets,
                'reps': reps,
                'repsDrop': ?drop,
              };
      case _WarmupMode.fixed:
        return null;
    }
    return {'scheme': scheme, 'roundTo': round};
  }

  void _done() {
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    if (role == 'warmup') {
      rest.outcomes = false;
      restAfter.outcomes = false;
    }
    if (_ramp) {
      final ramp = _readRamp(s, locale);
      if (ramp == null) return;
      final between = rest.read();
      final after = widget.hasNext ? restAfter.read() : noRest;
      if (between == null || after == null) {
        setState(() => problem = s.enterRestRange);
        return;
      }
      Navigator.pop(
        context,
        _GroupResult(
          role: 'warmup',
          count: 1,
          restBetween: (
            seconds: between.seconds,
            max: null,
            manual: false,
            hard: null,
            failed: null,
          ),
          restAfter: after,
          targets: const {},
          objectives: const {},
          eachSide: false,
          rpe: null,
          ramp: ramp,
        ),
      );
      return;
    }
    final n = int.tryParse(count.text.trim());
    if (n == null || n < 1 || n > 100) {
      setState(() => problem = s.enterSetCount);
      return;
    }
    final between = rest.read();
    final after = widget.hasNext ? restAfter.read() : noRest;
    if (between == null || after == null) {
      setState(() => problem = s.enterRestRange);
      return;
    }
    final targets = <String, QuantityJson>{};
    for (final e in overrides.entries) {
      if (e.key == 'reps' && reps == _RepsMode.max) continue;
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final base = widget.exercise.targets[e.key]!;
      final v = parseDecimal(locale, text);
      if (v == null) {
        setState(() => problem = s.notANumber(s.metric(e.key)));
        return;
      }
      if (v != '${base['value']}') {
        targets[e.key] = {'value': v, 'unit': base['unit']};
      }
    }
    final objectives = {...widget.group.objectives}..remove('reps');
    if (_hasReps && reps == _RepsMode.range) {
      final lo = int.tryParse(repsLow.text.trim());
      final hi = int.tryParse(repsHigh.text.trim());
      if (lo == null || hi == null || lo < 1 || hi <= lo) {
        setState(() => problem = s.enterRepRange);
        return;
      }
      objectives['reps'] = {
        'mode': 'range',
        'minimum': {'value': '$lo', 'unit': 'rep'},
        'maximum': {'value': '$hi', 'unit': 'rep'},
        'upperMeaning': 'progressionThreshold',
      };
    } else if (_hasReps && reps == _RepsMode.max) {
      objectives['reps'] = {'mode': 'maxEffort', 'unit': 'rep'};
    }
    Navigator.pop(
      context,
      _GroupResult(
        role: role,
        count: n,
        restBetween: between,
        restAfter: after,
        targets: targets,
        objectives: objectives,
        eachSide: eachSide,
        rpe: rpe,
      ),
    );
  }

  List<Widget> _rampFields(S s) {
    final unit = _massUnit!;
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 8),
        Expanded(child: b),
      ],
    );
    final drop = CountField(
      controller: rampDrop,
      label: s.repsDropPerSet,
      helper: s.repsDropHelp,
    );
    return [
      if (warmup == _WarmupMode.percent) ...[
        for (final (i, (reps, pct)) in percents.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountField(controller: reps, label: s.repsLabel),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DecimalField(
                  controller: pct,
                  label: s.percentOfWork,
                  suffix: '%',
                ),
              ),
              IconButton(
                tooltip: s.remove,
                onPressed: percents.length < 2
                    ? null
                    : () => setState(() {
                        final (a, b) = percents.removeAt(i);
                        a.dispose();
                        b.dispose();
                      }),
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: percents.length >= 20
                ? null
                : () => setState(
                    () => percents.add((
                      TextEditingController(text: '1'),
                      TextEditingController(text: '90'),
                    )),
                  ),
            icon: const Icon(Icons.add),
            label: Text(s.addWarmupSet),
          ),
        ),
      ],
      if (warmup == _WarmupMode.increment) ...[
        pair(
          DecimalField(
            controller: rampStart,
            label: s.startWeight,
            suffix: unit,
          ),
          DecimalField(controller: rampStep, label: s.rampStep, suffix: unit),
        ),
        pair(CountField(controller: rampReps, label: s.repsLabel), drop),
      ],
      if (warmup == _WarmupMode.count) ...[
        pair(
          DecimalField(
            controller: rampStart,
            label: s.startWeight,
            suffix: unit,
          ),
          CountField(controller: rampSets, label: s.numberOfSets),
        ),
        pair(CountField(controller: rampReps, label: s.repsLabel), drop),
      ],
      DecimalField(
        controller: roundTo,
        label: s.roundDownTo,
        suffix: unit,
        helper: s.roundDownToHelp,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    return EntrySheet(
      title: widget.isNew ? s.addSets : s.editSets,
      action: s.done,
      onAction: _done,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: role,
            decoration: InputDecoration(
              labelText: s.setRole,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final r in const ['warmup', 'work', 'backoff', 'drop'])
                DropdownMenuItem(
                  value: r,
                  child: Text(
                    s.role(r).isEmpty
                        ? r
                        : '${s.role(r)[0].toUpperCase()}${s.role(r).substring(1)}',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => role = v ?? 'work'),
          ),
        ),
        if (role == 'warmup' && _massUnit != null) ...[
          DropdownButtonFormField<_WarmupMode>(
            isExpanded: true,
            initialValue: warmup,
            decoration: InputDecoration(
              labelText: s.warmupType,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final m in _WarmupMode.values)
                DropdownMenuItem(value: m, child: Text(s.warmupMode(m.name))),
            ],
            onChanged: (v) => setState(() => warmup = v ?? _WarmupMode.fixed),
          ),
          if (_ramp) ...[
            const SizedBox(height: 4),
            Muted(s.warmupModeNote(warmup.name)),
          ],
          const SizedBox(height: 10),
        ],
        if (_ramp) ..._rampFields(s),
        if (!_ramp) ...[
          CountField(controller: count, label: s.numberOfSets),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.eachSideTitle),
            subtitle: Text(s.eachSideNote),
            value: eachSide,
            onChanged: (v) => setState(() => eachSide = v),
          ),
          if (_hasReps) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SegmentedButton<_RepsMode>(
                segments: [
                  ButtonSegment(
                    value: _RepsMode.target,
                    label: Text(s.repsTarget),
                  ),
                  ButtonSegment(
                    value: _RepsMode.range,
                    label: Text(s.repsRange),
                  ),
                  ButtonSegment(value: _RepsMode.max, label: Text(s.repsMax)),
                ],
                selected: {reps},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => reps = v.single),
              ),
            ),
            if (reps == _RepsMode.range)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: CountField(controller: repsLow, label: s.repsFrom),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CountField(controller: repsHigh, label: s.repsTo),
                  ),
                ],
              ),
            Muted(switch (reps) {
              _RepsMode.target => s.repsTargetNote,
              _RepsMode.range => s.repsRangeNote,
              _RepsMode.max => s.repsMaxNote,
            }),
            const SizedBox(height: 8),
          ],
          EffortTargetField(
            value: rpe,
            onChanged: (v) => setState(() => rpe = v),
          ),
        ],
        // Warm-ups are not rated, so their rests have one length.
        rest.fields(
          context,
          s.restBetweenSetsSeconds,
          allowOutcomes: role != 'warmup',
          changed: () => setState(() {}),
        ),
        if (widget.hasNext)
          restAfter.fields(
            context,
            s.restAfterTheseSeconds,
            allowManual: true,
            allowOutcomes: role != 'warmup',
            changed: () => setState(() {}),
          ),
        if (overrides.isNotEmpty && !_ramp) ...[
          Muted(s.overrideTargetsNote),
          const SizedBox(height: 8),
          for (final e in overrides.entries)
            if (!(e.key == 'reps' && reps == _RepsMode.max))
              DecimalField(
                controller: e.value,
                label: s.metric(e.key == 'load' ? 'mass' : e.key),
                suffix: '${widget.exercise.targets[e.key]!['unit']}' == 'rep'
                    ? null
                    : '${widget.exercise.targets[e.key]!['unit']}',
                helper: s.exerciseTargetIs(
                  f.number(widget.exercise.targets[e.key]!['value'], digits: 3),
                ),
              ),
        ],
        if (widget.canDelete)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.pop(context, _GroupResult.deleted()),
              icon: const Icon(Icons.delete_outline),
              label: Text(s.removeTheseSets),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

// ---------------------------------------------------------------- small sheets

final class _SupersetSheet extends StatefulWidget {
  const _SupersetSheet({required this.block});
  final BlockDraft block;

  @override
  State<_SupersetSheet> createState() => _SupersetSheetState();
}

final class _SupersetSheetState extends State<_SupersetSheet> {
  late final rounds = TextEditingController(text: '${widget.block.rounds}');
  late final rest = _RestInput((
    seconds: widget.block.restBetween,
    max: widget.block.restBetweenMax,
    manual: false,
    hard: widget.block.restBetweenHard,
    failed: widget.block.restBetweenFailed,
  ));
  String? problem;

  @override
  void dispose() {
    rounds.dispose();
    rest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void finish({required bool removeLast}) {
      final n = int.tryParse(rounds.text.trim());
      final r = rest.read();
      if (n == null || n < 1 || n > 100 || r == null) {
        setState(() => problem = s.enterRounds);
        return;
      }
      Navigator.pop(context, (n, r, removeLast));
    }

    return EntrySheet(
      title: s.superset,
      action: s.done,
      onAction: () => finish(removeLast: false),
      children: [
        Muted(s.supersetNote),
        const SizedBox(height: 8),
        CountField(controller: rounds, label: s.rounds),
        rest.fields(
          context,
          s.restBetweenRoundsSeconds,
          changed: () => setState(() {}),
        ),
        if (widget.block.exercises.length > 2)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => finish(removeLast: true),
              icon: const Icon(Icons.delete_outline),
              label: Text(s.removeLastExercise),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// The rest before the next exercise: the same as between sets (the
/// default, kept in step), or its own: none, timed (or a range) or until
/// ready. Returns the value and whether it follows.
final class _RestSheet extends StatefulWidget {
  const _RestSheet({
    required this.title,
    required this.initial,
    required this.follows,
    required this.between,
  });
  final String title;
  final RestValue initial;
  final bool follows;

  /// The rest between sets as shown, or null when there is none.
  final String? between;

  @override
  State<_RestSheet> createState() => _RestSheetState();
}

final class _RestSheetState extends State<_RestSheet> {
  late final rest = _RestInput(widget.initial);
  late bool follows = widget.follows && widget.between != null;
  String? problem;

  @override
  void dispose() {
    rest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: widget.title,
      action: s.done,
      onAction: () {
        if (follows) {
          Navigator.pop(context, (widget.initial, true));
          return;
        }
        final v = rest.read();
        if (v == null) {
          setState(() => problem = s.enterRestRange);
          return;
        }
        Navigator.pop(context, (v, false));
      },
      children: [
        if (widget.between != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.sameAsBetweenSets),
            subtitle: Text(s.sameAsBetweenSetsNote(widget.between!)),
            value: follows,
            onChanged: (v) => setState(() => follows = v),
          ),
        if (!follows) ...[
          rest.fields(
            context,
            s.seconds,
            allowManual: true,
            changed: () => setState(() {}),
          ),
          Muted(s.zeroMeansNoRest),
        ],
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Asks whether to leave an editor without saving its changes.
Future<bool> confirmDiscard(BuildContext context) async {
  final s = S.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.discardChangesTitle),
          content: Text(s.discardChangesBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.keepEditing),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.discard),
            ),
          ],
        ),
      ) ==
      true;
}
