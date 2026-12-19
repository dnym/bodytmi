import 'dart:async';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'meditation_audio.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// `m:ss` for a countdown.
String clockText(int ms) {
  final s = (ms / 1000).ceil().clamp(0, 359999);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The session's plan has time windows (EMOM and the like), which guided
/// traversal does not run; [WindowRunner] does.
bool hasWindows(Map<String, Object?> session) {
  bool walk(Object? n) {
    if (n is Map) {
      if (n['type'] == 'window') return true;
      return n.values.any(walk);
    }
    if (n is List) return n.any(walk);
    return false;
  }

  return walk(at(session, ['revision', 'definition', 'plan']));
}

/// Asks for what was done on one set: a field per metric of [targets].
/// Returns actuals (metric → quantity), or null when cancelled.
Future<Map<String, Object?>?> askActuals(
  BuildContext context,
  String title,
  Map<String, Object?> targets,
) => showModalBottomSheet<Map<String, Object?>>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ActualsSheet(title: title, targets: targets),
);

final class _ActualsSheet extends StatefulWidget {
  const _ActualsSheet({required this.title, required this.targets});
  final String title;
  final Map<String, Object?> targets;

  @override
  State<_ActualsSheet> createState() => _ActualsSheetState();
}

final class _ActualsSheetState extends State<_ActualsSheet> {
  late final fields = {
    for (final k in widget.targets.keys) k: TextEditingController(),
  };
  String? problem;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    return EntrySheet(
      title: widget.title,
      action: s.save,
      onAction: () {
        final out = <String, Object?>{};
        for (final e in fields.entries) {
          final text = e.value.text.trim();
          if (text.isEmpty) continue;
          final v = parseDecimal(f.locale, text);
          if (v == null) {
            setState(() => problem = s.notANumber(s.metric(e.key)));
            return;
          }
          out[e.key] = {
            'value': v,
            'unit': at(widget.targets[e.key], ['unit']),
          };
        }
        if (out.isEmpty) {
          setState(() => problem = s.bodyEntryNothing);
          return;
        }
        Navigator.pop(context, out);
      },
      children: [
        for (final e in widget.targets.entries)
          DecimalField(
            controller: fields[e.key]!,
            label: s.metric(e.key == 'load' ? 'mass' : e.key),
            suffix: '${at(e.value, ['unit'])}' == 'rep'
                ? null
                : '${at(e.value, ['unit'])}',
            helper: s.exerciseTargetIs(
              f.number(at(e.value, ['value']), digits: 3),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Marks a boundary of a timed block (a window ending, a rest over, the
/// AMRAP deadline) with a vibration and a bell on the media volume. Only
/// while the app is open: nothing is scheduled in the background.
Future<void> boundaryCue() async {
  HapticFeedback.heavyImpact();
  try {
    final file = await soundFile(const {'builtIn': 'bell'});
    if (file != null) await meditationAudio.play('cue', file);
  } on Object {
    // No sound; the vibration and the screen still mark the boundary.
  }
}

/// Drives a clock from the app with monotonic samples: a fresh owner per
/// run, a sample about once a second. Process death leaves the clock
/// running, which the next open shows as needing recovery.
mixin _Ticking<T extends StatefulWidget> on State<T> {
  /// The owner of the running clock (null when this screen is not running
  /// it); its samples are cumulative milliseconds since it resumed.
  String? owner;
  final watch = Stopwatch();
  Timer? ticker;
  bool sending = false;

  /// The owner's last sample sent, for showing time between samples.
  int lastSample = 0;

  bool get running => owner != null;

  /// Milliseconds since the last sample, while running.
  int get sinceSample => running ? watch.elapsedMilliseconds - lastSample : 0;

  /// A new cumulative sample (monotonic for this owner).
  int takeSample() => lastSample = watch.elapsedMilliseconds;

  Future<void> _queue = Future.value();

  /// Runs clock commands one at a time, in order: a once-a-second sample
  /// and a tap must never send the same expected version.
  Future<R> serial<R>(Future<R> Function() command) {
    final next = _queue.then((_) => command());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  void startTicking(String ownerId, Future<void> Function() tick) {
    owner = ownerId;
    lastSample = 0;
    watch
      ..reset()
      ..start();
    ticker?.cancel();
    // The cues only come while the screen is on.
    meditationAudio.keepScreenOn(true);
    ticker = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (!mounted) return;
      setState(() {});
      if (sending || !running || sinceSample < 1000) return;
      sending = true;
      try {
        await tick();
      } on BodyTmiException {
        // Shown by the next explicit action; the clock stays as saved.
      } finally {
        sending = false;
      }
    });
  }

  void stopTicking() {
    if (ticker != null) meditationAudio.keepScreenOn(false);
    ticker?.cancel();
    ticker = null;
    owner = null;
    watch.stop();
    lastSample = 0;
  }

  @override
  void dispose() {
    if (ticker != null) meditationAudio.keepScreenOn(false);
    ticker?.cancel();
    super.dispose();
  }
}

// ---------------------------------------------------------------- AMRAP

/// Runs one AMRAP block of a workout: as many rounds as possible before
/// the time is up. Each set is confirmed as it is done; the clock never
/// records work by itself. At the deadline the set in progress can be
/// logged as done (partly), then the block is finished.
final class AmrapRunner extends StatefulWidget {
  const AmrapRunner({
    super.key,
    required this.sessionId,
    required this.block,
    required this.slotName,
    required this.onFinished,
  });
  final String sessionId;

  /// The traversal's block: {amrapId, checkpointId?, status?}.
  final Map<String, Object?> block;
  final String Function(String exerciseId) slotName;

  /// Called once the block is finished or skipped.
  final Future<void> Function() onFinished;

  @override
  State<AmrapRunner> createState() => _AmrapRunnerState();
}

final class _AmrapRunnerState extends State<AmrapRunner>
    with _Ticking<AmrapRunner> {
  Map<String, Object?>? checkpoint;
  String? problem;
  bool busy = false;
  bool loggedLast = false;

  ProfileClient get profile => ProfileScope.of(context);
  String get amrapId => '${widget.block['amrapId']}';
  String get id =>
      '${widget.block['checkpointId'] ?? 'amrap-${widget.sessionId}-$amrapId'}';

  Map<String, Object?> get _execution =>
      (checkpoint?['execution'] as Map?)?.cast<String, Object?>() ?? const {};
  Map<String, Object?> get cursor =>
      (_execution['cursor'] as Map?)?.cast<String, Object?>() ?? const {};
  String get status => '${cursor['status'] ?? 'new'}';
  int get duration =>
      (at(cursor, ['loop', 'durationMilliseconds']) as int?) ?? 0;
  int get elapsed {
    final base = (cursor['elapsedMilliseconds'] as int?) ?? 0;
    return (base + sinceSample).clamp(0, duration);
  }

  /// The round's parts in order, from the pinned round workout.
  late final List<ActivityOccurrence> _round = () {
    try {
      final def = at(cursor, ['loop', 'roundDefinition']);
      return WorkoutDefinition.fromJson(def).plan.occurrences().toList();
    } on Object {
      return <ActivityOccurrence>[];
    }
  }();

  ActivityOccurrence? get _item {
    final i = cursor['occurrence'] as int?;
    if (i == null || _round.isEmpty || i >= _round.length) return null;
    return _round[i];
  }

  Map<String, Object?> _slot(String slotId) {
    for (final s
        in (at(cursor, ['loop', 'roundDefinition', 'slots']) as List?) ??
            const []) {
      if ((s as Map)['id'] == slotId) return s.cast<String, Object?>();
    }
    return const {};
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (checkpoint == null && widget.block['checkpointId'] != null) _load();
  }

  Future<void> _load() async {
    try {
      final cp = await profile.call<Map<String, Object?>>(
        'repeat-checkpoint show',
        {'id': id},
      );
      if (mounted) setState(() => checkpoint = cp);
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    }
  }

  Future<void> _guard(Future<void> Function() f) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await f();
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _act(String action, [Map<String, Object?> extra = const {}]) =>
      serial(() => _actNow(action, extra));

  Future<void> _actNow(String action, Map<String, Object?> extra) async {
    final cp = await profile.write<Map<String, Object?>>(
      'repeat-checkpoint action',
      {
        'id': id,
        'expectedVersion': checkpoint!['version'],
        'expectedExecutionVersion': _execution['version'],
        'action': action,
        ...extra,
      },
    );
    if (!mounted) return;
    setState(() => checkpoint = cp);
    if (status == 'boundary' ||
        status == 'finished' ||
        status == 'limitReached') {
      if (running) boundaryCue();
      stopTicking();
    }
  }

  /// The running owner's sample, for actions taken while running.
  Map<String, Object?> get _sample => running
      ? {'ownerId': owner, 'ownerElapsedMilliseconds': takeSample()}
      : const {};

  Future<void> _start() => _guard(() async {
    checkpoint ??= await profile.write<Map<String, Object?>>(
      'repeat-checkpoint start-block',
      {'id': id, 'sessionId': widget.sessionId, 'amrapId': amrapId},
    );
    if (checkpoint!['reserved'] != true) {
      checkpoint = await profile.write<Map<String, Object?>>(
        'repeat-checkpoint reserve',
        {'id': id, 'expectedVersion': checkpoint!['version']},
      );
    }
    await _resume();
  });

  Future<void> _resume() async {
    final candidate = 'app-${DateTime.now().microsecondsSinceEpoch}';
    await _act('resume', {'ownerId': candidate});
    startTicking(
      candidate,
      () => _act('advance', {
        'ownerId': owner,
        'ownerElapsedMilliseconds': takeSample(),
      }),
    );
  }

  Future<void> _pause() => _guard(() async {
    await _act('pause', _sample);
    stopTicking();
  });

  Future<void> _review(Map<String, Object?> review, {bool confirm = false}) =>
      _guard(() async {
        final atBoundary = status == 'boundary';
        await _act('review', {
          'review': review,
          if (confirm) 'confirm': true,
          ..._sample,
        });
        if (atBoundary) loggedLast = true;
      });

  Future<void> _done() {
    final item = _item;
    if (item?.activity is Rest) {
      return _review({'outcome': 'rest'}, confirm: true);
    }
    return _review({'outcome': 'completed', 'acceptSuggested': true});
  }

  Future<void> _logWhatIDid() async {
    final item = _item;
    if (item?.activity is! Effort) return;
    final slot = _slot((item!.activity as Effort).slotId);
    final actuals = await askActuals(
      context,
      widget.slotName('${slot['exercise']}'),
      (slot['targets'] as Map?)?.cast<String, Object?>() ?? const {},
    );
    if (actuals == null) return;
    await _review({'outcome': 'completed', 'actuals': actuals});
  }

  /// Finishes the block at its deadline. A set in progress that was not
  /// logged is recorded as skipped (finishing needs it reviewed).
  Future<void> _finish() => _guard(() async {
    if (!loggedLast && _item?.activity is Effort) {
      await _act('review', {
        'review': {'outcome': 'skipped'},
        'confirm': true,
      });
    } else if (!loggedLast && _item?.activity is Rest) {
      await _act('review', {
        'review': {'outcome': 'rest'},
        'confirm': true,
      });
    }
    loggedLast = true;
    await _act('finish', {'confirm': true});
    await widget.onFinished();
  });

  Future<void> _skipBlock() => _guard(() async {
    final s = S.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.skipAmrapTitle),
        content: Text(s.skipAmrapBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.skipThis),
          ),
        ],
      ),
    );
    if (sure != true) return;
    checkpoint ??= await profile.write<Map<String, Object?>>(
      'repeat-checkpoint start-block',
      {'id': id, 'sessionId': widget.sessionId, 'amrapId': amrapId},
    );
    if (running) {
      await _act('pause', _sample);
      stopTicking();
    }
    await _act('stop', {'confirm': true});
    await widget.onFinished();
  });

