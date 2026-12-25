import 'errors.dart';
import 'instant.dart';

/// Timers through a day (sit/stand, breaks, lunch): two parts, nested
/// freely. A timer has a name, a length and a chime at its end. A circuit
/// runs its items in order and repeats them, either a number of rounds or
/// until a time has passed. Never a workout: it follows the wall clock, so
/// its chimes are known in advance and nothing needs confirming.
sealed class DayTimerNode {
  const DayTimerNode();
  factory DayTimerNode.fromJson(Object? input, [int depth = 0]) {
    if (depth > 8) invalid('Circuits nest at most 8 deep.');
    final j = jsonObject(input, 'day timer part');
    switch (j['type']) {
      case 'timer':
        checkKeys(j, {'type', 'name', 'seconds', 'chime'});
        final chime = j['chime'] ?? 'bell';
        if (!dayTimerChimes.contains(chime))
          invalid('A chime is ${dayTimerChimes.join(', ')}.');
        return DayTimerStep(
          _name(j['name'], required: true)!,
          _seconds(j['seconds'], 'seconds'),
          chime as String,
        );
      case 'circuit':
        checkKeys(j, {'type', 'name', 'items', 'rounds', 'untilSeconds'});
        final items = [
          for (final i in jsonList(j, 'items'))
            DayTimerNode.fromJson(i, depth + 1),
        ];
        if (items.isEmpty || items.length > 100)
          invalid('A circuit has 1–100 timers or circuits.');
        final rounds = j['rounds'], until = j['untilSeconds'];
        if ((rounds == null) == (until == null))
          invalid('A circuit runs a number of rounds or untilSeconds.');
        if (rounds != null && (rounds is! int || rounds < 1 || rounds > 1000))
          invalid('rounds is from 1 to 1000.');
        return DayTimerCircuit(
          items,
          name: _name(j['name']),
          rounds: rounds as int?,
          untilSeconds: until == null ? null : _seconds(until, 'untilSeconds'),
        );
      default:
        invalid('A day timer part is a timer or a circuit.');
    }
  }
  Map<String, Object?> toJson();
}

/// Sounds at the end of a timer; `none` only shows what comes next.
const dayTimerChimes = ['bell', 'gong', 'bowl', 'none'];

String? _name(Object? v, {bool required = false}) {
  if (v == null && !required) return null;
  if (v is! String || v.trim().isEmpty || v.length > 100)
    invalid('A name is nonempty text of at most 100 characters.');
  return v.trim();
}

int _seconds(Object? v, String label) {
  if (v is! int || v < 1 || v > 86400) invalid('$label is from 1 to 86400.');
  return v;
}

final class DayTimerStep extends DayTimerNode {
  const DayTimerStep(this.name, this.seconds, this.chime);
  final String name;
  final int seconds;
  final String chime;
  @override
  Map<String, Object?> toJson() => {
    'type': 'timer',
    'name': name,
    'seconds': seconds,
    'chime': chime,
  };
}

final class DayTimerCircuit extends DayTimerNode {
  DayTimerCircuit(
    List<DayTimerNode> items, {
    this.name,
    this.rounds,
    this.untilSeconds,
  }) : items = List.unmodifiable(items);
  final List<DayTimerNode> items;
  final String? name;

  /// Ends after this many rounds, or sharply when [untilSeconds] of running
  /// time have passed, cutting off whatever runs inside it.
  final int? rounds, untilSeconds;
  @override
  Map<String, Object?> toJson() => {
    'type': 'circuit',
    'name': ?name,
    'items': [for (final i in items) i.toJson()],
    'rounds': ?rounds,
    'untilSeconds': ?untilSeconds,
  };
}

