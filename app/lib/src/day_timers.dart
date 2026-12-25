import 'dart:async';

import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'language.dart';
import 'meditation_audio.dart' show meditationAudio, soundFile;
import 'profile.dart';
import 'quick_entry.dart' show CountField, EntrySheet, stamp;
import 'reminders.dart';
import 'removal.dart' show backupBeforeDelete;
import 'widgets.dart';
import 'workout_editor.dart' show confirmDiscard;
import 'workout_model.dart' show freshId;

/// The wall clock day timers follow; tests replace it.
DateTime Function() dayTimerClock = DateTime.now;

/// Opens the Day timers screen.
Future<void> openDayTimers(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const DayTimersScreen()));

/// Sets the chimes of the run going now (or clears them), for app start
/// and after every change.
Future<void> syncDayTimerChimes(ProfileClient profile) async {
  final now = dayTimerClock();
  final run = await profile.call<Map<String, Object?>?>('day-timer active', {
    'at': isoInstant(now),
  });
  await chimer.replaceChimes(
    run == null ? const [] : chimesOf(run, currentStrings()),
  );
}

/// The notifications still ahead of a run: the current timer silently at
/// once, then one at every change, sounding as the ending timer asks.
List<Chime> chimesOf(Map<String, Object?> run, S s) {
  final state = run['state']! as Map<String, Object?>;
  if (state['status'] != 'running') return const [];
  final muted = state['muted'] == true;
  final rows = [
    state['current']! as Map<String, Object?>,
    ...(state['upcoming']! as List).cast<Map<String, Object?>>(),
  ];
  String clock(Object? at) => '$at'.substring(11, 16);
  DateTime time(Object? at) => DateTime.parse('$at').toLocal();
  Chime starting(int i, {required DateTime at, required String sound}) => (
    at: at,
    title: '${rows[i]['name']}',
    body: [
      s.untilTime(clock(rows[i]['endsAt'])),
      if (i + 1 < rows.length) s.thenNext('${rows[i + 1]['name']}'),
    ].join(' · '),
    sound: sound,
    until: time(rows[i]['endsAt']),
  );
  String sound(int i) => muted ? 'none' : '${rows[i]['chime']}';
  return [
    starting(0, at: time(state['at']), sound: 'none'),
    for (var i = 1; i < rows.length; i++)
      starting(i, at: time(rows[i]['startsAt']), sound: sound(i - 1)),
    (
      at: time(state['endsAt']),
      title: s.dayTimerFinished('${run['name']}'),
      body: '',
      sound: sound(rows.length - 1),
      until: null,
    ),
  ];
}

/// `1 h 30 min`, `45 min` or `20 s`.
String timerLength(int seconds) {
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60, s = seconds % 60;
  return [if (h > 0) '$h h', if (m > 0) '$m min', if (s > 0) '$s s'].join(' ');
}

/// `9:05`, or `1:09:05` past an hour.
String _countdown(int seconds) {
  String two(int v) => v.toString().padLeft(2, '0');
  final h = seconds ~/ 3600;
  return '${h > 0 ? '$h:${two(seconds % 3600 ~/ 60)}' : seconds ~/ 60}'
      ':${two(seconds % 60)}';
}

/// The owner's sit/stand day, as an example to change.
Map<String, Object?> exampleWorkDay(S s) {
  Map<String, Object?> timer(String name, int minutes) => {
    'type': 'timer',
    'name': name,
    'seconds': minutes * 60,
  };
  Map<String, Object?> half(String name) => {
    'type': 'circuit',
    'name': name,
    'untilSeconds': 4 * 3600,
    'items': [timer(s.timerSit, 45), timer(s.timerStand, 15)],
  };
  return {
    'type': 'circuit',
    'rounds': 1,
    'items': [
      half(s.timerMorning),
      timer(s.timerLunch, 60),
      half(s.timerAfternoon),
    ],
  };
}

/// The run going now: what it is, how long is left and what comes next,
/// with everything that can be done to it. Shows nothing without a run.
final class DayTimerCard extends StatefulWidget {
  const DayTimerCard({super.key, this.compact = false});

  /// On Today: opens the screen instead of listing what is ahead.
  final bool compact;

