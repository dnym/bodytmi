import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'exercise_dataset.dart';
import 'format.dart';
import 'gyms.dart' show freeId;
import 'help.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'program_editor.dart';
import 'program_share.dart';
import 'quick_entry.dart' show ProblemText;
import 'removal.dart' show CatalogRecordMenu, backupBeforeDelete;
import 'session.dart' show parseDecimal;
import 'widgets.dart';
import 'workout_editor.dart';

/// Opens "Start a program" (from the Train tab).
Future<void> openProgramStart(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ProgramStartScreen(clock: clock)),
    );

/// The shipped starter catalog (exercises, equipment and blueprints such as
/// GZCLP); tests point it at the repository copy.
Future<Map<String, Object?>> Function() starterCatalog = () async =>
    jsonDecode(await rootBundle.loadString('assets/starter-catalog.json'))
        as Map<String, Object?>;

Map<String, Map<String, Object?>> _latest(List<Object?> rows, String key) {
  final out = <String, Map<String, Object?>>{};
  for (final r in rows) {
    final row = r! as Map<String, Object?>;
    final id = '${(row[key]! as Map)['id']}';
    if ((out[id]?['revision'] as int? ?? 0) < (row['revision']! as int)) {
      out[id] = row;
    }
  }
  return out;
}

final class _StartData {
  _StartData(
    this.programs,
    this.blueprints,
    this.gyms,
    this.runs, [
    this.archived = const [],
    this.hiddenBlueprints = const [],
  ]);
  final List<Map<String, Object?>> hiddenBlueprints; // archived blueprints
  final List<Map<String, Object?>> programs; // latest program revisions
  final List<Map<String, Object?>> archived; // archived programs
  final List<Map<String, Object?>> blueprints; // latest, with a programme
  final List<Map<String, Object?>> gyms;
  final Set<String> runs; // run ids in use
}

/// Starts a run of a published program, or fills in a blueprint (e.g.
/// GZCLP) into a new program first. Nothing is chosen for you.
final class ProgramStartScreen extends StatelessWidget {
  const ProgramStartScreen({super.key, this.clock});
  final DateTime? clock;

  static Future<_StartData> _load(ProfileClient p) async {
    final programs = _latest(
      await p.call<List<Object?>>('program list'),
      'definition',
    );
    final blueprints = _latest(
      await p.call<List<Object?>>('blueprint list'),
      'blueprint',
    );
    final archived = {
      for (final a in await p.call<List<Object?>>('program archived'))
        '${(a! as Map)['programId']}',
    };
    final sorted = programs.values.toList()
      ..sort(
        (a, b) => '${at(a, ['definition', 'name'])}'.compareTo(
          '${at(b, ['definition', 'name'])}',
        ),
      );
    bool gone(Map<String, Object?> r) =>
        archived.contains('${at(r, ['definition', 'id'])}');
    final hidden = {
      for (final id in await p.call<List<Object?>>('blueprint archived', {}))
        '$id',
    };
    bool hiddenBlueprint(Map<String, Object?> b) =>
        hidden.contains('${at(b, ['blueprint', 'id'])}');
    final withProgram = blueprints.values
        .where((b) => at(b, ['blueprint', 'program']) != null)
        .toList();
    return _StartData(
      sorted.where((r) => !gone(r)).toList(),
      withProgram.where((b) => !hiddenBlueprint(b)).toList(),
      _latest(await p.call<List<Object?>>('gym list'), 'gym').values.toList(),
      {
        for (final r in await p.call<List<Object?>>('run list'))
          '${(r! as Map)['id']}',
      },
      sorted.where(gone).toList(),
      withProgram.where(hiddenBlueprint).toList(),
    );
  }

  static String _programName(Map<String, Object?> p) =>
      '${at(p, ['definition', 'name']) ?? at(p, ['definition', 'id'])}';
  static String _programId(Map<String, Object?> p) =>
      '${at(p, ['definition', 'id'])}';

