import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'widgets.dart';
import 'workout_editor.dart' show confirmDiscard, latestRows, openWorkoutEditor;
import 'workout_model.dart' show NotEditable, freshId;
import 'program_model.dart';

/// Opens the program editor on a new program, or on [existing] (a `program
/// list` row). A program with nested groups, repeats or group overrides is
/// not opened; a dialog says why.
Future<void> openProgramEditor(
  BuildContext context, {
  Map<String, Object?>? existing,
  DateTime? clock,
}) async {
  ProgramDraft? draft;
  if (existing != null) {
    draft = _editable(existing);
    if (draft == null) {
      final s = S.of(context);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.cannotEditProgram),
          content: Text(s.cannotEditProgramBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.ok),
            ),
          ],
        ),
      );
      return;
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ProgramEditorScreen(
        draft: draft,
        revision: existing?['revision'] as int?,
        clock: clock,
      ),
    ),
  );
}

ProgramDraft? _editable(Map<String, Object?> row) {
  try {
    return decodeProgram(row['definition']! as Map<String, Object?>);
  } on NotEditable {
    return null;
  }
}

final class _ProgramData {
  _ProgramData(this.workouts, this.archived, this.programIds, this.runs);

  /// Archived workouts: not offered for new days.
  final Set<String> archived;

  /// Latest revision row of each workout, by template id.
  final Map<String, Map<String, Object?>> workouts;
  final Set<String> programIds;
  final List<Map<String, Object?>> runs;

  String workoutName(String id) =>
      '${at(workouts[id], ['definition', 'name']) ?? prettyId(id)}';
  int? latest(String id) => workouts[id]?['revision'] as int?;
}

final class ProgramEditorScreen extends StatefulWidget {
  const ProgramEditorScreen({super.key, this.draft, this.revision, this.clock});
  final ProgramDraft? draft;
  final int? revision;
  final DateTime? clock;

  @override
  State<ProgramEditorScreen> createState() => _ProgramEditorScreenState();
}

final class _ProgramEditorScreenState extends State<ProgramEditorScreen> {
  late final ProgramDraft draft =
      widget.draft ?? ProgramDraft(id: '', name: '', days: []);
  late final name = TextEditingController(text: draft.name);
  bool busy = false;

  /// The program as opened, to tell whether leaving would lose changes.
  late final String _opened = _snapshot();