/// A named day timer: one outer circuit of at most 24 hours and 1000
/// timers when nothing is skipped.
final class DayTimer {
  DayTimer._(this.id, this.name, this.plan);
  factory DayTimer.fromJson(Object? input) {
    final j = jsonObject(input, 'day timer');
    checkKeys(j, {'id', 'name', 'plan'});
    final plan = DayTimerNode.fromJson(j['plan']);
    if (plan is! DayTimerCircuit) invalid('The plan is a circuit.');
    final t = DayTimer._(
      identifier(j, 'id'),
      _name(j['name'], required: true)!,
      plan,
    );
    final all = DayTimerTrace(t, 0, const [])..finish();
    if (all.wall > 86400000) invalid('A day timer lasts at most 24 hours.');
    if (all.segments.length > 1000)
      invalid('A day timer has at most 1000 timers.');
    return t;
  }
  final String id, name;
  final DayTimerCircuit plan;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'plan': plan.toJson(),
  };
}

final class DayTimerRevision {
  DayTimerRevision._(this.number, this.timer);
  factory DayTimerRevision.publish(
    DayTimer timer, {
    DayTimerRevision? previous,
  }) => DayTimerRevision._((previous?.number ?? 0) + 1, timer);
  factory DayTimerRevision.fromJson(Object? input) {
    final j = jsonObject(input, 'day timer revision');
    checkKeys(j, {'schemaVersion', 'revision', 'timer'});
    final n = j['revision'];
    if (j['schemaVersion'] != 1 || n is! int || n < 1)
      invalid('Invalid day timer revision.');
    return DayTimerRevision._(n, DayTimer.fromJson(j['timer']));
  }
  final int number;
  final DayTimer timer;
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'timer': timer.toJson(),
  };
}

/// Something done to a running day timer at an instant.
///
/// * `pause` / `resume`: everything stands still, including the time a
///   circuit has left, so the day ends later;
/// * `skip` with `level`: 0 the current timer, 1 the innermost circuit
///   around it, and so on outward;
/// * `postpone` with `seconds`: lengthens the current timer;
/// * `mute` / `unmute`: time runs on without chimes;
/// * `stop`: ends the day here.
final class DayTimerEvent {
  DayTimerEvent._(this.json, this.at);
  factory DayTimerEvent.fromJson(Object? input) {
    final j = jsonObject(input, 'day timer event');
    final action = j['action'];
    checkKeys(j, {
      'at',
      'action',
      if (action == 'skip') 'level',
      if (action == 'postpone') 'seconds',
    });
    if (!const {
      'pause',
      'resume',
      'skip',
      'postpone',
      'mute',
      'unmute',
      'stop',
    }.contains(action))
      invalid(
        'An action is pause, resume, skip, postpone, mute, unmute or stop.',
      );
    if (action == 'skip') {
      final level = j['level'];
      if (level is! int || level < 0) invalid('level is 0 or more.');
    }
    if (action == 'postpone') _seconds(j['seconds'], 'seconds');
    return DayTimerEvent._(Map.unmodifiable(j), parseInstant(j['at'], 'at'));
  }
  final Map<String, Object?> json;
  final DateTime at;
  String get action => json['action']! as String;
  int get level => json['level']! as int;
  int get seconds => json['seconds']! as int;
}

/// A started day timer: the pinned revision, when it started and what was
/// done to it. Where it stands now follows from these alone.
final class DayTimerRun {
  DayTimerRun._(this.json, this.events);
  factory DayTimerRun.fromJson(Object? input) {
    final j = jsonObject(input, 'day timer run');
    checkKeys(j, {
      'schemaVersion',
      'id',
      'version',
      'timer',
      'startedAt',
      'events',
    });
    if (j['schemaVersion'] != 1) invalid('Invalid day timer run.');
    identifier(j, 'id');
    parseInstant(j['startedAt'], 'startedAt');
    final t = jsonObject(j['timer'], 'timer');
    checkKeys(t, {'id', 'revision'});
    identifier(t, 'id');
    if (t['revision'] is! int || (t['revision']! as int) < 1)
      invalid('A day timer revision is positive.');
    final events = [
      for (final e in jsonList(j, 'events')) DayTimerEvent.fromJson(e),
    ];
    if (events.length > 2000) invalid('A run has at most 2000 events.');
    if (j['version'] != events.length + 1)
      invalid('A run version counts its events.');
    return DayTimerRun._(Map.unmodifiable(j), List.unmodifiable(events));
  }
  final Map<String, Object?> json;
  final List<DayTimerEvent> events;
  String get id => json['id']! as String;
  int get version => json['version']! as int;
  String get timerId => (json['timer']! as Map)['id']! as String;
  int get timerRevision => (json['timer']! as Map)['revision']! as int;
  DateTime get startedAt => parseInstant(json['startedAt'], 'startedAt');
  int get offsetMinutes => parseOffsetMinutes(json['startedAt'], 'startedAt');
  String get date => (json['startedAt']! as String).substring(0, 10);
  Map<String, Object?> toJson() => json;