  @override
  State<DayTimerCard> createState() => _DayTimerCardState();
}

final class _DayTimerCardState extends State<DayTimerCard> {
  Map<String, Object?>? run;
  Timer? _tick;
  bool _busy = false, _all = false;
  int _loads = 0;

  Map<String, Object?> get _state => run!['state']! as Map<String, Object?>;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _show(Map<String, Object?>? next) {
    final going =
        next != null &&
        const {'running', 'paused'}.contains((next['state']! as Map)['status']);
    setState(() => run = going ? next : null);
    _tick?.cancel();
    _tick = going
        ? Timer.periodic(const Duration(seconds: 1), (_) => _onTick())
        : null;
  }

  Future<void> _load() async {
    final load = ++_loads;
    final Map<String, Object?>? next;
    try {
      next = await ProfileScope.of(context).call<Map<String, Object?>?>(
        'day-timer active',
        {'at': isoInstant(dayTimerClock())},
      );
    } on BodyTmiException {
      return; // Closed or locked meanwhile: keep what is shown.
    }
    if (mounted && load == _loads) _show(next);
  }

  void _onTick() {
    if (_state['status'] == 'running' && _left <= 0) {
      _load();
    } else {
      setState(() {});
    }
  }

  Map<String, Object?> get _current =>
      _state['current']! as Map<String, Object?>;

  int get _left => _state['status'] == 'paused'
      ? _current['remainingSeconds']! as int
      : (DateTime.parse('${_current['endsAt']}')
                    .difference(dayTimerClock())
                    .inMilliseconds /
                1000)
            .ceil();

  Future<void> _act(String action, [Map<String, Object?>? more]) async {
    if (_busy) return;
    _busy = true;
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await profile.write<Object?>('day-timer act', {
        'id': run!['id'],
        'expectedVersion': run!['version'],
        'at': isoInstant(dayTimerClock()),
        'action': action,
        if (action == 'skip' || action == 'postpone')
          'expectedIndex': _current['index'],
        ...?more,
      });
      await syncDayTimerChimes(profile);
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      _busy = false;
      if (mounted) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (run == null) return const SizedBox.shrink();
    final f = Fmt.of(context);
    final s = f.s;
    final paused = _state['status'] == 'paused';
    final muted = _state['muted'] == true;
    final upcoming = (_state['upcoming']! as List).cast<Map<String, Object?>>();
    // The outermost circuit is the whole day: Stop ends that.
    final circuits = (_state['circuits']! as List).cast<Map<String, Object?>>();
    return SectionCard(
      title: '${run!['name']}',
      onOpen: widget.compact ? () => openDayTimers(context) : null,
      trailing: paused
          ? Pill(s.pausedLabel, warn: true)
          : muted
          ? Pill(s.mutedLabel)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_current['name']}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _countdown(_left < 0 ? 0 : _left),
                key: const ValueKey('day-timer-left'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Muted(
            [
              if (!paused) s.untilTime(f.clock(_current['endsAt'])),
              if (upcoming.isNotEmpty) s.thenNext('${upcoming.first['name']}'),
            ].join(' · '),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: () => _act(paused ? 'resume' : 'pause'),
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                label: Text(paused ? s.resume : s.pause),
              ),
              OutlinedButton(
                onPressed: () => _act('skip', {'level': 0}),
                child: Text(s.skipTimer),
              ),
              OutlinedButton(
                onPressed: () => _act('postpone', {'seconds': 300}),
                child: Text(s.postponeFive),
              ),
              if (!widget.compact) ...[
                for (final c in circuits.take(circuits.length - 1))
                  OutlinedButton(
                    key: ValueKey('skip-level-${c['level']}'),
                    onPressed: () => _act('skip', {'level': c['level']}),
                    child: Text(
                      c['name'] == null
                          ? s.skipCircuit
                          : s.skipRestOf('${c['name']}'),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _act(muted ? 'unmute' : 'mute'),
                  icon: Icon(
                    muted ? Icons.notifications : Icons.notifications_off,
                    size: 18,
                  ),
                  label: Text(muted ? s.unmute : s.mute),
                ),
                OutlinedButton.icon(
                  onPressed: () => _act('stop'),
                  icon: const Icon(Icons.stop, size: 18),
                  label: Text(s.stop),
                ),
              ],
            ],
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 12),
            if (paused) Muted(s.pausedTimesNote),
            for (final r in _all ? upcoming : upcoming.take(6)) TimerRow(r),
            if (!_all && upcoming.length > 6)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _all = true),
                  child: Text(s.showAllCount(upcoming.length)),
                ),
              ),
            Muted(s.dayEndsAt(f.clock(_state['endsAt']))),
          ],
        ],
      ),
    );
  }
}