  String _snapshot() {
    try {
      return jsonEncode({
        'name': name.text.trim(),
        'definition': encodeProgram(draft),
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

  Future<void> _leave() async {
    final navigator = Navigator.of(context);
    if (_snapshot() == _opened || await confirmDiscard(context)) {
      navigator.pop();
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  static Future<_ProgramData> _load(ProfileClient p) async => _ProgramData(
    latestRows(await p.call<List<Object?>>('store list'), 'definition'),
    {
      for (final a in await p.call<List<Object?>>('store archived'))
        '${(a! as Map)['templateId']}',
    },
    latestRows(
      await p.call<List<Object?>>('program list'),
      'definition',
    ).keys.toSet(),
    [
      for (final r in await p.call<List<Object?>>('run list'))
        r! as Map<String, Object?>,
    ],
  );

  bool _outdated(_ProgramData d, DayDraft day) =>
      (d.latest(day.templateId) ?? 0) > day.revision;

  /// Edits the day's workout; the day then does what was saved.
  Future<void> _editWorkout(_ProgramData d, DayDraft day) async {
    final saved = await openWorkoutEditor(
      context,
      existing: d.workouts[day.templateId],
    );
    if (saved == null || !mounted) return;
    setState(() => day.revision = saved.revision);
  }

  Future<void> _newWorkoutDay() async {
    final saved = await openWorkoutEditor(context);
    if (saved == null || !mounted) return;
    setState(
      () => draft.days.add(
        DayDraft(id: '', templateId: saved.id, revision: saved.revision),
      ),
    );
  }

  Future<void> _editDay(_ProgramData d, int? index) async {
    final day = index == null ? null : draft.days[index];
    final r = await showModalBottomSheet<DayDraft>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DaySheet(data: d, day: day),
    );
    if (r == null) return;
    setState(() {
      if (day == null) {
        draft.days.add(r);
      } else {
        day
          ..label = r.label
          ..templateId = r.templateId
          ..revision = r.revision;
      }
    });
  }

  Future<void> _save(_ProgramData d) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (name.text.trim().isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(s.programNeedsName)));
      return;
    }
    if (draft.days.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(s.programNeedsDay)));
      return;
    }
    draft.name = name.text.trim();
    if (draft.id.isEmpty) {
      draft.id = freshId(draft.name, d.programIds, fallback: 'program');
    }
    final profile = ProfileScope.of(context);
    setState(() => busy = true);
    try {
      final r = await profile.write<Map<String, Object?>>('program publish', {
        'definition': encodeProgram(draft),
        'expectedRevision': widget.revision ?? 0,
      });
      final revision = r['revision']! as int;
      final runs = [
        for (final run in d.runs)
          if (at(run, ['program', 'definition', 'id']) == draft.id &&
              {'active', 'paused'}.contains(run['status']) &&
              ((at(run, ['program', 'revision']) as int?) ?? 0) < revision)
            run,
      ];
      if (runs.isNotEmpty && mounted) {
        final upgrade = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(s.updateRunsTitle),
            content: Text(s.updateRunsBody(runs.length, revision)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(s.notNow),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.updateRuns),
              ),
            ],
          ),
        );
        if (upgrade == true) {
          final failed = <String>[];
          final now = widget.clock ?? DateTime.now();
          for (final run in runs) {
            try {
              await profile.write('run upgrade', {
                'runId': run['id'],
                'expectedVersion': run['contentVersion'],
                'revision': revision,
                'requestId': 'app-${now.microsecondsSinceEpoch}',
                'at': isoInstant(now),
                'confirm': true,
              });
            } on BodyTmiException catch (e) {
              failed.add(e.message);
            }
          }
          if (failed.isNotEmpty) {
            messenger.showSnackBar(
              SnackBar(content: Text(s.someRunsNotUpdated(failed.join(' ')))),
            );
          }
        }
      }
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.programSaved(revision))));
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => busy = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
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
        title: Text(widget.draft == null ? s.newProgram : s.editProgram),
      ),
      body: ProfileLoader<_ProgramData>(
        load: _load,
        builder: (context, d) {
          final outdated = draft.days.where((x) => _outdated(d, x)).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                  labelText: s.name,
                  hintText: s.programNameHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Muted(
                  widget.revision == null
                      ? s.programDaysNote
                      : s.programEditNote(widget.revision! + 1),
                ),
              ),
              if (outdated.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      for (final day in outdated) {
                        day.revision = d.latest(day.templateId)!;
                      }
                    }),
                    icon: const Icon(Icons.update),
                    label: Text(s.useLatestWorkouts(outdated.length)),
                  ),
                ),
              const SizedBox(height: 8),
              SectionCard(
                title: s.days,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (draft.days.isEmpty) EmptyNote(s.noDaysYet),
                    for (final (i, day) in draft.days.indexed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        title: Text(
                          (day.label ?? '').isNotEmpty
                              ? day.label!
                              : d.workoutName(day.templateId),
                        ),
                        subtitle: switch ([
                          // The workout, unless the day is named after it.
                          if ((day.label ?? '').isNotEmpty &&
                              day.label != d.workoutName(day.templateId))
                            d.workoutName(day.templateId),
                          if (_outdated(d, day)) s.workoutChangedSince,
                        ]) {
                          [] => null,
                          final parts => Text(parts.join(' · ')),
                        },
                        onTap: () => _editDay(d, i),
                        trailing: PopupMenuButton<String>(
                          tooltip: s.moreOptions,
                          onSelected: (v) => v == 'edit'
                              ? _editWorkout(d, day)
                              : setState(() {
                                  final days = draft.days;
                                  switch (v) {
                                    case 'up':
                                      days.insert(i - 1, days.removeAt(i));
                                    case 'down':
                                      days.insert(i + 1, days.removeAt(i));
                                    case 'delete':
                                      days.removeAt(i);
                                  }
                                }),
                          itemBuilder: (_) => [
                            if (d.workouts.containsKey(day.templateId))
                              PopupMenuItem(
                                value: 'edit',
                                child: Text(s.editWorkout),
                              ),
                            if (i > 0)
                              PopupMenuItem(value: 'up', child: Text(s.moveUp)),
                            if (i < draft.days.length - 1)
                              PopupMenuItem(
                                value: 'down',
                                child: Text(s.moveDown),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(s.remove),
                            ),
                          ],
                        ),
                      ),
                    Wrap(
                      spacing: 4,
                      children: [
                        if (d.workouts.isNotEmpty)
                          TextButton.icon(
                            onPressed: busy ? null : () => _editDay(d, null),
                            icon: const Icon(Icons.add),
                            label: Text(s.addDay),
                          ),
                        // A day can be made on the spot: the workout is
                        // written here and becomes the next day.
                        TextButton.icon(
                          key: const ValueKey('day-new-workout'),
                          onPressed: busy ? null : _newWorkoutDay,
                          icon: const Icon(Icons.fitness_center),
                          label: Text(s.dayWithNewWorkout),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: busy ? null : () => _save(d),
                child: Text(s.saveProgram),
              ),
            ],
          );
        },
      ),
    );
  }
}

