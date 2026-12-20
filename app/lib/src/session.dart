import 'dart:async';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'effort.dart';
import 'format.dart';
import 'gym_start.dart';
import 'l10n/strings.dart';
import 'progression_review.dart';
import 'training_max_review.dart';
import 'set_clock.dart';
import 'water.dart' show SweatRateCard;
import 'set_equipment.dart';
import 'profile.dart';
import 'theme.dart';
import 'timed_blocks.dart';
import 'widgets.dart';

/// Starts the next workout of [runId] and returns the new session id.
Future<String> startRunSession(
  ProfileClient profile,
  String runId, {
  DateTime? now,
  GymChoice? gym,
}) async {
  var run = await profile.call<Map<String, Object?>>('run show', {
    'runId': runId,
  });
  if (run['currentSessionId'] case final String id) return id;
  if (gym != null && gym.makeDefault) {
    run = await profile.write<Map<String, Object?>>('run gym', {
      'runId': runId,
      'expectedVersion': run['contentVersion'],
      'gym': gym.gym,
    });
  }
  final at = now ?? DateTime.now();
  final id =
      'session-${at.year}${_two(at.month)}${_two(at.day)}-'
      '${_two(at.hour)}${_two(at.minute)}${_two(at.second)}';
  final session = await profile.write<Map<String, Object?>>('run start', {
    'runId': runId,
    'expectedVersion': run['contentVersion'],
    'id': id,
    'startedAt': isoInstant(at),
    ...?gym?.fields,
  });
  return session['id']! as String;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Logs one training session: sets per exercise in plan order, one tap for
/// "as planned", a sheet to enter or correct actuals, skip, a rest cue and
/// finish. Every change is one stored command with the session version.
final class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

final class _SessionScreenState extends State<SessionScreen>
    with WidgetsBindingObserver {
  Map<String, Object?>? session;

  /// The guided traversal of this open workout (`execution show`).
  Map<String, Object?>? execution;
  SetClock? clock;
  String? gymLabel;
  CatalogNames names = CatalogNames.empty;

  /// Stops a running window clock before finishing early.
  final windows = WindowRunnerController();
  Object? error;
  bool busy = false;
  Timer? _tick;
  int _requests = 0;

  /// Captured once: dispose must still reach the profile to pause.
  late ProfileClient profile;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    profile = ProfileScope.of(context);
    if (session == null && error == null) _reload();
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    clock?.pause();
    clock?.dispose();
    super.dispose();
  }

  /// A timed set pauses when the app is not shown; a rest keeps going, so
  /// the phone can be put away between sets.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused) &&
        clock != null &&
        clock!.plan['restOnly'] != true) {
      clock!.pause();
    }
  }

  Future<void> _reload() async {
    try {
      final s = await profile.call<Map<String, Object?>>('store show', {
        'id': widget.sessionId,
      });
      final label = await gymName(profile, s['gym']);
      Map<String, Object?>? e;
      if (s['status'] != 'finalized') e = await _execution(s);
      if (mounted) {
        setState(() {
          session = s;
          execution = e;
          gymLabel = label;
        });
        await _settle();
        _loadNames();
        _loadTops();
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// The top of the time range each exercise works through (milliseconds
  /// by slot), for a cue when a hold reaches it.
  Map<String, int> _tops = const {};

  Future<void> _loadTops() async {
    final found = <String, int>{};
    final reps = <String, int>{};
    for (final slot in (definition['slots'] as List?) ?? const []) {
      final pin = at(slot, ['progression', 'preset']);
      if (pin is! Map) continue;
      try {
        final row = await profile.call<Map<String, Object?>>('preset show', {
          'presetId': pin['id'],
          'revision': pin['revision'],
        });
        if (at(row, ['preset', 'ruleType']) != 'double') continue;
        if (at(row, ['preset', 'rule', 'upper', 'unit']) == 'rep') {
          final top = int.tryParse(
            '${at(row, ['preset', 'rule', 'upper', 'value'])}',
          );
          if (top != null) reps['${(slot as Map)['id']}'] = top;
          continue;
        }
        final seconds = switch (at(row, ['preset', 'rule', 'upper', 'unit'])) {
          'ms' => 0.001,
          's' => 1,
          'min' => 60,
          'h' => 3600,
          _ => null,
        };
        final top = double.tryParse(
          '${at(row, ['preset', 'rule', 'upper', 'value'])}',
        );
        if (seconds == null || top == null) continue;
        found['${(slot as Map)['id']}'] = (top * seconds * 1000).round();
      } on BodyTmiException {
        continue; // no cue for this exercise
      }
    }
    if (mounted) {
      setState(() {
        _tops = found;
        _repTops = reps;
      });
    }
  }

  /// The top of each exercise's rep range, where a range rule moves it.
  Map<String, int> _repTops = const {};

  /// The reps a planned set may land on, lowest to highest: its own rep
  /// range, or for a work set on a range rule today's target up to the top
  /// of the range. Null when the set has one number to hit.
  (int, int)? _repRange(Map<String, Object?> set) {
    final reps = (set['objectives'] as Map?)?['reps'];
    if (reps is Map && reps['mode'] == 'range') {
      final lo = double.tryParse('${at(reps, ['minimum', 'value'])}');
      final hi = double.tryParse('${at(reps, ['maximum', 'value'])}');
      return lo == null || hi == null ? null : (lo.round(), hi.round());
    }
    if (reps != null || (set['role'] ?? 'work') != 'work') return null;
    final top = _repTops['${set['slot']}'];
    final target = double.tryParse(
      '${at(set, ['suggested', 'reps', 'value'])}',
    );
    return top == null || target == null || target >= top
        ? null
        : (target.round(), top);
  }

  /// The top of the range for the set on the clock, if it has one.
  int? get _top => _tops['${at(_current, ['set', 'slot'])}'];

  /// Display names from the catalog, after the session is on screen.
  Future<void> _loadNames() async {
    try {
      final catalog = await CatalogNames.load(profile);
      if (mounted) setState(() => names = catalog);
    } on BodyTmiException {
      return; // readable identifiers stay
    }
  }

  /// This session's traversal, started on first open.
  Future<Map<String, Object?>?> _execution(Map<String, Object?> s) async {
    for (final e in await profile.call<List<Object?>>('execution list')) {
      final row = e! as Map;
      if (row['sessionId'] == s['id']) {
        return profile.call<Map<String, Object?>>('execution show', {
          'id': row['id'],
        });
      }
    }
    try {
      return await profile.write<Map<String, Object?>>('execution start', {
        'id': 'execution-${s['id']}',
        'sessionId': s['id'],
        'at': isoInstant(DateTime.now()),
      });
    } on BodyTmiException {
      return null; // e.g. a plan the traversal does not support
    }
  }

  Map<String, Object?>? get _current =>
      execution?['current'] as Map<String, Object?>?;

  /// The effort the traversal is on, or null during a rest.
  String? get _currentEffort =>
      _current?['kind'] == 'effort' ? '${_current!['id']}' : null;

  /// One traversal step; the response is the execution view.
  Future<void> _exec(String action, Map<String, Object?> fields) async {
    final e = execution;
    if (e == null) return;
    final next = await profile.write<Map<String, Object?>>(
      'execution $action',
      {
        'id': e['id'],
        'expectedVersion': e['version'],
        'expectedSessionVersion': session!['contentVersion'],
        'requestId':
            'app-${DateTime.now().microsecondsSinceEpoch}-${_requests++}',
        'at': isoInstant(DateTime.now()),
        ...fields,
      },
    );
    final s = await profile.call<Map<String, Object?>>('store show', {
      'id': widget.sessionId,
    });
    if (!mounted) return;
    setState(() {
      execution = (next['execution'] ?? next) as Map<String, Object?>;
      session = s;
    });
  }

  /// Acknowledges what needs no input (sets logged ahead, finished rests)
  /// and starts a prepared rest, so the traversal follows the log.
  Future<void> _settle() async {
    for (var i = 0; i < 50 && mounted; i++) {
      final cur = _current;
      final timer = execution?['timer'] as Map<String, Object?>?;
      if (cur == null) break;
      if (cur['kind'] == 'effort' && at(cur, ['set', 'status']) != 'planned') {
        await _exec('advance', const {});
        continue;
      }
      if (cur['kind'] == 'rest' && timer?['status'] == 'completed') {
        await _exec('advance', const {});
        continue;
      }
      // A finished (or skipped) AMRAP block: the traversal moves past it.
      if (cur['kind'] == 'amrap' &&
          at(cur, ['block', 'status']) == 'finished') {
        await _exec('advance', const {});
        continue;
      }
      _attach(timer);
      if (cur['kind'] == 'rest' && clock != null && !clock!.running) {
        await clock!.start();
      }
      break;
    }
    if (_current?['kind'] != 'rest' &&
        (execution?['timer'] as Map?)?['status'] != 'running' &&
        clock?.plan['restOnly'] == true) {
      _attach(null);
    }
  }

  void _attach(Map<String, Object?>? timer) {
    if (timer == null || timer['status'] == 'completed') {
      if (timer == null && clock != null && clock!.running) return;
      clock?.dispose();
      clock = null;
      return;
    }
    if (clock?.id == timer['id']) return;
    clock?.dispose();
    clock = SetClock(profile, timer)
      ..top = (() => _top)
      ..onTop = boundaryCue
      ..onStopped = (c) async {
        HapticFeedback.heavyImpact();
        if (!mounted) return;
        if (c['status'] == 'completed') {
          await _exec('advance', const {});
          await _settle();
        } else if (c['status'] == 'awaitingConfirmation') {
          setState(() {});
          await _review();
        }
      }
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  Future<void> _skipRest() async {
    await clock?.pause();
    await _guard(() => _exec('skip', {'confirm': true}));
    await _settle();
  }

  Future<void> _continueRest() async {
    await clock?.pause();
    await _guard(() => _exec('advance', const {}));
    await _settle();
  }

  /// Starts the clock of the current timed set.
  Future<void> _startTimer() async {
    await _guard(() async {
      // `execution time` answers with the prepared clock itself.
      await profile.write('execution time', {
        'id': execution!['id'],
        'expectedVersion': execution!['version'],
        'at': isoInstant(DateTime.now()),
      });
      final e = await profile.call<Map<String, Object?>>('execution show', {
        'id': execution!['id'],
      });
      if (mounted) setState(() => execution = e);
    });
    _attach(execution?['timer'] as Map<String, Object?>?);
    await clock?.start();
  }

  /// Review after a timed set: as planned, or entered (the measured time
  /// is recorded by the clock either way).
  Future<void> _review() async {
    final c = clock;
    final cur = _current;
    if (c == null || cur == null) return;
    final s = S.of(context);
    final asPlanned = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(
          const {'manual', 'overrun'}.contains(c.clock['termination'])
              ? s.setEnded
              : s.timesUp,
        ),
        content: Text(s.timesUpBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.enterResult),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.asPlanned),
          ),
        ],
      ),
    );
    if (!mounted || asPlanned == null) return;
    Map<String, Object?>? actuals;
    String? rating;
    if (!asPlanned) {
      final slotId = '${at(cur, ['set', 'slot'])}';
      final result = await showModalBottomSheet<_SetResult>(
        context: context,
        isScrollControlled: true,
        builder: (context) => _SetSheet(
          set: {...(cur['set']! as Map<String, Object?>), 'status': 'review'},
          label: s.reviewOf(_slotTitle(slotId)),
          slot: _slot(slotId),
          target: _targetRpe[at(cur, ['set', 'id'])],
          omit: {'${c.clock['metric']}'},
        ),
      );
      if (result is! _Actuals) return;
      // A set timed on its only metric has nothing else to enter.
      actuals = result.actuals.isEmpty ? null : result.actuals;
      rating = result.rating;
    } else if (_targetRpe[at(cur, ['set', 'id'])] case final target?) {
      final asked = await askEffort(context, target);
      if (asked == null || !mounted) return;
      rating = effortOf(asked);
    }
    await _guard(
      () => _exec('confirm', {
        'timerId': c.id,
        'timerVersion': c.clock['version'],
        if (actuals == null) 'acceptSuggested': true else 'actuals': actuals,
        if (rating != null)
          'observations': {
            ...((at(cur, ['set', 'observations']) as Map?) ?? const {})
                .cast<String, Object?>(),
            ...effortObservations(rating),
          },
      }),
    );
    await _settle();
  }

  Future<void> _guard(Future<void> Function() step) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await step();
    } on BodyTmiException catch (e) {
      _show(e.message);
      await _reload();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// A planned set with a duration suggestion can be timed.
  static bool _timed(Map<String, Object?>? set) {
    for (final q in ((set?['suggested'] as Map?) ?? const {}).values) {
      final unit = at(q, ['entered', 'unit']) ?? at(q, ['unit']);
      if (const {'ms', 's', 'min', 'h'}.contains(unit)) return true;
    }
    return false;
  }

  /// Runs one change; the response is the updated session.
  Future<void> _change(String command, Map<String, Object?> fields) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final updated = await profile.write<Map<String, Object?>>(command, {
        'id': widget.sessionId,
        'expectedVersion': session!['contentVersion'],
        ...fields,
      });
      setState(() => session = updated);
      if (execution != null) {
        execution = await profile.call<Map<String, Object?>>('execution show', {
          'id': execution!['id'],
        });
        await _settle();
      }
    } on BodyTmiException catch (e) {
      _show(e.message);
      await _reload();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _show(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Map<String, Object?> get definition =>
      at(session, ['revision', 'definition'])! as Map<String, Object?>;

  /// Target effort (RPE) by set, from the pinned workout.
  late final Map<String, String> _targetRpe = () {
    try {
      return {
        for (final o in WorkoutDefinition.fromJson(
          definition,
        ).plan.structuralOccurrences())
          if (o.activity case Effort(:final targetRpe?))
            o.id: targetRpe.toString(),
      };
    } on Object {
      return <String, String>{};
    }
  }();

  List<Map<String, Object?>> get _sets => [
    for (final s in (session!['sets'] as List?) ?? const [])
      s as Map<String, Object?>,
  ];

  List<Map<String, Object?>> get _planned =>
      _sets.where((s) => s['status'] == 'planned').toList();

  bool get _finished => session!['status'] == 'finalized';

  /// Deletes this workout (finished) or discards it (in progress).
  Future<void> _delete(BuildContext context) async {
    final s = S.of(context);
    final finished = _finished;
    if (!await confirmDeleteForGood(
          context,
          title: finished ? s.deleteThisWorkout : s.discardWorkout,
          body: finished ? s.deleteSessionBody : s.discardSessionBody,
          action: finished ? null : s.discardWorkout,
        ) ||
        !context.mounted) {
      return;
    }
    try {
      await profile.write<Object?>('store delete-session', {
        'id': widget.sessionId,
        'expectedVersion': session!['contentVersion'],
        'confirm': true,
      });
      if (context.mounted) Navigator.pop(context);
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            error is BodyTmiException
                ? (error! as BodyTmiException).message
                : '$error',
          ),
        ),
      );
    }
    if (session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final f = Fmt.of(context);
    final s = S.of(context);
    final started = DateTime.tryParse('${session!['startedAt']}');
    final elapsed = started == null ? null : DateTime.now().difference(started);
    final current = _currentEffort == null
        ? _planned.firstOrNull
        : _sets.where((s) => s['id'] == _currentEffort).firstOrNull;
    final slots = <String, List<Map<String, Object?>>>{};
    for (final set in _sets) {
      slots.putIfAbsent(set['slot']! as String, () => []).add(set);
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        actions: [
          PopupMenuButton<String>(
            tooltip: s.moreOptions,
            onSelected: (_) => _delete(context),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Text(_finished ? s.deleteThisWorkout : s.discardWorkout),
              ),
            ],
          ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${definition['name'] ?? definition['id']}'),
            Text(
              [
                _finished
                    ? s.finished
                    : elapsed == null
                    ? s.inProgressPlain
                    : s.inProgressElapsed(_clock(elapsed)),
                if (gymLabel != null) gymLabel,
              ].join(' · '),
              style: TextStyle(
                fontSize: 13,
                color: AppColors.of(context).muted,
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (!_finished && _current?['kind'] == 'amrap')
            AmrapRunner(
              key: ValueKey('amrap/${at(_current, ['block', 'amrapId'])}'),
              sessionId: widget.sessionId,
              block: (_current!['block']! as Map).cast<String, Object?>(),
              slotName: (exercise) => names.exercise(context, exercise),
              onFinished: () async {
                await _reload();
              },
            ),
          if (!_finished && execution == null && hasWindows(session!))
            WindowRunner(
              session: session!,
              setTitle: (set) =>
                  [_slotTitle('${set['slot']}'), _setLabel(set)].join(' · '),
              onChanged: _reload,
              slotName: (exercise) => names.exercise(context, exercise),
              controller: windows,
            ),
          if (_finished && session!['trainingMaxInputs'] != null)
            TrainingMaxReview(sessionId: widget.sessionId),
          if (_finished && _pinnedSlots.isNotEmpty)
            ProgressionReview(
              sessionId: widget.sessionId,
              slots: _pinnedSlots,
              titleOf: _slotTitle,
            ),
          for (final MapEntry(key: slotId, value: sets) in slots.entries)
            SectionCard(
              title: _slotTitle(slotId),
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Text(
                  _slotTag(slotId),
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.of(context).muted,
                  ),
                ),
              ),
              child: Column(
                children: [
                  if (at(session, ['gymSetupNotes', slotId])
                      case final String note)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 18,
                            color: AppColors.of(context).muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Muted(note)),
                        ],
                      ),
                    ),
                  for (final set in sets)
                    _SetRow(
                      set: set,
                      label: _setLabel(set),
                      current: identical(set, current),
                      fmt: f,
                      range: _repRange(set),
                      onDone: busy || set['status'] != 'planned'
                          ? null
                          // A set with a range of reps asks how many.
                          : _repRange(set) != null
                          ? () => _openSet(set, slotId)
                          : () => _logSet(set, const {'acceptSuggested': true}),
                      onTap: busy ? null : () => _openSet(set, slotId),
                      note: _withAim(
                        f,
                        set,
                        _setNote(f, set, current: identical(set, current)),
                        above: sets.indexOf(set) == 0
                            ? null
                            : sets[sets.indexOf(set) - 1],
                      ),
                    ),
                ],
              ),
            ),
          SweatRateCard(
            key: ValueKey('sweat-${session!['status']}'),
            sessionId: widget.sessionId,
          ),
        ],
      ),
      bottomNavigationBar: _finished
          ? null
          : _BottomBar(status: _status(), busy: busy, onFinish: _finish),
    );
  }

  /// Slots whose workout names a progression preset.
  List<Map<String, Object?>> get _pinnedSlots => [
    for (final s in (definition['slots'] as List?) ?? const [])
      if ((s as Map)['progression'] != null) s as Map<String, Object?>,
  ];

  Map<String, Object?>? _slot(String id) => [
    for (final s in (definition['slots'] as List?) ?? const [])
      s as Map<String, Object?>,
  ].where((s) => s['id'] == id).firstOrNull;

  String _slotTitle(String id) =>
      names.exercise(context, '${_slot(id)?['exercise'] ?? id}');

  String _slotTag(String id) {
    final slot = _slot(id);
    final instance = at(session, ['loadInputs', id, 'instance', 'snapshot']);
    return [
      if (slot?['implementation'] case final String i)
        names.implementation(context, i),
      if (instance is Map)
        '${instance['name'] ?? instance['id']}'
      else if (session?['gym'] != null && slot?['equipment'] != null)
        S.of(context).noEquipmentRecorded
      else if (slot?['equipment'] case final String e)
        names.equipment(context, e),
    ].join(' · ');
  }

  String _setLabel(Map<String, Object?> s) {
    final ordinal = (s['ordinal'] as int? ?? 0) + 1;
    return '${S.of(context).setRolePrefix('${s['role']}')}$ordinal';
  }

  Future<void> _openSet(Map<String, Object?> set, String slotId) async {
    final instance = instanceOf(session!, set);
    final result = await showModalBottomSheet<_SetResult>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _SetSheet(
        set: set,
        label: S.of(context).setOf(_slotTitle(slotId), _setLabel(set)),
        slot: _slot(slotId),
        target: _targetRpe[set['id']],
        reps: set['status'] == 'planned' ? _repRange(set) : null,
        plates:
            set['status'] == 'completed' &&
            instance?.snapshot['loading'] != null,
        otherEquipment:
            set['status'] == 'planned' && _slot(slotId)?['equipment'] != null,
        missingPlates:
            set['status'] == 'planned' && instance?.snapshot['loading'] != null,
      ),
    );
    if (result == null || !mounted) return;
    switch (result) {
      case _Plates():
        final arrangement = await showModalBottomSheet<PlateArrangement>(
          context: context,
          isScrollControlled: true,
          builder: (_) => PlatesSheet(set: set, instance: instance!),
        );
        if (arrangement == null) return;
        await _change('store arrange', {
          'setId': set['id'],
          'arrangement': arrangement.json,
          if (arrangement.json == null) 'confirm': true,
        });
      case _Other():
        final choice = await showModalBottomSheet<OtherChoice>(
          context: context,
          isScrollControlled: true,
          builder: (_) => OtherEquipmentSheet(
            equipmentId: '${_slot(slotId)!['equipment']}',
            current: instance?.id,
            performedOn: at(set, ['performedOn', 'instanceId']) as String?,
          ),
        );
        if (choice == null) return;
        await _performOn(set, choice);
      case _Missing():
        final missing = await showModalBottomSheet<MissingChoice>(
          context: context,
          isScrollControlled: true,
          builder: (_) => MissingPlatesSheet(
            instance: instance!,
            current: set['unavailablePlates'],
          ),
        );
        if (missing == null) return;
        final binding = at(session, [
          'loadInputs',
          slotId,
          'instance',
          'instanceId',
        ]);
        await _performOn(
          set,
          missing.unavailable.isEmpty && instance!.id == binding
              ? const OtherChoice(null)
              : OtherChoice(
                  instance!.id,
                  remaining: missing.remaining,
                  unavailable: missing.unavailable,
                ),
        );
      case _Skip():
        if (set['id'] == _currentEffort) {
          await _guard(() => _exec('skip', {'confirm': true}));
          await _settle();
        } else {
          await _change('store skip', {'setId': set['id'], 'confirm': true});
        }
      case _Actuals(:final actuals, :final rating):
        await _logSet(set, {'actuals': actuals}, rating: (rating,));
    }
  }

  /// The current set goes through the traversal (which prepares the next
  /// rest); any other set is logged ahead or corrected directly.
  ///
  /// [rating] is the effort chosen in the set sheet (its record holds null
  /// for none); without it, a set with a target effort asks for one.
  Future<void> _logSet(
    Map<String, Object?> set,
    Map<String, Object?> what, {
    (String?,)? rating,
  }) async {
    final existing = {
      ...((set['observations'] as Map?) ?? const {}).cast<String, Object?>(),
    };
    String? chosen = effortOf(existing);
    if (rating != null) {
      chosen = rating.$1;
    } else if (_targetRpe[set['id']] case final target?) {
      // The rest that follows can depend on how hard it was.
      final asked = await askEffort(context, target);
      if (asked == null) return; // cancelled
      if (asked.isNotEmpty) chosen = effortOf(asked);
    }
    Map<String, Object?>? observations;
    if (chosen != effortOf(existing)) {
      observations = {
        ...existing
          ..remove('rpe')
          ..remove('rir'),
        if (chosen != null) ...effortObservations(chosen),
      };
    }
    if (set['id'] == _currentEffort &&
        set['status'] == 'planned' &&
        clock == null) {
      await _guard(
        () => _exec('complete', {
          ...what,
          if (observations?.isNotEmpty ?? false) 'observations': observations,
        }),
      );
      await _settle();
    } else {
      await _change('store complete', {'setId': set['id'], ...what});
      if (observations != null) {
        await _change('store annotate', {
          'setId': set['id'],
          'observations': observations,
          if (observations.isEmpty) 'confirm': true,
        });
      }
    }
  }

  /// Plate hints for (instance revision, target) pairs; null while loading
  /// or when the instance has no plate loading.
  final _plateHints = <String, String?>{};

  /// A planned set's note with its target effort first ("Aim for RPE 8 ·
  /// 2 RIR").
  ///
  /// Said once for a run of sets with the same aim: not under a set whose
  /// planned set [above] already says it.
  String? _withAim(
    Fmt f,
    Map<String, Object?> set,
    String? note, {
    Map<String, Object?>? above,
  }) {
    final target = set['status'] == 'planned' ? _targetRpe[set['id']] : null;
    if (target == null) return note;
    if (above != null &&
        above['status'] == 'planned' &&
        _targetRpe[above['id']] == target) {
      return note;
    }
    final aim = f.s.aimFor(effortLabel(f.s, target));
    return note == null ? aim : '$aim · $note';
  }

  String? _setNote(Fmt f, Map<String, Object?> set, {required bool current}) {
    if (set['loadArrangement'] case final Map arrangement) {
      return f.s.platesNote(
        plateText(f, arrangement, instanceOf(session!, set)),
      );
    }
    final instance = instanceOf(session!, set);
    final binding = at(session, [
      'loadInputs',
      '${set['slot']}',
      'instance',
      'instanceId',
    ]);
    final missing = set['unavailablePlates'];
    final other = [
      if (set['performedOn'] != null && instance?.id != binding)
        f.s.onInstance('${instance?.snapshot['name'] ?? instance?.id}'),
      if (missing is List && missing.isNotEmpty)
        f.s.missingNote(missingText(f, missing)),
    ].join(' · ');
    if (!current || set['status'] != 'planned') {
      return other.isEmpty ? null : other;
    }
    final mass = at(set, ['suggested', 'mass']);
    if (instance == null ||
        instance.snapshot['loading'] == null ||
        mass is! Map) {
      return other.isEmpty ? null : other;
    }
    final entered = (mass['entered'] ?? mass) as Map;
    final key =
        '${instance.id}@${instance.revision}:${entered['value']}${entered['unit']}'
        '-${missingText(f, missing)}';
    final target = <String, Object?>{
      'value': entered['value'],
      'unit': entered['unit'],
    };
    if (!_plateHints.containsKey(key)) {
      _plateHints[key] = null;
      // With missing plates, plan on what is there (pure plate plan).
      (missing is List && missing.isNotEmpty
              ? profile
                    .pure<Map<String, Object?>>('plate plan', {
                      'loading': availableLoading(
                        instance.snapshot['loading']! as Map,
                        missing,
                      ),
                      'target': target,
                    })
                    .then((plan) => <String, Object?>{'plan': plan})
              : profile.call<Map<String, Object?>>('store plate-plan', {
                  'instanceId': instance.id,
                  'revision': instance.revision,
                  'target': target,
                }))
          .then((r) {
            if (mounted) {
              setState(() => _plateHints[key] = planHint(f, r['plan']));
            }
          }, onError: (_) {});
    }
    final parts = [if (other.isNotEmpty) other, ?_plateHints[key]];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Future<void> _performOn(Map<String, Object?> set, OtherChoice choice) async {
    if (busy) return;
    final f = Fmt.of(context);
    setState(() => busy = true);
    try {
      final r = await profile.write<Map<String, Object?>>('store perform-on', {
        'id': widget.sessionId,
        'expectedVersion': session!['contentVersion'],
        'setId': set['id'],
        'instanceId': choice.instanceId,
        if (choice.instanceId == null) 'confirm': true,
        if (choice.instanceId != null) 'applyToRemaining': choice.remaining,
        if (choice.unavailable.isNotEmpty)
          'unavailablePlates': <Object?>[...choice.unavailable],
      });
      if (!mounted) return;
      setState(() => session = r['session'] as Map<String, Object?>);
      final nearest = [
        for (final x in (r['settings'] as List?) ?? const [])
          if ((x as Map)['setId'] == set['id'])
            '${f.s.metric('${x['metric']}')} '
                '${((x['settings'] as List?) ?? const []).map((q) => f.quantity((q as Map)['entered'] ?? q, digits: 3)).join(' ${f.s.or} ')}',
      ];
      if (nearest.isNotEmpty) _show(f.s.nearestAvailable(nearest.join(', ')));
    } on BodyTmiException catch (e) {
      _show(e.message);
      await _reload();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// The bottom bar's left side: the rest or set clock, a manual rest,
  /// a timer to start, or what is left.
  Widget _status() {
    final cur = _current;
    final c = clock;
    final s = S.of(context);
    Widget big(String text, String sub) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        Muted(sub),
      ],
    );
    if (cur?['kind'] == 'rest') {
      if (c == null) {
        return Row(
          children: [
            Expanded(child: big(s.rest, s.continueWhenReady)),
            Flexible(
              child: TextButton(
                onPressed: busy ? null : _continueRest,
                child: Text(s.continueAction),
              ),
            ),
          ],
        );
      }
      final max = c.plan['restMaximumMilliseconds'] as int?;
      final min = c.plan['restMilliseconds'] as int? ?? 0;
      final ready = max != null && c.elapsed >= min;
      // A rest with lengths for hard and failed sets counts up and shows
      // the suggestion for how the set went; you go on when ready.
      final activity = cur?['activity'] as Map?;
      final hard = activity?['hardSeconds'] as int?;
      final failed = activity?['failedSeconds'] as int?;
      final outcome = hard != null || failed != null;
      final paused = c.running ? '' : ' · ${s.pausedLower}';
      final String title, sub;
      if (outcome) {
        title = ready
            ? s.restReadyElapsed(countdown(c.elapsed))
            : s.restElapsed(countdown(c.elapsed));
        sub =
            (failed != null && min == failed * 1000
                ? s.suggestAfterFailed(countdown(min))
                : hard != null && min == hard * 1000
                ? s.suggestAfterHard(countdown(min))
                : [
                    s.suggestRest(countdown(min)),
                    if (hard != null) s.hardRest(countdown(hard * 1000)),
                    if (failed != null) s.failedRest(countdown(failed * 1000)),
                  ].join(' · ')) +
            paused;
      } else {
        title = ready ? s.restReady : s.restLeft(countdown(c.remaining ?? 0));
        sub = '${s.ofTotal(countdown(min))}$paused';
      }
      return Row(
        children: [
          Expanded(child: big(title, sub)),
          if (!c.running)
            IconButton(
              tooltip: s.resumeRest,
              onPressed: busy ? null : () => c.start(),
              icon: const Icon(Icons.play_arrow),
            ),
          // Labels may be long in other languages: let them wrap.
          Flexible(
            child: TextButton(
              onPressed: busy ? null : (ready ? _continueRest : _skipRest),
              child: Text(ready ? s.continueAction : s.skipRest),
            ),
          ),
        ],
      );
    }
    if (c != null && cur?['kind'] == 'effort') {
      if (c.status == 'awaitingConfirmation') {
        return Row(
          children: [
            Expanded(
              child: big(
                const {'manual', 'overrun'}.contains(c.clock['termination'])
                    ? s.setEnded
                    : s.timesUp,
                s.reviewTheSet,
              ),
            ),
            Flexible(
              child: TextButton(
                onPressed: busy ? null : _review,
                child: Text(s.review),
              ),
            ),
          ],
        );
      }
      final label = switch (c.phase) {
        'preparation' => s.getReady,
        _ => s.effort,
      };
      final tempo = c.tempoPhase;
      final open = c.plan['openEnded'] == true || c.overruns;
      // A set that counts on shows the time held, and its target.
      final held = c.overruns && c.phase == 'effort';
      final target = c.plan['effortMilliseconds'] as int? ?? 0;
      return Row(
        children: [
          Expanded(
            child: big(
              tempo != null
                  ? '${s.tempoPhaseName(tempo.$2)} ${countdown(tempo.$3)}'
                  : held
                  ? '$label ${countdown(c.effortElapsed)}'
                  : '$label ${countdown(c.remaining ?? c.elapsed)}',
              [
                if (tempo != null)
                  '$label ${countdown(c.remaining ?? c.elapsed)}',
                if (held)
                  c.pastTop
                      ? s.topReached(countdown(c.top!()!))
                      : c.pastTarget
                      ? s.targetReached(countdown(target))
                      : s.targetAt(countdown(target)),
                c.running ? s.timing : s.pausedLower,
              ].join(' · '),
            ),
          ),
          if (open && c.phase == 'effort')
            Flexible(
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => _guard(() async {
                        await c.endEffort();
                        if (mounted) setState(() {});
                      }),
                child: Text(s.endSet),
              ),
            ),
          IconButton(
            tooltip: c.running ? s.pause : s.resume,
            onPressed: busy ? null : () => c.running ? c.pause() : c.start(),
            icon: Icon(c.running ? Icons.pause : Icons.play_arrow),
          ),
        ],
      );
    }
    final left = _planned.length;
    final set = cur?['set'] as Map<String, Object?>?;
    final timed =
        cur?['kind'] == 'effort' &&
        (_timed(set) ||
            // Rep sets with a tempo run on an open-ended clock.
            at(_slot('${set?['slot']}'), ['timing', 'openEnded']) == true);
    return Row(
      children: [
        Expanded(child: Muted(left == 0 ? s.allSetsLogged : s.setsToGo(left))),
        if (timed)
          FilledButton.tonalIcon(
            onPressed: busy ? null : _startTimer,
            icon: const Icon(Icons.timer_outlined),
            label: Text(s.startTimer),
          ),
      ],
    );
  }

  Future<void> _finish() async {
    final remaining = _planned.length;
    final s = S.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.finishWorkoutTitle),
        content: Text(
          remaining == 0 ? s.everySetLogged : s.unloggedSkipped(remaining),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.keepGoing),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.finish),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await clock?.pause();
    try {
      await windows.release();
    } on BodyTmiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (execution != null && execution!['status'] != 'completed') {
      // Skip what is left of the walk in one step (its outermost group).
      final groups = (execution!['groups'] as List?) ?? const [];
      if (groups.isNotEmpty) {
        await _guard(
          () => _exec('skip-group', {
            'groupPath': (groups.last as Map)['path'],
            'confirm': true,
          }),
        );
      }
      _attach(null);
    }
    if (_planned.isNotEmpty) {
      await _change('store skip-remaining', {'confirm': true});
      if (_planned.isNotEmpty) return;
    }
    await _change('store finish', {'finishedAt': isoInstant(DateTime.now())});
    // Stay to review progression and training-max proposals when the
    // workout has any.
    if (!mounted || !_finished || _pinnedSlots.isNotEmpty) return;
    if (session!['trainingMaxInputs'] != null) {
      try {
        final rows = await ProfileScope.of(context).call<List<Object?>>(
          'training-max session',
          {'sessionId': widget.sessionId},
        );
        if (rows.isNotEmpty) return;
      } on BodyTmiException {
        return;
      }
    }
    if (mounted) Navigator.pop(context);
  }

  static String _clock(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return m >= 60 ? '${m ~/ 60}:${_two(m % 60)}:${_two(s)}' : '$m:${_two(s)}';
  }
}