  String _itemText(S s, Fmt f) {
    final item = _item;
    if (item == null) return '';
    final a = item.activity;
    if (a is Rest) return s.partRest;
    if (a is Effort) {
      final slot = _slot(a.slotId);
      final targets = (slot['targets'] as Map?) ?? const {};
      final reps = at(targets, ['reps', 'value']);
      return [
        widget.slotName('${slot['exercise']}'),
        if (reps != null) s.reps(f.number(reps, digits: 0)),
      ].join(' · ');
    }
    return item.id;
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final round = ((cursor['round'] as int?) ?? 0) + 1;
    final recovering = status == 'running' && !running;
    return SectionCard(
      title: s.partAmrap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (checkpoint == null) ...[
            Muted(s.amrapStartNote),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: busy ? null : _start,
              child: Text(s.startAmrap),
            ),
            TextButton(
              onPressed: busy ? null : _skipBlock,
              child: Text(s.skipAmrap),
            ),
          ] else if (status == 'finished') ...[
            Text(s.amrapDone(((cursor['round'] as int?) ?? 0))),
          ] else ...[
            Text(
              clockText(duration - elapsed),
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700),
            ),
            Muted(
              status == 'boundary'
                  ? s.amrapTimeUp(round - 1)
                  : s.amrapRoundNow(round, _itemText(s, f)),
            ),
            const SizedBox(height: 10),
            if (recovering)
              FilledButton(
                onPressed: busy ? null : () => _guard(() => _act('recover')),
                child: Text(s.recoverClock),
              )
            else if (status == 'boundary') ...[
              if (!loggedLast && _item?.activity is Effort)
                OutlinedButton(
                  onPressed: busy ? null : _logWhatIDid,
                  child: Text(s.logPartialSet),
                ),
              FilledButton(
                onPressed: busy ? null : _finish,
                child: Text(s.finishAmrap),
              ),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : _done,
                    icon: const Icon(Icons.check),
                    label: Text(s.done),
                  ),
                  if (_item?.activity is Effort)
                    OutlinedButton(
                      onPressed: busy ? null : _logWhatIDid,
                      child: Text(s.enterWhatIDid),
                    ),
                  if (running)
                    IconButton(
                      tooltip: s.pause,
                      onPressed: busy ? null : _pause,
                      icon: const Icon(Icons.pause),
                    )
                  else
                    IconButton(
                      tooltip: s.resume,
                      onPressed: busy ? null : () => _guard(_resume),
                      icon: const Icon(Icons.play_arrow),
                    ),
                ],
              ),
          ],
          if (problem != null) ProblemText(problem!),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- windows

