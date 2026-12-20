import 'dart:async';
import 'dart:math';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'profile.dart';

/// Drives one persisted timing clock (a rest or a timed set) from the app,
/// as `timer run` does in the CLI: a fresh owner per resume, cumulative
/// monotonic stopwatch samples about once a second, and an explicit pause
/// whenever the app stops showing it. Wall-clock time is never elapsed
/// input. A clock found running without this app owning it (an earlier app
/// stopped) is recovered by freezing at its last checkpoint.
final class SetClock extends ChangeNotifier {
  SetClock(this.profile, Map<String, Object?> clock) : _clock = clock;

  final ProfileClient profile;
  Map<String, Object?> _clock;
  String? _owner;
  final _watch = Stopwatch();
  int _sampledAt = 0;
  int _sampledElapsed = 0;
  bool _sending = false;
  Timer? _ticker;
  bool _disposed = false;

  /// Called once the clock stops by itself (rest done, effort awaiting
  /// confirmation) or was stopped by a sample.
  void Function(Map<String, Object?> clock)? onStopped;

  Map<String, Object?> get clock => _clock;
  String get id => '${_clock['id']}';
  String get status => '${_clock['status']}';
  bool get running => status == 'running' && _owner != null;

  /// Running in storage but not owned here: needs recovery first.
  bool get orphaned => status == 'running' && _owner == null;

  Map<String, Object?> get plan =>
      (_clock['plan'] as Map<String, Object?>?) ?? const {};

  /// Total planned milliseconds (preparation, effort and rest), or null for
  /// an open-ended effort.
  int? get total {
    if (plan['openEnded'] == true) return null;
    return (plan['preparationMilliseconds'] as int? ?? 0) +
        (plan['effortMilliseconds'] as int? ?? 0) +
        (plan['restMilliseconds'] as int? ?? 0);
  }

  /// A timed set whose clock counts on past its target until it is ended.
  bool get overruns =>
      plan['overrun'] == 'continue' &&
      plan['openEnded'] != true &&
      plan['restOnly'] != true;

  /// Milliseconds of effort so far (after any preparation).
  int get effortElapsed =>
      max(0, elapsed - (plan['preparationMilliseconds'] as int? ?? 0));

  /// The top of the range the set works through (effort milliseconds), if
  /// any; read at each tick because it may be known only later.
  int? Function()? top;

  /// Called once when an overrunning set reaches [top].
  void Function()? onTop;
  bool _toldTop = false;

  /// Whether an overrunning set has reached the top of its range.
  bool get pastTop {
    final t = top?.call();
    return overruns && t != null && effortElapsed >= t;
  }

  /// Whether an overrunning set has reached its target.
  bool get pastTarget =>
      overruns && effortElapsed >= (plan['effortMilliseconds'] as int? ?? 0);

  /// Clock time now: the last sample plus the stopwatch since it.
  int get elapsed => running
      ? _sampledElapsed + (_watch.elapsedMilliseconds - _sampledAt)
      : (_clock['elapsedMilliseconds'] as int? ?? 0);

  int? get remaining {
    final t = total;
    if (t == null) return null;
    return max(0, t - elapsed);
  }

  /// The phase now (preparation, effort, rest), from the plan and elapsed.
  String get phase {
    if (status != 'running' && status != 'paused') return status;
    final prep = plan['preparationMilliseconds'] as int? ?? 0;
    final effort = plan['effortMilliseconds'] as int? ?? 0;
    final e = elapsed;
    if (plan['restOnly'] == true) return 'rest';
    if (e < prep) return 'preparation';
    if (plan['openEnded'] == true || overruns || e < prep + effort) {
      return 'effort';
    }
    return 'rest';
  }

  String _at() => isoInstant(DateTime.now());

  bool _starting = false;

  Future<void> start() async {
    _starting = true;
    try {
      await _start();
    } finally {
      _starting = false;
    }
  }