  DayTimerRun withEvent(Map<String, Object?> event) => DayTimerRun.fromJson({
    ...json,
    'version': version + 1,
    'events': [...json['events']! as List, event],
  });
}

/// One timer as it ran or will run, in wall-clock milliseconds.
final class DayTimerSegment {
  DayTimerSegment._(this.index, this.step, this.round, this.start);
  final int index, start;
  final DayTimerStep step;

  /// Round of the innermost circuit, from 1.
  final int round;
  int? end;

  /// `full`, `cut` (a circuit's time was up), `skipped` or `stopped`.
  String? ending;

  /// Extra time from postponing.
  int postponed = 0;
}

final class _Frame {
  _Frame(this.circuit);
  final DayTimerCircuit circuit;
  int index = 0, round = 1, elapsed = 0;
  int? get left => circuit.untilSeconds == null
      ? null
      : circuit.untilSeconds! * 1000 - elapsed;
}

/// Walks a day timer through its events. [wall] is where the walk stands.
final class DayTimerTrace {
  DayTimerTrace(DayTimer timer, this.wall, List<DayTimerEvent> events) {
    _enter(timer.plan);
    for (final e in events) {
      apply(e);
    }
  }

  int wall;
  final segments = <DayTimerSegment>[];
  final _frames = <_Frame>[];
  int _elapsed = 0, _length = 0;
  bool paused = false, muted = false, stopped = false, done = false;
  int? pausedAt;

  bool get over => done || stopped;
  DayTimerSegment? get current => over ? null : segments.last;
  int get currentLeft => _length - _elapsed;

  /// The circuits around the current timer, outermost first.
  List<({String? name, int round, int? rounds, int? left})> get circuits => [
    for (final f in _frames)
      (
        name: f.circuit.name,
        round: f.round,
        rounds: f.circuit.rounds,
        left: f.left,
      ),
  ];

  void _enter(DayTimerNode node) {
    while (node is DayTimerCircuit) {
      _frames.add(_Frame(node));
      node = node.items.first;
    }
    final step = node as DayTimerStep;
    if (segments.length >= 5000) invalid('A day timer run is too long.');
    _elapsed = 0;
    _length = step.seconds * 1000;
    segments.add(
      DayTimerSegment._(segments.length, step, _frames.last.round, wall),
    );
  }

  void _next() {
    while (_frames.isNotEmpty) {
      final f = _frames.last;
      f.index++;
      if (f.index == f.circuit.items.length) {
        if (f.round == f.circuit.rounds) {
          _frames.removeLast();
          continue;
        }
        f.round++;
        f.index = 0;
      }
      return _enter(f.circuit.items[f.index]);
    }
    done = true;
  }

  void _end(String ending) => segments.last
    ..end = wall
    ..ending = ending;

  /// Runs on to the next boundary, at most [limit] further.
  void _step(int limit) {
    var step = currentLeft < limit ? currentLeft : limit;
    for (final f in _frames) {
      final left = f.left;
      if (left != null && left < step) step = left;
    }
    wall += step;
    _elapsed += step;
    for (final f in _frames) {
      f.elapsed += step;
    }
    final up = _frames.indexWhere((f) => f.left == 0);
    if (up >= 0) {
      _end(currentLeft > 0 ? 'cut' : 'full');
      _frames.length = up;
      _next();
    } else if (currentLeft == 0) {
      _end('full');
      _next();
    }
  }