  static Future<void> _write(
    BuildContext context,
    String command,
    Map<String, Object?> request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ProfileScope.of(context).write<Object?>(command, request);
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  static Future<void> _archive(BuildContext context, Map<String, Object?> p) =>
      _write(context, 'program archive', {
        'programId': _programId(p),
        'at': isoInstant(DateTime.now()),
      });

  /// Deletes a program that was never run. One that was is archived
  /// first (offered here); once archived with no run still going it
  /// deletes with its history, after a backup of the profile.
  static Future<void> _delete(
    BuildContext context,
    Map<String, Object?> p, {
    required bool archived,
  }) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = _programName(p);
    final Map<String, Object?> usage;
    try {
      usage = await profile.call<Map<String, Object?>>('program usage', {
        'programId': _programId(p),
      });
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!context.mounted) return;
    final canDelete = usage['canDelete'] == true;
    final withHistory = !canDelete && usage['canDeleteWithHistory'] == true;
    final runs = usage['runs'] as int? ?? 0;
    final active = usage['activeRuns'] as int? ?? 0;
    final fromBlueprint = (usage['blueprintInstances'] as List?)?.isNotEmpty;
    if (withHistory) {
      if (!await confirmDeleteForGood(
            context,
            title: s.deleteProgramWithHistoryTitle(name),
            body: s.deleteProgramWithHistoryBody(
              runs,
              usage['sessions'] as int? ?? 0,
            ),
          ) ||
          !context.mounted) {
        return;
      }
      try {
        await backupBeforeDelete(profile);
        await profile.write<Object?>('program delete', {
          'programId': _programId(p),
          'confirm': true,
          'withHistory': true,
        });
      } on BodyTmiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!canDelete && fromBlueprint == true && runs == 0) {
      // Never run: the program goes with everything the blueprint
      // created for it (workouts, rules), which nothing else uses.
      final instance = '${(usage['blueprintInstances']! as List).first}';
      final Map<String, Object?> receipt;
      try {
        receipt =
            ((await profile.call<List<Object?>>('blueprint instances', {
                      'name': instance,
                    })).last!
                    as Map)
                .cast<String, Object?>();
      } on BodyTmiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
        return;
      }
      if (!context.mounted) return;
      int count(String key) => (receipt[key] as Map?)?.length ?? 0;
      if (!await confirmDeleteForGood(
        context,
        title: s.deleteWorkoutTitle(name),
        body: s.deleteBlueprintProgramBody(count('workouts'), count('presets')),
      )) {
        return;
      }
      try {
        await profile.write<Object?>('blueprint delete-instance', {
          'name': instance,
          'confirm': true,
          'withContent': true,
        });
      } on BodyTmiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    final String body;
    if (canDelete) {
      body = s.deleteUnusedProgramBody;
    } else if (fromBlueprint == true) {
      body = s.programFromBlueprint;
    } else if (!archived) {
      body = '${s.programWasRun(runs)} ${s.archiveBeforeDeleting}';
    } else {
      body = s.endRunsFirst(active);
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          canDelete ? s.deleteWorkoutTitle(name) : s.cannotDeleteWorkout(name),
        ),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(canDelete || !archived ? s.cancel : s.ok),
          ),
          if (canDelete || !archived)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(canDelete ? s.delete : s.archiveWorkout),
            ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (canDelete) {
      await _write(context, 'program delete', {
        'programId': _programId(p),
        'confirm': true,
      });
    } else {
      await _archive(context, p);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(S.of(context).startProgram),
      actions: const [HelpButton(HelpTopic.training, here: 'program')],
    ),
    body: ProfileLoader<_StartData>(
      load: _load,
      builder: (context, d) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          SectionCard(
            title: S.of(context).yourPrograms,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (d.programs.isEmpty)
                  EmptyNote(S.of(context).noProgramsYet)
                else
                  Muted(S.of(context).editPrograms),
                for (final p in d.programs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () =>
                        openProgramEditor(context, existing: p, clock: clock),
                    title: Text(
                      '${at(p, ['definition', 'name']) ?? at(p, ['definition', 'id'])}',
                    ),
                    subtitle: Text(
                      S.of(context).workoutDays(_dayCount(p['definition'])),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.tonal(
                          onPressed: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => StartRunSheet(
                              programId: '${at(p, ['definition', 'id'])}',
                              revision: p['revision']! as int,
                              name: '${at(p, ['definition', 'name']) ?? ''}',
                              gyms: d.gyms,
                              takenRuns: d.runs,
                              clock: clock,
                            ),
                          ),
                          child: Text(S.of(context).start),
                        ),
                        PopupMenuButton<String>(
                          tooltip: S.of(context).moreOptions,
                          onSelected: (v) => switch (v) {
                            'share' || 'save' => shareProgram(
                              context,
                              _programId(p),
                              _programName(p),
                              save: v == 'save',
                            ),
                            'archive' => _archive(context, p),
                            _ => _delete(context, p, archived: false),
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'share',
                              child: Text(S.of(context).shareProgram),
                            ),
                            PopupMenuItem(
                              value: 'save',
                              child: Text(S.of(context).saveProgramFile),
                            ),
                            PopupMenuItem(
                              value: 'archive',
                              child: Text(S.of(context).archiveWorkout),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(S.of(context).deleteWorkout),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => openProgramEditor(context, clock: clock),
                    icon: const Icon(Icons.add),
                    label: Text(S.of(context).newProgram),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => pickSharedProgram(context),
                    icon: const Icon(Icons.file_open_outlined),
                    label: Text(S.of(context).importSharedProgram),
                  ),
                ),
                if (d.archived.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      S.of(context).archivedPrograms(d.archived.length),
                    ),
                    children: [
                      Muted(S.of(context).archivedProgramsNote),
                      for (final p in d.archived)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_programName(p)),
                          trailing: PopupMenuButton<String>(
                            tooltip: S.of(context).moreOptions,
                            onSelected: (v) => v == 'restore'
                                ? _write(context, 'program unarchive', {
                                    'programId': _programId(p),
                                  })
                                : _delete(context, p, archived: true),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'restore',
                                child: Text(S.of(context).restoreWorkout),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(S.of(context).deleteWorkout),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const WorkoutsCard(),
          SectionCard(
            title: S.of(context).blueprints,
            child: Column(
              children: [
                // Shared programs are blueprints too; the starter
                // catalog stays on offer until it has been added.
                if (![
                  ...d.blueprints,
                  ...d.hiddenBlueprints,
                ].any((b) => at(b, ['blueprint', 'id']) == 'gzclp'))
                  _CatalogImport(),
                for (final b in d.blueprints)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${at(b, ['blueprint', 'name'])}'),
                    subtitle: Text(
                      '${at(b, ['blueprint', 'source']) ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Hide a blueprint you will not use, or delete it.
                    trailing: CatalogRecordMenu(
                      kind: 'blueprint',
                      id: '${at(b, ['blueprint', 'id'])}',
                      name: '${at(b, ['blueprint', 'name'])}',
                      archived: false,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlueprintScreen(
                          blueprint: b,
                          gyms: d.gyms,
                          takenRuns: d.runs,
                          clock: clock,
                        ),
                      ),
                    ),
                  ),
                if (d.hiddenBlueprints.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      S.of(context).archivedItems(d.hiddenBlueprints.length),
                    ),
                    children: [
                      for (final b in d.hiddenBlueprints)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${at(b, ['blueprint', 'name'])}'),
                          trailing: CatalogRecordMenu(
                            kind: 'blueprint',
                            id: '${at(b, ['blueprint', 'id'])}',
                            name: '${at(b, ['blueprint', 'name'])}',
                            archived: true,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

final class _CatalogImport extends StatefulWidget {
  @override
  State<_CatalogImport> createState() => _CatalogImportState();
}

final class _CatalogImportState extends State<_CatalogImport> {
  bool busy = false;
  String? problem;

  Future<void> _import() async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await ProfileScope.of(context).write('catalog apply', {
        'document': await starterCatalog(),
        'confirm': true,
      });
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Muted(S.of(context).starterCatalogNote),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: busy ? null : _import,
          child: Text(S.of(context).addStarterCatalog),
        ),
      ),
      if (problem != null) ProblemText(problem!),
    ],
  );
}

/// Starts a run: repeat or not, and an optional default gym.
final class StartRunSheet extends StatefulWidget {
  const StartRunSheet({
    super.key,
    required this.programId,
    required this.revision,
    required this.name,
    required this.gyms,
    required this.takenRuns,
    this.clock,
    this.popScreen = false,
  });
  final String programId;
  final int revision;
  final String name;
  final List<Map<String, Object?>> gyms;
  final Set<String> takenRuns;
  final DateTime? clock;

  /// Also closes the screen under the sheet once started.
  final bool popScreen;

  @override
  State<StartRunSheet> createState() => _StartRunSheetState();
}

final class _StartRunSheetState extends State<StartRunSheet> {
  bool loop = true;
  String? gym;
  String? problem;

  Future<void> _start() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    try {
      await ProfileScope.of(context).write('run create', {
        'id': freeId(widget.programId, widget.takenRuns, fallback: 'run'),
        'programId': widget.programId,
        'revision': widget.revision,
        'startedAt': isoInstant(widget.clock ?? DateTime.now()),
        'loop': loop,
        'gym': ?gym,
      });
      navigator.pop();
      if (widget.popScreen) navigator.pop();
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text(s.programStarted(widget.name))),
      );
    } on BodyTmiException catch (e) {
      setState(() => problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          S.of(context).startWorkout(widget.name),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(S.of(context).startOverWhenEnds),
          value: loop,
          onChanged: (v) => setState(() => loop = v),
        ),
        if (widget.gyms.isNotEmpty)
          DropdownButtonFormField<String?>(
            initialValue: gym,
            decoration: InputDecoration(labelText: S.of(context).usualGym),
            items: [
              DropdownMenuItem(value: null, child: Text(S.of(context).none)),
              for (final g in widget.gyms)
                DropdownMenuItem(
                  value: '${at(g, ['gym', 'id'])}',
                  child: Text(
                    '${at(g, ['gym', 'name']) ?? at(g, ['gym', 'id'])}',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => gym = v),
          ),
        if (problem != null) ProblemText(problem!),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _start,
            child: Text(S.of(context).start),
          ),
        ),
      ],
    ),
  );
}

/// Fills in a blueprint's open choices, publishes it as your own program
/// (workouts, progression presets and the programme), then starts it.
final class BlueprintScreen extends StatefulWidget {
  const BlueprintScreen({
    super.key,
    required this.blueprint,
    required this.gyms,
    required this.takenRuns,
    this.clock,
  });
  final Map<String, Object?> blueprint; // latest revision record
  final List<Map<String, Object?>> gyms;
  final Set<String> takenRuns;
  final DateTime? clock;