/// One timer of a run or preview: its times, name and how it ends early.
final class TimerRow extends StatelessWidget {
  const TimerRow(this.row, {super.key});
  final Map<String, Object?> row;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 104,
            child: Text(
              '${f.clock(row['startsAt'])}–${f.clock(row['endsAt'])}',
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(child: Text('${row['name']}')),
          if (row['ending'] == 'cut') Muted(f.s.cutShort),
        ],
      ),
    );
  }
}

/// Day timers: the one running, your own, and earlier days.
final class DayTimersScreen extends StatelessWidget {
  const DayTimersScreen({super.key});

  Future<(List<Map<String, Object?>>, List<Map<String, Object?>>)> _load(
    ProfileClient p,
  ) async => (
    (await p.call<List<Object?>>('day-timer list'))
        .cast<Map<String, Object?>>(),
    (await p.call<List<Object?>>('day-timer runs'))
        .cast<Map<String, Object?>>(),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.dayTimers)),
      body: ProfileLoader<(List<Map<String, Object?>>, List<Map<String, Object?>>)>(
        load: _load,
        builder: (context, data) {
          final f = Fmt.of(context);
          final (timers, runs) = data;
          final shown = [
            for (final t in timers)
              if (t['archived'] != true) t,
          ];
          final archived = [
            for (final t in timers)
              if (t['archived'] == true) t,
          ];
          final names = {
            for (final t in timers)
              at(t, ['timer', 'id']): '${at(t, ['timer', 'name'])}',
          };
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              const DayTimerCard(key: ValueKey('day-timer-run')),
              for (final t in shown) _TimerCard(t),
              SectionCard(
                title: s.addDayTimer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Muted(s.dayTimersNote),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => _open(
                        context,
                        name: s.workDay,
                        plan: exampleWorkDay(s),
                      ),
                      child: Text(s.startFromWorkDay),
                    ),
                    TextButton(
                      onPressed: () => _open(
                        context,
                        name: '',
                        plan: {
                          'type': 'circuit',
                          'rounds': 1,
                          'items': <Object?>[],
                        },
                      ),
                      child: Text(s.startEmpty),
                    ),
                  ],
                ),
              ),
              if (runs.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.startedDays(runs.length)),
                  children: [
                    for (final r in runs.reversed.take(60))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          names[at(r, ['timer', 'id'])] ??
                              '${at(r, ['timer', 'id'])}',
                        ),
                        subtitle: Text(
                          '${f.shortDate('${r['startedAt']}'.substring(0, 10))}'
                          ' · ${f.clock(r['startedAt'])}',
                        ),
                        trailing: IconButton(
                          tooltip: s.delete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteRun(context, r),
                        ),
                      ),
                  ],
                ),
              if (archived.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.archivedItems(archived.length)),
                  children: [
                    for (final t in archived)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${at(t, ['timer', 'name'])}'),
                        trailing: _TimerMenu(t),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  static Future<void> _deleteRun(
    BuildContext context,
    Map<String, Object?> run,
  ) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    if (!await confirmDeleteForGood(
      context,
      title: s.deleteStartedDay,
      body: s.deleteStartedDayBody,
    )) {
      return;
    }
    if (!context.mounted) return;
    if (await _write(context, 'day-timer delete-run', {
      'id': run['id'],
      'expectedVersion': run['version'],
      'confirm': true,
    })) {
      await syncDayTimerChimes(profile);
    }
  }
}