  /// Runs on to [instant]; a paused or finished run only waits.
  void advanceTo(int instant) {
    if (instant < wall) invalid('Day timer times go forward.');
    while (!over && !paused && wall < instant) {
      _step(instant - wall);
    }
    if (!over) wall = instant;
  }

  /// Runs on to the end, as if nothing more is done to it.
  void finish() {
    paused = false;
    while (!over) {
      _step(1 << 40);
      if (segments.length > 5000) return;
    }
  }

  void apply(DayTimerEvent e) {
    advanceTo(e.at.millisecondsSinceEpoch);
    if (over) invalid('The day timer has ended.');
    switch (e.action) {
      case 'pause':
        if (paused) invalid('The day timer is already paused.');
        paused = true;
        pausedAt = wall;
      case 'resume':
        if (!paused) invalid('The day timer is not paused.');
        paused = false;
        pausedAt = null;
      case 'skip':
        if (e.level > _frames.length)
          invalid('level is from 0 to ${_frames.length} here.');
        _end('skipped');
        _frames.length -= e.level;
        _next();
      case 'postpone':
        _length += e.seconds * 1000;
        if (_length > 86400000) invalid('A timer lasts at most 24 hours.');
        segments.last.postponed += e.seconds;
      case 'mute':
        muted = true;
      case 'unmute':
        muted = false;
      case 'stop':
        _end('stopped');
        stopped = true;
    }
  }
}

const dayTimerPolicy = 'bodytmi-day-timer/1';

/// Where [run] stands at [at], and its remaining timers if nothing more is
/// done to it (when paused: if resumed at [at]).
Map<String, Object?> dayTimerState(
  DayTimerRun run,
  DayTimer timer,
  DateTime at,
) {
  final now = at.millisecondsSinceEpoch;
  DayTimerTrace trace() =>
      DayTimerTrace(timer, run.startedAt.millisecondsSinceEpoch, run.events)
        ..advanceTo(now);
  final t = trace();
  final ahead = trace()..finish();
  String time(int ms) => formatInstant(
    DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    run.offsetMinutes,
  );
  Map<String, Object?> row(DayTimerSegment s) => {
    'index': s.index,
    'name': s.step.name,
    'round': s.round,
    'chime': s.step.chime,
    'startsAt': time(s.start),
    'endsAt': time(s.end!),
    'ending': s.ending,
    if (s.postponed > 0) 'postponedSeconds': s.postponed,
  };
  final current = t.current;
  return {
    'policy': dayTimerPolicy,
    'at': time(now),
    'status': t.stopped
        ? 'stopped'
        : t.done
        ? 'finished'
        : t.paused
        ? 'paused'
        : 'running',
    'muted': t.muted,
    if (current != null) ...{
      'current': {
        ...row(ahead.segments[current.index]),
        'remainingSeconds': _ceil(ahead.segments[current.index].end! - now),
      },
      // Innermost first: the levels a skip can name, from 1.
      'circuits': [
        for (final (i, c) in t.circuits.reversed.indexed)
          {
            'level': i + 1,
            'name': ?c.name,
            'round': c.round,
            'rounds': ?c.rounds,
            if (c.left != null) 'remainingSeconds': _ceil(c.left!),
          },
      ],
      'upcoming': [
        for (final s in ahead.segments.skip(current.index + 1)) row(s),
      ],
    },
    'endsAt': time(ahead.wall),
    'done': [
      for (final s in t.segments)
        if (s.end != null) row(s),
    ],
  };
}

int _ceil(int ms) => (ms + 999) ~/ 1000;

/// Runs pin published revisions and their events follow from the start.
void validateDayTimers(List<DayTimerRevision> timers, List<DayTimerRun> runs) {
  final byKey = {for (final t in timers) '${t.timer.id}/${t.number}': t.timer};
  for (final r in runs) {
    final timer =
        byKey['${r.timerId}/${r.timerRevision}'] ??
        invalid('Day timer run ${r.id} pins an unpublished day timer.');
    DayTimerTrace(timer, r.startedAt.millisecondsSinceEpoch, r.events);
  }
}