final class _DaySheet extends StatefulWidget {
  const _DaySheet({required this.data, this.day});
  final _ProgramData data;
  final DayDraft? day;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

final class _DaySheetState extends State<_DaySheet> {
  late String? workout = widget.day?.templateId;
  late final label = TextEditingController(text: widget.day?.label ?? '');

  /// Keep the day's pinned (older) revision instead of the latest.
  late bool keepPinned = widget.day != null;
  String? problem;

  @override
  void dispose() {
    label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = widget.data;
    final ids =
        d.workouts.keys
            .where(
              (id) => !d.archived.contains(id) || id == widget.day?.templateId,
            )
            .toList()
          ..sort(
            (a, b) => d
                .workoutName(a)
                .toLowerCase()
                .compareTo(d.workoutName(b).toLowerCase()),
          );
    final day = widget.day;
    final latest = workout == null ? null : d.latest(workout!);
    final older =
        day != null &&
        workout == day.templateId &&
        latest != null &&
        latest > day.revision;
    return EntrySheet(
      title: day == null ? s.addDay : s.editDay,
      action: s.done,
      onAction: () {
        if (workout == null) {
          setState(() => problem = s.chooseWorkout);
          return;
        }
        final revision = day != null && workout == day.templateId && keepPinned
            ? day.revision
            : (latest ?? day!.revision);
        Navigator.pop(
          context,
          DayDraft(
            id: '',
            label: label.text.trim().isEmpty ? null : label.text.trim(),
            templateId: workout!,
            revision: revision,
          ),
        );
      },
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: workout,
            decoration: InputDecoration(
              labelText: s.workout,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final id in ids)
                DropdownMenuItem(value: id, child: Text(d.workoutName(id))),
              if (workout != null && !d.workouts.containsKey(workout))
                DropdownMenuItem(
                  value: workout,
                  child: Text(prettyId(workout!)),
                ),
            ],
            onChanged: (v) => setState(() => workout = v),
          ),
        ),
        TextField(
          controller: label,
          decoration: InputDecoration(
            labelText: s.dayLabelOptional,
            hintText: s.dayLabelHint,
            border: const OutlineInputBorder(),
          ),
        ),
        if (older)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.useLatestRevision(latest)),
            subtitle: Text(s.pinnedRevision(day.revision)),
            value: !keepPinned,
            onChanged: (v) => setState(() => keepPinned = !v),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