Future<bool> _write(
  BuildContext context,
  String command,
  Map<String, Object?> fields,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ProfileScope.of(context).write<Object?>(command, fields);
    return true;
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

Future<void> _open(
  BuildContext context, {
  String? id,
  int revision = 0,
  required String name,
  required Map<String, Object?> plan,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        DayTimerEditor(id: id, revision: revision, name: name, plan: plan),
  ),
);

final class _TimerMenu extends StatelessWidget {
  const _TimerMenu(this.revision);
  final Map<String, Object?> revision;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final id = at(revision, ['timer', 'id']);
    final archived = revision['archived'] == true;
    return PopupMenuButton<String>(
      tooltip: s.moreOptions,
      onSelected: (v) async {
        if (v == 'archive') {
          await _write(context, 'day-timer ${archived ? 'un' : ''}archive', {
            'timerId': id,
            if (!archived) 'at': isoInstant(DateTime.now()),
          });
          return;
        }
        final runs = revision['runs']! as int;
        final title = s.deleteItemTitle('${at(revision, ['timer', 'name'])}');
        final profile = ProfileScope.of(context);
        if (runs == 0) {
          if (!await confirmDeleteForGood(
            context,
            title: title,
            body: s.unusedRecordBody,
          )) {
            return;
          }
        } else {
          final choice = await askArchiveOrDelete(
            context,
            title: title,
            body: s.dayTimerHasRuns(runs),
            deleteLabel: s.deleteWithRuns,
            canArchive: !archived,
          );
          if (choice == null || !context.mounted) return;
          if (choice == ArchiveOrDelete.archive) {
            await _write(context, 'day-timer archive', {
              'timerId': id,
              'at': isoInstant(DateTime.now()),
            });
            return;
          }
          await backupBeforeDelete(profile);
        }
        if (!context.mounted) return;
        if (await _write(context, 'day-timer delete', {
          'timerId': id,
          'withHistory': runs > 0,
          'confirm': true,
        })) {
          await syncDayTimerChimes(profile);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'archive',
          child: Text(archived ? s.restoreWorkout : s.archiveWorkout),
        ),
        PopupMenuItem(value: 'delete', child: Text(s.deleteWorkout)),
      ],
    );
  }
}

/// `45 min Sit, 15 min Stand (until 4 h)`: a plan in one line.
String planSummary(S s, Map<String, Object?> node, {bool outer = true}) {
  if (node['type'] == 'timer') {
    return '${node['name']} ${timerLength(node['seconds']! as int)}';
  }
  final inside = [
    for (final i in node['items']! as List)
      planSummary(s, i as Map<String, Object?>, outer: false),
  ].join(', ');
  final rounds = node['rounds'] as int?;
  if (rounds == 1) return inside;
  final how = rounds != null
      ? s.timesRounds(rounds)
      : s.forLength(timerLength(node['untilSeconds']! as int));
  return outer ? '$inside $how' : '($inside) $how';
}

final class _TimerCard extends StatelessWidget {
  const _TimerCard(this.revision);
  final Map<String, Object?> revision;