final class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.status,
    required this.busy,
    required this.onFinish,
  });
  final Widget status;
  final bool busy;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    elevation: 8,
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: busy ? null : onFinish,
              child: Text(S.of(context).finish),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.set,
    required this.label,
    required this.current,
    required this.fmt,
    required this.onDone,
    required this.onTap,
    this.note,
    this.range,
  });

  /// The reps the set may land on, when more than one number.
  final (int, int)? range;
  final Map<String, Object?> set;
  final String label;
  final bool current;
  final Fmt fmt;
  final VoidCallback? onDone;
  final VoidCallback? onTap;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final status = set['status'];
    final style = TextStyle(
      fontWeight: current ? FontWeight.w700 : FontWeight.normal,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: current
            ? BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(width: 36, child: Text(label, style: style)),
                Expanded(
                  child: Text(
                    plannedText(fmt, set, range: range),
                    style: style.copyWith(color: c.muted),
                  ),
                ),
                Expanded(
                  child: Text(
                    switch (status) {
                      'completed' => metricsText(fmt, set['actuals']),
                      'skipped' => S.of(context).setStatus('skipped'),
                      _ => '—',
                    },
                    style: style.copyWith(
                      color: status == 'skipped' ? c.muted : null,
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 40,
                  child: status == 'completed'
                      ? Icon(Icons.check, color: scheme.primary)
                      : status == 'planned'
                      ? IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: S.of(context).doneAsPlanned,
                          onPressed: onDone,
                          icon: Icon(
                            Icons.check_circle_outline,
                            color: current ? scheme.primary : c.muted,
                          ),
                        )
                      : null,
                ),
              ],
            ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(left: 36, bottom: 4),
                child: Text(
                  note!,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `72.5 kg × 3`, or each metric in entered units.
/// A planned set's targets, with as-many-as-possible reps as "AMRAP" or,
/// with a minimum, "6+".
String plannedText(Fmt f, Map<String, Object?> set, {(int, int)? range}) {
  final reps = (set['objectives'] as Map?)?['reps'] as Map?;
  // A work set on a range rule: today's target up to the top of the range.
  if (range != null &&
      set['status'] == 'planned' &&
      (set['suggested'] as Map?)?['reps'] != null) {
    return metricsText(
      f,
      set['suggested'],
      repsText: '${range.$1}–${range.$2}',
    );
  }
  // A rep range shows as the range, not as the one number suggested.
  if (reps?['mode'] == 'range' && (set['suggested'] as Map?)?['reps'] != null) {
    return metricsText(
      f,
      set['suggested'],
      repsText:
          '${f.number(at(reps, ['minimum', 'value']), digits: 0)}–'
          '${f.number(at(reps, ['maximum', 'value']), digits: 0)}',
    );
  }
  final text = metricsText(f, set['suggested']);
  if (reps?['mode'] != 'maxEffort') return text;
  final min = at(reps, ['minimum', 'value']);
  final amrap = min == null ? 'AMRAP' : '${f.number(min)}+';
  return text == '—' ? amrap : '$text × $amrap';
}

String metricsText(Fmt f, Object? metrics, {String? repsText}) {
  if (metrics is! Map || metrics.isEmpty) return '—';
  Object? entered(Object? q) => q is Map ? q['entered'] ?? q : q;
  // Weight is `mass` in most workouts and `load` in some blueprints.
  final massKey = metrics.containsKey('mass') ? 'mass' : 'load';
  final mass = entered(metrics[massKey]);
  final reps = entered(metrics['reps']);
  final rest = [
    for (final e in metrics.entries)
      if (e.key != massKey && e.key != 'reps')
        f.quantity(entered(e.value), digits: 2),
  ];
  return [
    if (mass != null && reps != null)
      '${f.quantity(mass, digits: 3)} × '
          '${repsText ?? f.number((reps as Map)['value'])}'
    else ...[
      if (mass != null) f.quantity(mass, digits: 3),
      if (reps != null) f.s.reps(repsText ?? f.number((reps as Map)['value'])),
    ],
    ...rest,
  ].join(' · ');
}

sealed class _SetResult {}

final class _Skip extends _SetResult {}

final class _Plates extends _SetResult {}

final class _Other extends _SetResult {}

final class _Missing extends _SetResult {}

final class _Actuals extends _SetResult {
  _Actuals(this.actuals, this.rating);
  final Map<String, Object?> actuals;

  /// The chosen effort (an RPE choice), or null for none.
  final String? rating;
}

/// Enter or correct a set's actuals, prefilled from the logged result or
/// the suggestion in their entered units.
final class _SetSheet extends StatefulWidget {
  const _SetSheet({
    required this.set,
    required this.label,
    this.slot,
    this.plates = false,
    this.otherEquipment = false,
    this.missingPlates = false,
    this.omit = const {},
    this.target,
    this.reps,
  });

  /// The reps the set may land on (lowest, highest), offered as buttons.
  final (int, int)? reps;

  /// The set's target effort (RPE), else null.
  final String? target;

  /// Metrics measured elsewhere (a timed set's clock metric).
  final Set<String> omit;
  final bool missingPlates;
  final Map<String, Object?> set;
  final String label;
  final Map<String, Object?>? slot;
  final bool plates;
  final bool otherEquipment;

  @override
  State<_SetSheet> createState() => _SetSheetState();
}

final class _SetSheetState extends State<_SetSheet> {
  late final Map<String, ({TextEditingController text, String unit})> fields;
  String? problem;
  late String? rating = effortOf(
    (widget.set['observations'] as Map?)?.cast<String, Object?>(),
  );

  @override
  void initState() {
    super.initState();
    final source = <String, Object?>{
      ...?(widget.slot?['targets'] as Map<String, Object?>?),
      ...?(widget.set['suggested'] as Map<String, Object?>?),
      ...?(widget.set['actuals'] as Map<String, Object?>?),
    };
    fields = {
      for (final e in source.entries)
        if (!widget.omit.contains(e.key))
          e.key: (
            text: TextEditingController(),
            unit: '${(_entered(e.value) as Map?)?['unit'] ?? ''}',
          ),
    };
  }

  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final f = Fmt.of(context);
    final prefill = <String, Object?>{
      ...?(widget.set['suggested'] as Map<String, Object?>?),
      ...?(widget.set['actuals'] as Map<String, Object?>?),
    };
    for (final e in fields.entries) {
      final q = _entered(prefill[e.key]);
      if (q is Map && q['value'] != null) {
        e.value.text.text =
            formatNumber(f.locale, '${q['value']}', grouping: false)['text']!
                as String;
      }
    }
  }

  static Object? _entered(Object? q) => q is Map ? q['entered'] ?? q : q;

  @override
  void dispose() {
    for (final f in fields.values) {
      f.text.dispose();
    }
    super.dispose();
  }

  void _save() {
    final locale = Fmt.of(context).locale;
    final s = S.of(context);
    final actuals = <String, Object?>{};
    for (final e in fields.entries) {
      final text = e.value.text.text.trim();
      if (text.isEmpty) {
        setState(() => problem = s.enterMetricOrSkip(s.metric(e.key)));
        return;
      }
      final value = parseDecimal(locale, text);
      if (value == null) {
        setState(() => problem = s.notANumber(s.metric(e.key)));
        return;
      }
      actuals[e.key] = {'value': value, 'unit': e.value.unit};
    }
    Navigator.pop(context, _Actuals(actuals, rating));
  }

  @override
  Widget build(BuildContext context) {
    final planned = widget.set['status'] == 'planned';
    // After a timed set: the clock holds the time; the rest is entered.
    final review = widget.set['status'] == 'review';
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Muted(planned || review ? s.enterWhatYouDid : s.correctResult),
          const SizedBox(height: 12),
          if (fields.isEmpty)
            Muted(review ? s.measuredTimeRecorded : s.noNumericMetrics),
          for (final MapEntry(key: metric, value: field) in fields.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: field.text,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.metric(metric),
                  suffixText: field.unit,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            // A range of reps: one tap says how many it was.
            if (metric == 'reps')
              if (widget.reps case (final lo, final hi) when hi - lo <= 12)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (var n = lo; n <= hi; n++)
                        ChoiceChip(
                          key: ValueKey('reps-$n'),
                          label: Text('$n'),
                          selected: field.text.text.trim() == '$n',
                          onSelected: (_) =>
                              setState(() => field.text.text = '$n'),
                        ),
                    ],
                  ),
                ),
          ],
          if (fields.isNotEmpty || review) ...[
            Text(
              widget.target == null
                  ? s.effortRating
                  : '${s.effortRating} · ${s.aimFor(effortLabel(s, widget.target!))}',
            ),
            const SizedBox(height: 6),
            EffortChips(
              value: rating,
              onChanged: (v) => setState(() => rating = v),
            ),
            const SizedBox(height: 10),
          ],
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                problem!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (widget.plates || widget.otherEquipment || widget.missingPlates)
            Wrap(
              spacing: 8,
              children: [
                if (widget.plates)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, _Plates()),
                    icon: const Icon(Icons.album_outlined),
                    label: Text(
                      widget.set['loadArrangement'] == null
                          ? s.recordPlates
                          : s.plates,
                    ),
                  ),
                if (widget.missingPlates)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, _Missing()),
                    icon: const Icon(Icons.remove_circle_outline),
                    label: Text(s.missingPlates),
                  ),
                if (widget.otherEquipment)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, _Other()),
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(s.otherEquipment),
                  ),
              ],
            ),
          Row(
            children: [
              // A long label gives way to the action beside it.
              if (planned)
                Flexible(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, _Skip()),
                    child: Text(s.skipSet, overflow: TextOverflow.ellipsis),
                  ),
                ),
              const Spacer(),
              FilledButton(
                onPressed: fields.isEmpty && !review ? null : _save,
                child: Text(planned ? s.logSet : s.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Parses typed decimal text in the locale's format, also accepting the
/// other common decimal mark. Returns a canonical decimal string or null.
String? parseDecimal(PresentationLocale locale, String text) {
  for (final candidate in {
    text,
    text.replaceAll(',', '.'),
    text.replaceAll('.', ','),
  }) {
    try {
      return parseNumber(locale, candidate)['value']! as String;
    } on BodyTmiException {
      continue;
    } on FormatException {
      continue;
    }
  }
  return null;
}