/// Runs a workout whose plan has time windows (every minute on the minute
/// and the like) with one clock: each set is confirmed when done, the rest
/// of its window is recovery, and the next window starts on the grid. A
/// set not done when its window ends is logged (partly) or skipped before
/// the clock goes on.
/// Lets the workout screen stop a [WindowRunner]'s clock before the
/// workout is finished early.
final class WindowRunnerController {
  Future<void> Function()? _release;

  /// Pauses the clock and gives up its reservation (nothing if none).
  Future<void> release() async => _release?.call();
}

final class WindowRunner extends StatefulWidget {
  const WindowRunner({
    super.key,
    required this.session,
    required this.setTitle,
    required this.onChanged,
    required this.slotName,
    this.controller,
  });

  /// An exercise's display name, for an AMRAP block placed in the plan.
  final String Function(String exerciseId) slotName;
  final WindowRunnerController? controller;
  final Map<String, Object?> session;

  /// A set's display line (exercise and targets).
  final String Function(Map<String, Object?> set) setTitle;

  /// Called after results change, so the screen reloads the session.
  final Future<void> Function() onChanged;

  @override
  State<WindowRunner> createState() => _WindowRunnerState();
}

final class _WindowRunnerState extends State<WindowRunner>
    with _Ticking<WindowRunner> {
  Map<String, Object?>? st; // checkpoint status
  String? problem;
  bool busy = false;

  ProfileClient get profile => ProfileScope.of(context);
  String get sessionId => '${widget.session['id']}';
  String get id => 'window-$sessionId';

  Map<String, Object?> get _clock =>
      (at(st, ['checkpoint', 'clock', 'clock']) as Map?)
          ?.cast<String, Object?>() ??
      const {};
  String get clockStatus => '${_clock['status'] ?? 'new'}';
  bool get reserved => at(st, ['checkpoint', 'reserved']) == true;

  late final List<ActivityOccurrence> _plan = () {
    try {
      return WorkoutDefinition.fromJson(
        at(widget.session, ['revision', 'definition']),
      ).plan.occurrences().toList();
    } on Object {
      return <ActivityOccurrence>[];
    }
  }();

  Map<String, Object?>? get _current =>
      (st?['currentOccurrence'] as Map?)?.cast<String, Object?>();

  /// The innermost window around the current set, or null.
  Map<String, Object?>? get _window {
    final windows = [
      for (final w in (st?['windows'] as List?) ?? const [])
        (w as Map).cast<String, Object?>(),
    ];
    return windows.lastOrNull;
  }

  /// Logical time left in the current window, counting since the last
  /// sample while running.
  int? get windowLeft {
    final w = _window;
    if (w == null) return null;
    final left = w['remainingMilliseconds']! as int;
    return (left - sinceSample).clamp(0, left);
  }

  @override
  void initState() {
    super.initState();
    widget.controller?._release = _release;
  }

  Future<void> _release() async {
    if (st == null) return;
    await _pauseHere();
    if (clockStatus == 'running') await _cmd('action', {'action': 'recover'});
    if (reserved && clockStatus != 'complete') {
      await profile.write('checkpoint release', {
        'id': id,
        'expectedVersion': at(st, ['checkpoint', 'version']),
        'confirm': true,
      });
      await _status();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (st == null) _load();
  }

  Future<void> _load() async {
    try {
      final list = await profile.call<List<Object?>>('checkpoint list');
      if (!list.any((c) => (c! as Map)['id'] == id)) {
        await profile.write('checkpoint start', {
          'id': id,
          'sessionId': sessionId,
        });
      }
      await _status();
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    }
  }

  Future<void> _status() async {
    var next = await profile.call<Map<String, Object?>>('checkpoint status', {
      'id': id,
    });
    // At a placed AMRAP block still to do, the block runs on its own
    // clock, so this one (paused by the move that got here) gives up the
    // clock meanwhile.
    if (at(next, ['currentOccurrence', 'type']) == 'amrap' &&
        at(next, ['currentOccurrence', 'block', 'status']) != 'finished' &&
        at(next, ['checkpoint', 'reserved']) == true &&
        at(next, ['checkpoint', 'clock', 'clock', 'status']) == 'paused') {
      await profile.write('checkpoint release', {
        'id': id,
        'expectedVersion': at(next, ['checkpoint', 'version']),
        'confirm': true,
      });
      next = await profile.call<Map<String, Object?>>('checkpoint status', {
        'id': id,
      });
    }
    if (mounted) setState(() => st = next);
  }

  /// The placed AMRAP block the clock stands at, or null.
  Map<String, Object?>? get _block => _current?['type'] == 'amrap'
      ? (_current!['block'] as Map?)?.cast<String, Object?>()
      : null;

  /// Takes the clock back after a finished (or skipped) block, moves past
  /// it and runs on.
  Future<void> _afterBlock() => _guard(() async {
    await _status();
    if (_block == null) return;
    if (!reserved) {
      await profile.write('checkpoint reserve', {
        'id': id,
        'expectedVersion': at(st, ['checkpoint', 'version']),
      });
      await _status();
    }
    await _cmd('action', {
      'action': 'move',
      'toOccurrence': (_current!['index']! as int) + 1,
    });
    await widget.onChanged();
    await _resume();
  });

  Map<String, Object?> get _versions => {
    'id': id,
    'expectedVersion': at(st, ['checkpoint', 'version']),
    'expectedSessionVersion': st!['sessionContentVersion'],
    'expectedClockVersion': _clock['version'],
  };

  Future<void> _cmd(String command, [Map<String, Object?> extra = const {}]) =>
      serial(() async {
        await profile.write('checkpoint $command', {..._versions, ...extra});
        await _status();
      });

  Future<void> _guard(Future<void> Function() f) async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await f();
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resume() async {
    if (clockStatus == 'complete' || _block != null) return;
    final candidate = 'app-${DateTime.now().microsecondsSinceEpoch}';
    await _cmd('action', {'action': 'resume', 'ownerId': candidate});
    startTicking(candidate, _tick);
  }

  Future<void> _tick() async {
    await _cmd('action', {
      'action': 'advance',
      'ownerId': owner,
      'ownerElapsedMilliseconds': takeSample(),
    });
    if (clockStatus == 'boundary') {
      boundaryCue();
      stopTicking();
      await _atBoundary(keepRunning: true);
    } else if (st?['rest'] case {'remainingMilliseconds': 0}) {
      // A timed rest is over: go on to the next part.
      boundaryCue();
      await _pauseHere();
      await _cmd('advance-rest');
      await _resume();
    }
  }

  /// Moves past a boundary whose work is all reviewed, and runs on.
  Future<void> _atBoundary({required bool keepRunning}) async {
    if (at(st, ['boundary', 'canAdvanceReviewed']) == true) {
      await _cmd('advance-boundary');
      await widget.onChanged();
      if (keepRunning && clockStatus != 'complete') await _resume();
    }
  }

  Future<void> _pauseHere() async {
    if (!running) return;
    await _cmd('action', {
      'action': 'pause',
      'ownerId': owner,
      'ownerElapsedMilliseconds': takeSample(),
    });
    stopTicking();
  }

  Future<void> _start() => _guard(() async {
    if (!reserved) {
      await profile.write('checkpoint reserve', {
        'id': id,
        'expectedVersion': at(st, ['checkpoint', 'version']),
      });
      await _status();
    }
    await _resume();
  });

  /// The next part is in the same window (so the clock moves on now) or
  /// there is no window (the same).
  bool get _movesOn {
    final cur = _current;
    final w = _window;
    if (cur == null) return false;
    if (w == null) return true;
    final index = cur['index']! as int;
    if (index + 1 >= _plan.length) return false;
    return _plan[index + 1].id.startsWith('${w['path']}/');
  }

  Future<void> _record(Map<String, Object?> result) => _guard(() async {
    final wasRunning = running;
    await _pauseHere();
    if (_movesOn) {
      await _cmd('review', {
        'action': 'complete',
        'toOccurrence': (_current!['index']! as int) + 1,
        ...result,
      });
    } else {
      await _cmd('complete-current', result);
    }
    await widget.onChanged();
    if (wasRunning) await _resume();
  });

  Future<void> _skipSet() => _guard(() async {
    final wasRunning = running;
    await _pauseHere();
    await _cmd('review', {
      'action': 'skip',
      'confirm': true,
      'toOccurrence': (_current!['index']! as int) + 1,
    });
    await widget.onChanged();
    if (wasRunning) await _resume();
  });

  Map<String, Object?>? get _set {
    final cur = _current;
    if (cur == null || cur['type'] != 'effort') return null;
    for (final s in (widget.session['sets'] as List?) ?? const []) {
      if ((s as Map)['id'] == cur['id']) return s.cast<String, Object?>();
    }
    return null;
  }

  Future<void> _logWhatIDid({required bool expired}) async {
    final set = _set;
    if (set == null) return;
    final actuals = await askActuals(
      context,
      widget.setTitle(set),
      (set['suggested'] as Map?)?.cast<String, Object?>() ?? const {},
    );
    if (actuals == null) return;
    if (expired) {
      await _guard(() async {
        await _cmd('review-expired', {'confirm': true, 'actuals': actuals});
        await widget.onChanged();
        await _atBoundary(keepRunning: true);
      });
    } else {
      await _record({'actuals': actuals});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (st == null) {
      return SectionCard(
        child: problem == null
            ? const LinearProgressIndicator()
            : ProblemText(problem!),
      );
    }
    if (_block case final block? when block['status'] != 'finished') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmrapRunner(
            key: ValueKey('amrap/${block['amrapId']}'),
            sessionId: sessionId,
            block: block,
            slotName: widget.slotName,
            onFinished: _afterBlock,
          ),
          if (problem != null) ProblemText(problem!),
        ],
      );
    }
    final cur = _current;
    final set = _set;
    final done = set != null && set['status'] != 'planned';
    final boundary = clockStatus == 'boundary';
    final recovering = clockStatus == 'running' && !running;
    final left = windowLeft;
    final rest = st!['rest'] as Map?;
    return SectionCard(
      title: s.timedWorkout,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (clockStatus == 'complete')
            Text(s.timedWorkoutDone)
          else ...[
            Text(
              left != null
                  ? clockText(left)
                  : rest != null && rest['remainingMilliseconds'] != null
                  ? clockText(rest['remainingMilliseconds']! as int)
                  : clockText((_clock['elapsedMilliseconds'] as int?) ?? 0),
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700),
            ),
            Muted(
              boundary && at(st, ['boundary', 'canAdvanceReviewed']) == true
                  ? s.nextWindow
                  : boundary
                  ? s.windowTimeUp
                  : rest != null
                  ? s.partRest
                  : set == null
                  ? '${cur?['id'] ?? ''}'
                  : done
                  ? s.windowRecover(widget.setTitle(set))
                  : widget.setTitle(set),
            ),
            const SizedBox(height: 10),
            if (_block != null)
              // The block was finished while this screen was away.
              FilledButton(
                onPressed: busy ? null : _afterBlock,
                child: Text(s.continueAction),
              )
            else if (recovering)
              FilledButton(
                onPressed: busy
                    ? null
                    : () => _guard(() => _cmd('action', {'action': 'recover'})),
                child: Text(s.recoverClock),
              )
            else if (boundary &&
                at(st, ['boundary', 'canAdvanceReviewed']) != true) ...[
              FilledButton(
                onPressed: busy
                    ? null
                    : () => _guard(() async {
                        await _cmd('review-expired', {
                          'confirm': true,
                          'acceptSuggested': true,
                        });
                        await widget.onChanged();
                        await _atBoundary(keepRunning: true);
                      }),
                child: Text(s.doneInTime),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => _logWhatIDid(expired: true),
                child: Text(s.logPartialSet),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => _guard(() async {
                        await _cmd('skip-expired', {'confirm': true});
                        await widget.onChanged();
                        await _atBoundary(keepRunning: true);
                      }),
                child: Text(s.didNotDoIt),
              ),
            ] else if (!reserved ||
                (!running && clockStatus == 'paused' && !boundary))
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : _start,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(reserved ? s.resume : s.startClock),
                  ),
                  if (set != null && !done)
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => _record({'acceptSuggested': true}),
                      child: Text(s.done),
                    ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (set != null && !done) ...[
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => _record({'acceptSuggested': true}),
                      icon: const Icon(Icons.check),
                      label: Text(s.done),
                    ),
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => _logWhatIDid(expired: false),
                      child: Text(s.enterWhatIDid),
                    ),
                    if (_movesOn)
                      TextButton(
                        onPressed: busy ? null : _skipSet,
                        child: Text(s.skipThis),
                      ),
                  ],
                  if (rest?['manual'] == true)
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => _guard(() async {
                              final wasRunning = running;
                              await _pauseHere();
                              await _cmd('advance-rest', {'confirm': true});
                              if (wasRunning) await _resume();
                            }),
                      child: Text(s.continueAction),
                    ),
                  if (running)
                    IconButton(
                      tooltip: s.pause,
                      onPressed: busy ? null : () => _guard(_pauseHere),
                      icon: const Icon(Icons.pause),
                    ),
                ],
              ),
          ],
          if (problem != null) ProblemText(problem!),
        ],
      ),
    );
  }
}