  Future<void> _start(BuildContext context) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final allowed = await notifier.permit();
    if (!context.mounted) return;
    final now = dayTimerClock();
    if (!await _write(context, 'day-timer start', {
      'id': 'day-${stamp(now)}',
      'timerId': at(revision, ['timer', 'id']),
      'at': isoInstant(now),
    })) {
      return;
    }
    if (allowed) {
      await syncDayTimerChimes(profile);
    } else {
      messenger.showSnackBar(SnackBar(content: Text(s.chimesNeedPermission)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final timer = revision['timer']! as Map<String, Object?>;
    void edit() => _open(
      context,
      id: '${timer['id']}',
      revision: revision['revision']! as int,
      name: '${timer['name']}',
      plan: timer['plan']! as Map<String, Object?>,
    );
    return SectionCard(
      key: ValueKey('day-timer-${timer['id']}'),
      title: '${timer['name']}',
      trailing: _TimerMenu(revision),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(planSummary(s, timer['plan']! as Map<String, Object?>)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _start(context),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(s.start),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: edit, child: Text(s.edit)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A part of the plan being edited.
final class _Part {
  _Part.timer(this.name, this.seconds, this.chime) : items = null;
  _Part.circuit(this.name, this.items, {this.rounds, this.untilSeconds})
    : seconds = 0,
      chime = 'bell';

  factory _Part.fromJson(Map<String, Object?> j) => j['type'] == 'timer'
      ? _Part.timer(
          '${j['name']}',
          j['seconds']! as int,
          '${j['chime'] ?? 'bell'}',
        )
      : _Part.circuit(
          j['name'] as String? ?? '',
          [
            for (final i in j['items']! as List)
              _Part.fromJson(i as Map<String, Object?>),
          ],
          rounds: j['rounds'] as int?,
          untilSeconds: j['untilSeconds'] as int?,
        );

  String name, chime;
  int seconds;
  final List<_Part>? items;
  int? rounds, untilSeconds;
  bool get isTimer => items == null;

  Map<String, Object?> toJson() => isTimer
      ? {'type': 'timer', 'name': name, 'seconds': seconds, 'chime': chime}
      : {
          'type': 'circuit',
          if (name.isNotEmpty) 'name': name,
          'items': [for (final i in items!) i.toJson()],
          'rounds': ?rounds,
          'untilSeconds': ?untilSeconds,
        };
}

/// Edits a day timer as an indented list of timers and circuits, with the
/// times it gives from a chosen start. Saving publishes a new revision; a
/// day already running keeps the one it started with.
final class DayTimerEditor extends StatefulWidget {
  const DayTimerEditor({
    super.key,
    this.id,
    required this.revision,
    required this.name,
    required this.plan,
  });
  final String? id;
  final int revision;
  final String name;
  final Map<String, Object?> plan;

  @override
  State<DayTimerEditor> createState() => _DayTimerEditorState();
}

final class _DayTimerEditorState extends State<DayTimerEditor> {
  late final name = TextEditingController(text: widget.name);
  late final root = _Part.fromJson(widget.plan);
  late final String _first = _snapshot;
  TimeOfDay from = const TimeOfDay(hour: 8, minute: 0);
  Map<String, Object?>? preview;
  String? problem;
  int _previews = 0;
  bool _saving = false;

  String get _snapshot => '${name.text}|${root.toJson()}';

  @override
  void initState() {
    super.initState();
    _first; // Taken before anything is edited.
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (preview == null) _refresh();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Map<String, Object?> _timer(String id, String name) => {
    'id': id,
    'name': name,
    'plan': root.toJson(),
  };

  bool _hasEmpty(_Part p) =>
      !p.isTimer && (p.items!.isEmpty || p.items!.any(_hasEmpty));

  void _changed() {
    setState(() {});
    _refresh();
  }

  Future<void> _refresh() async {
    final n = ++_previews;
    if (_hasEmpty(root)) {
      preview = null;
      problem = null;
      return;
    }
    final now = dayTimerClock();
    Map<String, Object?>? next;
    String? error;
    try {
      next = await ProfileScope.of(context)
          .pure<Map<String, Object?>>('day-timer preview', {
            'timer': _timer('preview', 'preview'),
            'at': isoInstant(
              DateTime(now.year, now.month, now.day, from.hour, from.minute),
            ),
          });
    } on BodyTmiException catch (e) {
      error = e.message;
    }
    if (mounted && n == _previews) {
      setState(() {
        preview = next;
        problem = error;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final profile = ProfileScope.of(context);
    final title = name.text.trim();
    try {
      var id = widget.id;
      if (id == null) {
        final list = await profile.call<List<Object?>>('day-timer list');
        id = freshId(title, {
          for (final t in list) '${at(t, ['timer', 'id'])}',
        }, fallback: 'day-timer');
      }
      await profile.write<Object?>('day-timer define', {
        'timer': _timer(id, title),
        'expectedRevision': widget.revision,
      });
      if (mounted) Navigator.pop(context);
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          problem = e.message;
          _saving = false;
        });
      }
    }
  }

  Future<void> _edit(_Part p, {bool isRoot = false}) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PartSheet(part: p, isRoot: isRoot),
    );
    if (ok == true) _changed();
  }

  Future<void> _add(_Part circuit, {required bool timer}) async {
    final p = timer
        ? _Part.timer('', 600, 'bell')
        : _Part.circuit('', [], rounds: 2);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PartSheet(part: p),
    );
    if (ok != true) return;
    circuit.items!.add(p);
    _changed();
  }

  List<Widget> _rows(_Part p, _Part? parent, int depth) {
    final s = S.of(context);
    final siblings = parent?.items;
    final i = siblings?.indexOf(p) ?? 0;
    void act(String v) {
      switch (v) {
        case 'up':
          siblings!
            ..removeAt(i)
            ..insert(i - 1, p);
        case 'down':
          siblings!
            ..removeAt(i)
            ..insert(i + 1, p);
        case 'duplicate':
          siblings!.insert(i + 1, _Part.fromJson(p.toJson()));
        case 'wrap':
          siblings![i] = _Part.circuit('', [p], rounds: 2);
        case 'remove':
          siblings!.removeAt(i);
      }
      _changed();
    }

    final how = p.isTimer
        ? timerLength(p.seconds)
        : p.rounds != null
        ? s.timesRounds(p.rounds!)
        : s.forLength(timerLength(p.untilSeconds!));
    return [
      Padding(
        padding: EdgeInsets.only(left: depth * 18.0),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(
            p.isTimer ? Icons.timer_outlined : Icons.repeat,
            size: 20,
          ),
          minLeadingWidth: 20,
          title: Text(
            p.name.isNotEmpty
                ? p.name
                : parent == null
                ? s.wholeDay
                : s.circuit,
            style: const TextStyle(fontSize: 16),
          ),
          subtitle: Text(
            p.isTimer && p.chime != 'bell'
                ? '$how · ${p.chime == 'none' ? s.noChime : s.soundName(p.chime)}'
                : how,
          ),
          onTap: () => _edit(p, isRoot: parent == null),
          trailing: parent == null
              ? null
              : PopupMenuButton<String>(
                  tooltip: s.moreOptions,
                  onSelected: act,
                  itemBuilder: (_) => [
                    if (i > 0)
                      PopupMenuItem(value: 'up', child: Text(s.moveUp)),
                    if (i < siblings!.length - 1)
                      PopupMenuItem(value: 'down', child: Text(s.moveDown)),
                    PopupMenuItem(value: 'duplicate', child: Text(s.duplicate)),
                    PopupMenuItem(value: 'wrap', child: Text(s.putInCircuit)),
                    PopupMenuItem(value: 'remove', child: Text(s.remove)),
                  ],
                ),
        ),
      ),
      if (!p.isTimer) ...[
        for (final x in p.items!) ..._rows(x, p, depth + 1),
        Padding(
          padding: EdgeInsets.only(left: (depth + 1) * 18.0),
          child: Wrap(
            children: [
              TextButton.icon(
                key: ValueKey('add-timer-$depth-$i'),
                onPressed: () => _add(p, timer: true),
                icon: const Icon(Icons.add, size: 18),
                label: Text(s.timerLabel),
              ),
              TextButton.icon(
                key: ValueKey('add-circuit-$depth-$i'),
                onPressed: () => _add(p, timer: false),
                icon: const Icon(Icons.add, size: 18),
                label: Text(s.circuit),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final rows = preview == null
        ? const <Map<String, Object?>>[]
        : [
            preview!['current']! as Map<String, Object?>,
            ...(preview!['upcoming']! as List).cast<Map<String, Object?>>(),
          ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        final navigator = Navigator.of(context);
        if (_snapshot == _first || await confirmDiscard(context)) {
          navigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.dayTimer),
          actions: [
            TextButton(
              key: const ValueKey('save-day-timer'),
              onPressed: _saving || preview == null || name.text.trim().isEmpty
                  ? null
                  : _save,
              child: Text(s.save),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextField(
              key: const ValueKey('day-timer-name'),
              controller: name,
              maxLength: 100,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.name,
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _rows(root, null, 0),
              ),
            ),
            SectionCard(
              title: s.preview,
              trailing: TextButton(
                onPressed: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: from,
                  );
                  if (t == null) return;
                  from = t;
                  _changed();
                },
                child: Text(
                  s.startingAt(
                    '${from.hour.toString().padLeft(2, '0')}:'
                    '${from.minute.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (problem != null)
                    Text(
                      problem!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    )
                  else if (preview == null)
                    Muted(s.emptyCircuitNote)
                  else ...[
                    for (final r in rows.take(100)) TimerRow(r),
                    if (rows.length > 100) Muted('… (${rows.length})'),
                    const SizedBox(height: 4),
                    Muted(s.dayEndsAt(f.clock(preview!['endsAt']))),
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

/// A timer's name, length and chime, or a circuit's name and how it ends.
final class _PartSheet extends StatefulWidget {
  const _PartSheet({required this.part, this.isRoot = false});
  final _Part part;
  final bool isRoot;

  @override
  State<_PartSheet> createState() => _PartSheetState();
}

final class _PartSheetState extends State<_PartSheet> {
  late final name = TextEditingController(text: widget.part.name);
  late bool byTime = widget.part.untilSeconds != null;
  late final rounds = TextEditingController(text: '${widget.part.rounds ?? 2}');
  late final int _length = widget.part.isTimer
      ? widget.part.seconds
      : widget.part.untilSeconds ?? 3600;
  late final hours = TextEditingController(text: _text(_length ~/ 3600));
  late final minutes = TextEditingController(text: _text(_length % 3600 ~/ 60));
  late final seconds = TextEditingController(text: _text(_length % 60));
  late String chime = widget.part.chime;

  static String _text(int v) => v == 0 ? '' : '$v';

  @override
  void initState() {
    super.initState();
    for (final c in _fields) {
      c.addListener(() => setState(() {}));
    }
  }

  List<TextEditingController> get _fields => [
    name,
    rounds,
    hours,
    minutes,
    seconds,
  ];

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  int? _number(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? 0 : int.tryParse(t);
  }

  int? get _total {
    final h = _number(hours), m = _number(minutes), s = _number(seconds);
    if (h == null || m == null || s == null || h < 0 || m < 0 || s < 0) {
      return null;
    }
    final total = h * 3600 + m * 60 + s;
    return total < 1 || total > 86400 ? null : total;
  }

  bool get _valid {
    final p = widget.part;
    if (p.isTimer) return name.text.trim().isNotEmpty && _total != null;
    if (byTime) return _total != null;
    final n = int.tryParse(rounds.text.trim());
    return n != null && n >= 1 && n <= 1000;
  }

  void _done() {
    final p = widget.part..name = name.text.trim();
    if (p.isTimer) {
      p
        ..seconds = _total!
        ..chime = chime;
    } else {
      p
        ..rounds = byTime ? null : int.parse(rounds.text.trim())
        ..untilSeconds = byTime ? _total : null;
    }
    Navigator.pop(context, true);
  }

  Future<void> _preview(String id) async {
    final file = await soundFile({'builtIn': id});
    if (file != null) await meditationAudio.play('preview', file);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final timer = widget.part.isTimer;
    return EntrySheet(
      title: timer
          ? s.timerLabel
          : widget.isRoot
          ? s.wholeDay
          : s.circuit,
      action: s.done,
      onAction: _valid ? _done : null,
      children: [
        if (!widget.isRoot)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              key: const ValueKey('part-name'),
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: timer ? s.name : s.nameOptional,
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        if (!timer) ...[
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(s.endsByRounds)),
              ButtonSegment(value: true, label: Text(s.endsByTime)),
            ],
            selected: {byTime},
            onSelectionChanged: (v) => setState(() => byTime = v.single),
          ),
          const SizedBox(height: 6),
          Muted(byTime ? s.endsByTimeNote : s.endsByRoundsNote),
          const SizedBox(height: 10),
        ],
        if (!timer && !byTime)
          CountField(
            key: const ValueKey('part-rounds'),
            controller: rounds,
            label: s.roundsCount,
          )
        else
          Row(
            children: [
              for (final (key, c, label) in [
                ('hours', hours, 'h'),
                ('minutes', minutes, 'min'),
                ('seconds', seconds, 's'),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: CountField(
                      key: ValueKey('part-$key'),
                      controller: c,
                      label: label,
                    ),
                  ),
                ),
            ],
          ),
        if (timer) ...[
          Text(s.chimeAtEnd, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final id in const ['bell', 'gong', 'bowl', 'none'])
                ChoiceChip(
                  label: Text(id == 'none' ? s.none : s.soundName(id)),
                  selected: chime == id,
                  onSelected: (_) {
                    setState(() => chime = id);
                    if (id != 'none') _preview(id);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