  @override
  State<BlueprintScreen> createState() => _BlueprintScreenState();
}

final class _BlueprintScreenState extends State<BlueprintScreen> {
  Map<String, Object?> get _bp =>
      widget.blueprint['blueprint']! as Map<String, Object?>;
  List<Map<String, Object?>> get _choices => [
    for (final c in (_bp['choices'] as List?) ?? const [])
      c as Map<String, Object?>,
  ];

  final text = <String, TextEditingController>{};
  final units = <String, String>{};
  final picked = <String, String>{};
  CatalogNames catalogNames = CatalogNames.empty;
  Set<String> takenNames = const {};
  String? problem;
  bool busy = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final f = Fmt.of(context);
    for (final c in _choices) {
      final id = '${c['id']}';
      final d = c['default'];
      if (c['kind'] == 'quantity' ||
          c['kind'] == 'number' ||
          c['kind'] == 'integer') {
        text[id] = TextEditingController(
          text: d is Map
              ? f.number(d['value'], digits: 3)
              : d == null
              ? ''
              : '$d',
        );
        units[id] = d is Map ? '${d['unit']}' : _units(c).first;
      } else if (d != null) {
        picked[id] = '$d';
      }
    }
    final profile = ProfileScope.of(context);
    () async {
      final names = await CatalogNames.load(profile);
      final instances = {
        for (final r in await profile.call<List<Object?>>(
          'blueprint instances',
        ))
          '${(r! as Map)['id']}',
        for (final r in await profile.call<List<Object?>>('program list'))
          '${at(r, ['definition', 'id'])}',
      };
      if (mounted) {
        setState(() {
          catalogNames = names;
          takenNames = instances;
        });
      }
    }();
  }