  Future<void> _start() async {
    if (orphaned) {
      _clock = await profile.call<Map<String, Object?>>('timer recover', {
        'id': id,
        'expectedVersion': _clock['version'],
        'mode': 'freeze',
        'at': _at(),
      });
    }
    if (status != 'paused') return;
    final owner =
        'app-${Random.secure().nextInt(1 << 32).toRadixString(16)}-'
        '${DateTime.now().microsecondsSinceEpoch}';
    _clock = await profile.call<Map<String, Object?>>('timer resume', {
      'id': id,
      'expectedVersion': _clock['version'],
      'ownerId': owner,
      'at': _at(),
    });
    _owner = owner;
    _watch
      ..reset()
      ..start();
    _sampledAt = 0;
    _sampledElapsed = _clock['elapsedMilliseconds'] as int? ?? 0;
    _ticker ??= Timer.periodic(const Duration(milliseconds: 200), (_) {
      _tick();
    });
    _notify();
  }

  int? _lastTempo;
  bool _wasPast = false;

  /// The tempo phase now: (index, phase id, milliseconds left in it), or
  /// null without a tempo or outside the effort.
  (int, String, int)? get tempoPhase {
    final phases = (at(plan, ['tempo', 'phases']) as List?) ?? const [];
    if (phases.isEmpty || phase != 'effort') return null;
    final prep = plan['preparationMilliseconds'] as int? ?? 0;
    final ms = [for (final p in phases) (p as Map)['milliseconds']! as int];
    final cycle = ms.fold<int>(0, (a, b) => a + b);
    var pos = (elapsed - prep) % cycle;
    for (var i = 0; i < ms.length; i++) {
      if (pos < ms[i]) return (i, '${(phases[i] as Map)['id']}', ms[i] - pos);
      pos -= ms[i];
    }
    return null;
  }

  /// Ends an open-ended effort (rep sets on a tempo clock); the clock then
  /// awaits review like a timed set that ran out.
  Future<void> endEffort() async {
    while (_starting) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await pause();
    // Read the saved clock: the screen may have re-attached it meanwhile.
    _clock = await profile.call<Map<String, Object?>>('timer show', {'id': id});
    _clock = await profile.call<Map<String, Object?>>('timer end-effort', {
      'id': id,
      'expectedVersion': _clock['version'],
      'at': _at(),
    });
    onStopped?.call(_clock);
    _notify();
  }

  void _tick() {
    if (!running) return;
    final tempo = tempoPhase?.$1;
    if (tempo != null && _lastTempo != null && tempo != _lastTempo) {
      HapticFeedback.selectionClick();
    }
    _lastTempo = tempo;
    // The target of a set that counts on: a cue, and the clock keeps going.
    if (pastTarget != _wasPast) {
      if (pastTarget) HapticFeedback.heavyImpact();
      _wasPast = pastTarget;
    }
    if (pastTop && !_toldTop) {
      _toldTop = true;
      onTop?.call();
    }
    final due =
        _watch.elapsedMilliseconds - _sampledAt >= 1000 ||
        (remaining != null && remaining == 0);
    if (due && !_sending) _sample('advance');
    _notify();
  }

  Future<void> _sample(String action) async {
    if (_owner == null) return;
    _sending = true;
    final ms = _watch.elapsedMilliseconds;
    try {
      final step = await profile.call<Map<String, Object?>>('timer $action', {
        'id': id,
        'expectedVersion': _clock['version'],
        'ownerId': _owner,
        'elapsedMilliseconds': ms,
        'at': _at(),
      });
      _clock = (step['timer'] ?? step) as Map<String, Object?>;
      _sampledAt = ms;
      _sampledElapsed = _clock['elapsedMilliseconds'] as int? ?? 0;
      if (status != 'running') {
        _watch.stop();
        _owner = null;
        if (action == 'advance') onStopped?.call(_clock);
      }
    } on BodyTmiException {
      // A conflict means another owner or a newer state: stop driving.
      _watch.stop();
      _owner = null;
    } finally {
      _sending = false;
      _notify();
    }
  }

  /// Pauses and saves the elapsed time; a no-op when not running here.
  Future<void> pause() async {
    while (_sending) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (running) await _sample('pause');
    _watch.stop();
    _owner = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}

/// `1:05` from milliseconds.
String countdown(int ms) {
  final s = (ms / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