  @override
  void dispose() {
    for (final c in text.values) {
      c.dispose();
    }
    super.dispose();
  }

  static List<String> _units(Map<String, Object?> c) =>
      switch (c['dimension']) {
        'mass' => const ['kg', 'lb'],
        'length' => const ['cm', 'm'],
        'duration' => const ['s', 'min'],
        'count' => const ['rep'],
        _ => [
          if (at(c, ['default', 'unit']) case final String u) u else 'kg',
        ],
      };

  bool get _unsupported => _choices.any((c) => c['kind'] == 'plates');

  Future<void> _create() async {
    final locale = Fmt.of(context).locale;
    final s = S.of(context);
    final choices = <String, Object?>{};
    for (final c in _choices) {
      final id = '${c['id']}';
      final label = '${c['label'] ?? id}';
      switch (c['kind']) {
        case 'quantity' || 'number' || 'integer':
          final t = text[id]!.text.trim();
          if (t.isEmpty) {
            if (c['default'] == null) {
              setState(() => problem = s.enterField(label));
              return;
            }
            continue;
          }
          if (c['kind'] == 'integer') {
            final n = int.tryParse(t);
            if (n == null) {
              setState(() => problem = s.wholeNumber(label));
              return;
            }
            choices[id] = n;
            continue;
          }
          final v = parseDecimal(locale, t);
          if (v == null) {
            setState(() => problem = s.notANumber(label));
            return;
          }
          choices[id] = c['kind'] == 'number'
              ? v
              : <String, Object?>{'value': v, 'unit': units[id]};
        default:
          if (picked[id] case final v?) {
            choices[id] = v;
          } else if (c['default'] == null) {
            setState(() => problem = s.chooseField(label));
            return;
          }
      }
    }
    final name = freeId('${_bp['id']}', takenNames, fallback: 'program');
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final receipt = await ProfileScope.of(context)
          .write<Map<String, Object?>>('blueprint instantiate', {
            'blueprintId': _bp['id'],
            'revision': widget.blueprint['revision'],
            'name': name,
            'choices': choices,
            'expectedInstance': 0,
            // Blueprints may copy exercises from the exercise library.
            'exerciseDataset': await exerciseDataset(),
          });
      if (!mounted) return;
      setState(() => busy = false);
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => StartRunSheet(
          programId: name,
          revision: receipt['programRevision']! as int,
          name: '${_bp['name']}',
          gyms: widget.gyms,
          takenRuns: widget.takenRuns,
          clock: widget.clock,
          popScreen: true,
        ),
      );
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = e.message;
        });
      }
    }
  }

  Widget _choice(Map<String, Object?> c) {
    final id = '${c['id']}';
    final label = '${c['label'] ?? id}';
    final notes = c['notes'] as String?;
    final Widget input = switch (c['kind']) {
      'quantity' || 'number' || 'integer' => Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                key: ValueKey('choice-$id'),
                controller: text[id]!,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  hintText: c['default'] == null
                      ? S.of(context).required
                      : null,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
          if (c['kind'] == 'quantity' && _units(c).length > 1) ...[
            const SizedBox(width: 8),
            SegmentedButton<String>(
              segments: [
                for (final u in _units(c))
                  ButtonSegment(value: u, label: Text(u)),
              ],
              selected: {units[id]!},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => units[id] = s.single),
            ),
          ] else if (c['kind'] == 'quantity')
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(units[id]!),
            ),
        ],
      ),
      'plates' => Muted(S.of(context).setInCli(label)),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Wrap(
            spacing: 6,
            children: [
              for (final o in _options(c))
                ChoiceChip(
                  label: Text(catalogNames.any(context, o)),
                  selected: picked[id] == o,
                  onSelected: (_) => setState(() => picked[id] = o),
                ),
            ],
          ),
        ],
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c['kind'] case 'quantity' || 'number' || 'integer')
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(label),
            ),
          input,
          if (notes != null) Muted(notes),
        ],
      ),
    );
  }

  List<String> _options(Map<String, Object?> c) {
    final options = [for (final o in (c['options'] as List?) ?? const []) '$o'];
    if (options.isNotEmpty) return options;
    if (c['kind'] == 'gym') {
      return [
        for (final g in widget.gyms) '${at(g, ['gym', 'id'])}',
      ];
    }
    return catalogNames.ids.toList()..sort();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${_bp['name']}')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_bp['notes'] != null) Text('${_bp['notes']}'),
              if (_bp['source'] != null) ...[
                const SizedBox(height: 6),
                Muted(S.of(context).source('${_bp['source']}')),
              ],
            ],
          ),
        ),
        SectionCard(
          title: S.of(context).yourChoices,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Muted(S.of(context).choicesNote),
              for (final c in _choices) _choice(c),
            ],
          ),
        ),
        if (problem != null) ProblemText(problem!),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy || _unsupported ? null : _create,
          child: Text(S.of(context).createProgram),
        ),
        const SizedBox(height: 4),
        Muted(S.of(context).createProgramNote),
      ],
    ),
  );
}

/// How many days a program definition holds.
int _dayCount(Object? node) => switch (node) {
  Map m =>
    (m['type'] == 'day' ? 1 : 0) +
        m.values.fold<int>(0, (a, v) => a + _dayCount(v)),
  List l => l.fold<int>(0, (a, v) => a + _dayCount(v)),
  _ => 0,
};
