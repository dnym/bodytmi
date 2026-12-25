import 'dart:async';
import 'dart:math';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'journal.dart' show RatingField;
import 'linked_audio.dart';
import 'measure_reminder.dart' show ReminderSheet, routineEnded;
import 'meditation_audio.dart';
import 'profile.dart';
import 'quick_entry.dart' show stamp;
import 'theme.dart';
import 'widgets.dart';

part 'meditation.dart';

/// Opens the Practices screen (from More).
Future<void> openPractices(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PracticesScreen(clock: clock)),
    );

final class _PracticesData {
  _PracticesData(this.practices, this.sessions);
  final List<Map<String, Object?>> practices;
  final List<Map<String, Object?>> sessions;
}

String _phaseLabel(BuildContext context, String id) =>
    S.of(context).practicePhase(id);

/// Keeps a practice's card when the list around it changes.
Key _cardKey(Map<String, Object?> revision) =>
    ValueKey('practice-${at(revision, ['practice', 'id'])}');

/// The ratings a practice asks at [moment] (`before` or `after`).
List<Map<String, Object?>> _ratings(
  Map<String, Object?> practice,
  String moment,
) => [
  for (final r in (practice['ratings'] as List?) ?? const [])
    if ((r as Map)['when'] == moment ||
        r['when'] == 'both' ||
        (r['when'] == null && moment == 'after'))
      r as Map<String, Object?>,
];

final class PracticesScreen extends StatelessWidget {
  const PracticesScreen({super.key, this.clock});
  final DateTime? clock;

  DateTime get _now => clock ?? DateTime.now();

  Future<_PracticesData> _load(ProfileClient p) async {
    final today = DateTime(_now.year, _now.month, _now.day);
    final practices = await p.call<List<Object?>>('practice list');
    final sessions = await p.call<List<Object?>>('practice sessions', {
      'from': isoDate(today.subtract(const Duration(days: 13))),
      'until': isoDate(today.add(const Duration(days: 1))),
    });
    // A session left in progress holds the profile's only clock however
    // long ago it started, so it is always shown.
    final open = await p.call<List<Object?>>('practice sessions', {
      'status': 'active',
    });
    final recent = sessions.cast<Map<String, Object?>>().reversed.toList();
    final listed = {for (final s in recent) s['id']};
    return _PracticesData(practices.cast<Map<String, Object?>>(), [
      for (final s in open.cast<Map<String, Object?>>())
        if (!listed.contains(s['id'])) s,
      ...recent,
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).areaPractices)),
    body: ProfileLoader<_PracticesData>(
      load: _load,
      builder: (context, d) {
        final f = Fmt.of(context);
        final active = d.sessions.where((s) => s['status'] == 'active');
        final hasBox = d.practices.any(
          (p) => at(p, ['practice', 'id']) == 'box-breathing',
        );
        final defined = {
          for (final p in d.practices) at(p, ['practice', 'id']),
        };
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            for (final s in active)
              SectionCard(
                title: S.of(context).inProgressTitle,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _name(
                          S.of(context),
                          d.practices,
                          '${at(s, ['practice', 'id'])}',
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => openPracticeRun(context, '${s['id']}'),
                      child: Text(S.of(context).continueAction),
                    ),
                  ],
                ),
              ),
            for (final r in d.practices)
              if (r['archived'] != true)
                _timerPractices.contains(at(r, ['practice', 'id']))
                    ? _TimerPracticeCard(key: _cardKey(r), revision: r)
                    : _PracticeCard(key: _cardKey(r), revision: r, now: _now),
            for (final id in _timerPractices)
              if (!defined.contains(id)) _AddTimerPracticeCard(id),
            if (!hasBox)
              SectionCard(
                title: S.of(context).boxBreathing,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Muted(S.of(context).boxBreathingNote),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => setUpBoxBreathing(context),
                      child: Text(S.of(context).addBoxBreathing),
                    ),
                  ],
                ),
              ),
            SectionCard(
              title: S.of(context).recentSessions,
              child: d.sessions.isEmpty
                  ? EmptyNote(S.of(context).noPracticeSessions)
                  : Column(
                      children: [
                        for (final s in d.sessions)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _name(
                                          f.s,
                                          d.practices,
                                          '${at(s, ['practice', 'id'])}',
                                        ),
                                      ),
                                      Muted(
                                        '${f.shortDate('${s['startedAt']}'.substring(0, 10))}'
                                        ' · ${f.clock(s['startedAt'])} · '
                                        '${f.s.practiceStatus('${s['status']}')}',
                                      ),
                                    ],
                                  ),
                                ),
                                if (at(s, ['actual', 'milliseconds'])
                                    case final int ms)
                                  Text(
                                    f.minutes((ms / 60000).round()),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (s['status'] != 'active')
                                  PopupMenuButton<String>(
                                    tooltip: f.s.moreOptions,
                                    onSelected: (_) =>
                                        _deleteSession(context, s, d.practices),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(f.s.deleteWorkout),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            if (d.practices.any((r) => r['archived'] == true))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  f.s.archivedItems(
                    d.practices.where((r) => r['archived'] == true).length,
                  ),
                ),
                children: [
                  Muted(f.s.archivedPracticesNote),
                  for (final r in d.practices)
                    if (r['archived'] == true)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _practiceName(
                            f.s,
                            r['practice']! as Map<String, Object?>,
                          ),
                        ),
                        trailing: PracticeMenu(
                          practice: r['practice']! as Map<String, Object?>,
                          archived: true,
                        ),
                      ),
                ],
              ),
          ],
        );
      },
    ),
  );

  static Future<void> _deleteSession(
    BuildContext context,
    Map<String, Object?> session,
    List<Map<String, Object?>> practices,
  ) async {
    final s = S.of(context);
    if (!await confirmDeleteForGood(
          context,
          title: s.deleteItemTitle(
            _name(s, practices, '${at(session, ['practice', 'id'])}'),
          ),
          body: s.deletePracticeSessionBody,
        ) ||
        !context.mounted) {
      return;
    }
    await _practiceWrite(context, 'practice delete-session', {
      'id': session['id'],
      'expectedVersion': session['version'],
      'confirm': true,
    });
  }

  static String _name(S s, List<Map<String, Object?>> practices, String id) {
    for (final p in practices) {
      if (at(p, ['practice', 'id']) == id) {
        return _practiceName(s, p['practice']! as Map<String, Object?>);
      }
    }
    return id;
  }
}

Future<void> _practiceWrite(
  BuildContext context,
  String command,
  Map<String, Object?> fields,
) async {
  try {
    await ProfileScope.of(context).write<Object?>(command, fields);
  } on BodyTmiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

/// ⋮ menu of a practice: archive or restore, and delete (for good, or with
/// its sessions; a practice that routines or goals name is archived only).
final class PracticeMenu extends StatelessWidget {
  const PracticeMenu({
    super.key,
    required this.practice,
    required this.archived,
  });
  final Map<String, Object?> practice;
  final bool archived;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final id = practice['id'];
    Future<void> archive() => _practiceWrite(context, 'practice archive', {
      'practiceId': id,
      'at': isoInstant(DateTime.now()),
    });
    return PopupMenuButton<String>(
      tooltip: s.moreOptions,
      onSelected: (v) async {
        if (v == 'archive') return archive();
        if (v == 'restore') {
          return _practiceWrite(context, 'practice unarchive', {
            'practiceId': id,
          });
        }
        final u = await ProfileScope.of(context)
            .call<Map<String, Object?>>('practice usage', {'practiceId': id});
        if (!context.mounted) return;
        final name = _practiceName(s, practice);
        final usedBy = (u['usedBy'] as List?) ?? const [];
        if (u['activeSession'] == true) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(s.practiceSessionRunning)));
          return;
        }
        if (u['canDelete'] == true) {
          if (await confirmDeleteForGood(
                context,
                title: s.deleteItemTitle(name),
                body: s.unusedRecordBody,
              ) &&
              context.mounted) {
            await _practiceWrite(context, 'practice delete', {
              'practiceId': id,
              'confirm': true,
            });
          }
          return;
        }
        final choice = await askArchiveOrDelete(
          context,
          title: s.deleteItemTitle(name),
          body: usedBy.isNotEmpty
              ? s.practiceUsedBy(usedBy.join(', '))
              : s.practiceLoggedBody(u['sessions'] as int? ?? 0),
          deleteLabel: usedBy.isNotEmpty ? null : s.deleteWithSessions,
          canArchive: !archived,
        );
        if (!context.mounted || choice == null) return;
        if (choice == ArchiveOrDelete.archive) return archive();
        await _practiceWrite(context, 'practice delete', {
          'practiceId': id,
          'confirm': true,
          'withHistory': true,
        });
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: archived ? 'restore' : 'archive',
          child: Text(archived ? s.restoreWorkout : s.archiveWorkout),
        ),
        PopupMenuItem(value: 'delete', child: Text(s.deleteWorkout)),
      ],
    );
  }
}

/// A practice's name; box breathing's stored name is generated in English.
String _practiceName(S s, Map<String, Object?> practice) {
  final ms = at(practice, ['phases', 'phases', 0, 'milliseconds']);
  if (practice['id'] == 'box-breathing' && ms is int) {
    return s.boxBreathingName(ms ~/ 1000);
  }
  if (practice['id'] == meditationId) return s.meditation;
  if (practice['id'] == deepRestId) return s.deepRest;
  return '${practice['name']}';
}

final class _PracticeCard extends StatelessWidget {
  const _PracticeCard({super.key, required this.revision, required this.now});
  final Map<String, Object?> revision;
  final DateTime now;

  Map<String, Object?> get practice =>
      revision['practice']! as Map<String, Object?>;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final seconds = practice['durationSeconds'] as int?;
    final phases = [
      for (final p in (at(practice, ['phases', 'phases']) as List?) ?? const [])
        '${_phaseLabel(context, '${(p as Map)['id']}')} ${Fmt.of(context).number((p['milliseconds'] as int) / 1000, digits: 1)} s',
    ];
    return SectionCard(
      title: f.s.practiceKind('${practice['kind'] ?? 'practice'}'),
      trailing: PracticeMenu(practice: practice, archived: false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _practiceName(f.s, practice),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          Muted(
            [
              seconds == null
                  ? S.of(context).openEnded
                  : f.minutes((seconds / 60).round()),
              if (phases.isNotEmpty) phases.join(' · '),
            ].join(' · '),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _start(context),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(S.of(context).start),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => _log(context),
                child: Text(S.of(context).logWithoutTimer),
              ),
            ],
          ),
          if (practice['id'] == 'box-breathing')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setUpBoxBreathing(context, current: revision),
                icon: const Icon(Icons.tune),
                label: Text(S.of(context).changeTiming),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _start(BuildContext context) => _startFor(context, revision);

  Future<void> _log(BuildContext context) => _logFor(context, revision);

  /// Starts a session of [revision] (asking its before-ratings) and opens
  /// it. [durationSeconds] or [trackId] choose the session's length.
  static Future<void> _startFor(
    BuildContext context,
    Map<String, Object?> revision, {
    int? durationSeconds,
    String? trackId,
    bool openEnded = false,
    bool autoStart = false,
  }) async {
    final practice = revision['practice']! as Map<String, Object?>;
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    Map<String, int>? before;
    final asked = _ratings(practice, 'before');
    if (asked.isNotEmpty) {
      before = await showDialog<Map<String, int>>(
        context: context,
        builder: (_) =>
            _RatingsDialog(title: S.of(context).beforeYouStart, ratings: asked),
      );
      if (before == null) return;
    }
    try {
      final at = DateTime.now();
      final session = await profile.write<Map<String, Object?>>(
        'practice start',
        {
          'id': 'practice-${stamp(at)}',
          'practiceId': practice['id'],
          'revision': revision['revision'],
          'at': isoInstant(at),
          if (before != null && before.isNotEmpty) 'before': before,
          'durationSeconds': ?durationSeconds,
          if (openEnded) 'openEnded': true,
          'trackId': ?trackId,
        },
      );
      // The list may have refreshed meanwhile and dropped this card; a
      // started session is opened all the same.
      if (navigator.mounted) {
        await openPracticeRun(
          navigator.context,
          '${session['id']}',
          autoStart: autoStart,
        );
      }
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  static Future<void> _logFor(
    BuildContext context,
    Map<String, Object?> revision,
  ) async {
    final practice = revision['practice']! as Map<String, Object?>;
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => _MinutesDialog(
        initial: ((practice['durationSeconds'] as int?) ?? 300) ~/ 60,
      ),
    );
    if (minutes == null) return;
    try {
      final at = DateTime.now();
      await profile.write('practice log', {
        'id': 'practice-${stamp(at)}',
        'practiceId': practice['id'],
        'revision': revision['revision'],
        'at': isoInstant(at.subtract(Duration(minutes: minutes))),
        'milliseconds': minutes * 60000,
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.loggedPractice(minutes, _practiceName(s, practice))),
        ),
      );
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

final class _MinutesDialog extends StatefulWidget {
  const _MinutesDialog({required this.initial});
  final int initial;

  @override
  State<_MinutesDialog> createState() => _MinutesDialogState();
}

final class _MinutesDialogState extends State<_MinutesDialog> {
  late final text = TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(S.of(context).logWithoutTimer),
    content: TextField(
      controller: text,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: S.of(context).minutesEndingNow,
        suffixText: 'min',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(S.of(context).cancel),
      ),
      FilledButton(
        onPressed: () {
          final n = int.tryParse(text.text.trim());
          if (n != null && n > 0 && n <= 24 * 60) Navigator.pop(context, n);
        },
        child: Text(S.of(context).log),
      ),
    ],
  );
}

final class _RatingsDialog extends StatefulWidget {
  const _RatingsDialog({required this.title, required this.ratings});
  final String title;
  final List<Map<String, Object?>> ratings;

  @override
  State<_RatingsDialog> createState() => _RatingsDialogState();
}

final class _RatingsDialogState extends State<_RatingsDialog> {
  final values = <String, int>{};

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: _RatingInputs(
        ratings: widget.ratings,
        values: values,
        onChanged: () => setState(() {}),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(S.of(context).cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, Map.of(values)),
        child: Text(S.of(context).continueAction),
      ),
    ],
  );
}

/// Ratings as taps; unrated ones are left out, never defaulted.
final class _RatingInputs extends StatelessWidget {
  const _RatingInputs({
    required this.ratings,
    required this.values,
    required this.onChanged,
  });
  final List<Map<String, Object?>> ratings;
  final Map<String, int> values;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final r in ratings)
        if (r['minimum'] == 0 && r['maximum'] == 10)
          RatingField(
            label: _ratingLabel(S.of(context), r),
            anchors: (S.of(context).low, S.of(context).high),
            value: values['${r['id']}'],
            onChanged: (v) {
              values['${r['id']}'] = v;
              onChanged();
            },
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_ratingLabel(S.of(context), r)),
              Wrap(
                spacing: 6,
                children: [
                  for (
                    var v = r['minimum']! as int;
                    v <= (r['maximum']! as int);
                    v++
                  )
                    ChoiceChip(
                      label: Text('$v'),
                      selected: values['${r['id']}'] == v,
                      onSelected: (_) {
                        values['${r['id']}'] = v;
                        onChanged();
                      },
                    ),
                ],
              ),
            ],
          ),
    ],
  );
}

Future<void> openPracticeRun(
  BuildContext context,
  String sessionId, {
  bool autoStart = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        PracticeRunScreen(sessionId: sessionId, autoStart: autoStart),
  ),
);

/// Runs one practice session in the foreground. The clock is the profile's
/// single timing clock: it is resumed with a fresh owner, sampled from a
/// monotonic stopwatch about once a second, and paused when the app leaves
/// the screen, unless a guided track plays: that goes on with the screen off
/// and sets the clock when the app is back. Phases are shown from the clock's own tempo state, animated
/// between samples. Reaching the duration ends the clock; confirming records
/// the session with its after-ratings.
final class PracticeRunScreen extends StatefulWidget {
  const PracticeRunScreen({
    super.key,
    required this.sessionId,
    this.autoStart = false,
  });
  final String sessionId;

  /// Starts the clock as soon as the session is shown (meditation: tap a
  /// duration and settle in).
  final bool autoStart;

  @override
  State<PracticeRunScreen> createState() => _PracticeRunScreenState();
}

final class _PracticeRunScreenState extends State<PracticeRunScreen>
    with WidgetsBindingObserver {
  Map<String, Object?>? session;
  Map<String, Object?>? practice;
  Map<String, Object?>? clock;
  bool recover = false;
  Object? error;
  String? owner;
  final _watch = Stopwatch();
  int _sampledAt = 0;

  /// Elapsed time last reported for this owner, and the clock time it
  /// started from.
  int _sent = 0;
  int _base = 0;

  /// Total clock time (preparation and effort) at the last sample.
  int _sampledTotal = 0;

  // Meditation sound: the practice's bells ring, or the guided track the
  // session chose plays. While a track plays it is the clock: it goes on
  // with the screen off or the app locked, so its position, not this
  // screen's stopwatch, says how far the session got.
  String? _trackFile;
  String? _trackTitle;
  bool _trackPlaying = false;
  bool _trackFailed = false;

  /// Away from the screen with a track playing: nothing is written (the
  /// profile may be locked) until the app is back.
  bool _away = false;
  bool _stopping = false;
  bool _checking = false;
  int _checkedAt = 0;
  int _lastEffort = 0;
  bool _autoStarted = false;

  /// Saved by itself at the planned time; ratings may still be added.
  bool _saved = false;
  Timer? _ticker;
  bool _sending = false;
  String? _lastPhase;
  final after = <String, int>{};
  final notes = TextEditingController();
  bool busy = false;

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
    if (session == null && error == null) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    notes.dispose();
    if (_running) _pause();
    meditationAudio.stopLong(_tag);
    meditationAudio.keepScreenOn(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (_running && _trackPlaying) {
        _away = true;
      } else if (_running) {
        _pause();
      }
    } else if (state == AppLifecycleState.resumed) {
      _away = false;
    }
  }

  String get _tag => 'practice:${widget.sessionId}';

  /// Clock time (settling in included) at the track's position.
  int _trackTotal(LongAudio t) {
    final total = _total;
    final position = t.positionMilliseconds;
    // The planned length is the file's, rounded to whole seconds.
    final whole =
        t.state == 'ended' && total != null && total - position < 2000;
    return _preparation + (whole ? max(total, position) : position);
  }

  bool get _running => clock?['status'] == 'running' && owner != null;

  Future<void> _load() async {
    try {
      final s = await profile.call<Map<String, Object?>>('practice session', {
        'id': widget.sessionId,
      });
      final p = await profile.call<Map<String, Object?>>('practice show', {
        'practiceId': at(s, ['practice', 'id']),
        'revision': at(s, ['practice', 'revision']),
      });
      if (!mounted) return;
      final track = s['trackId'];
      setState(() {
        session = s;
        practice = p['practice'] as Map<String, Object?>?;
        final chosen = [
          for (final t in (practice?['playlist'] as List?) ?? const <Object?>[])
            if (track != null && (t as Map)['id'] == track) t,
        ].firstOrNull;
        _trackFile = chosen?['file'] as String?;
        _trackTitle = chosen?['title'] as String?;
        clock = s['clock'] as Map<String, Object?>?;
        // A clock found running belongs to an earlier, stopped app: its
        // owner is gone, so it needs explicit recovery.
        recover =
            s['requiresRecovery'] == true ||
            at(s, ['clock', 'status']) == 'running';
      });
      if (recover) await _recoverFromTrack();
      await _saveIfDone();
      if (widget.autoStart &&
          !_autoStarted &&
          !recover &&
          at(s, ['clock', 'status']) == 'paused' &&
          at(s, ['clock', 'elapsedMilliseconds']) == 0) {
        _autoStarted = true;
        await _resume();
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// Resumes the clock; [attach] when the track already plays (resumed from
  /// the lock screen).
  Future<void> _resume({bool attach = false}) async {
    final c = clock!;
    owner =
        'app-${Random.secure().nextInt(1 << 32).toRadixString(16)}-'
        '${DateTime.now().microsecondsSinceEpoch}';
    try {
      final next = await profile.call<Map<String, Object?>>('timer resume', {
        'id': c['id'],
        'expectedVersion': c['version'],
        'ownerId': owner,
        'at': isoInstant(DateTime.now()),
      });
      _watch
        ..reset()
        ..start();
      _sampledAt = 0;
      _sent = 0;
      _sampledTotal = next['elapsedMilliseconds'] as int? ?? 0;
      _base = _sampledTotal;
      _lastEffort = next['effortElapsedMilliseconds'] as int? ?? 0;
      if (_trackFile == null || _trackFailed) {
        meditationAudio.keepScreenOn(true);
      }
      if (attach) _trackPlaying = true;
      if (mounted) setState(() => clock = next);
      if (!attach) await _startTrack();
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _tick(),
      );
    } on BodyTmiException catch (e) {
      owner = null;
      _show(e.message);
    }
  }

  void _tick() {
    if (!mounted || _away) return;
    if (!_running) _followTrack();
    if (_running &&
        !_sending &&
        _watch.elapsedMilliseconds - _sampledAt >= 1000) {
      _sample('advance');
    }
    if (_running) _sound();
    final phase = _phase()?.$1;
    if (phase != null && phase != _lastPhase) {
      if (_lastPhase != null) HapticFeedback.mediumImpact();
      _lastPhase = phase;
    }
    setState(() {});
  }

  Future<void> _sample(String action) async {
    final c = clock!;
    _sending = true;
    try {
      var watch = _watch.elapsedMilliseconds;
      var elapsed = _sent + watch - _sampledAt;
      if (_trackPlaying) {
        final t = await meditationAudio.longStatus();
        watch = _watch.elapsedMilliseconds;
        if (t != null && t.tag == _tag) {
          elapsed = max(_sent, _trackTotal(t) - _base);
          final reached =
              _total != null && _base + elapsed >= _preparation + _total!;
          if (reached) {
            action = 'advance';
          } else if (t.state != 'playing' && t.state != 'starting') {
            action = 'pause'; // Paused or stopped from the lock screen.
          }
        } else {
          // Other audio took over: nothing past the last reading is known.
          elapsed = _sent;
          action = 'pause';
        }
      }
      final step = await profile.call<Map<String, Object?>>('timer $action', {
        'id': c['id'],
        'expectedVersion': c['version'],
        'ownerId': owner,
        'elapsedMilliseconds': elapsed,
        'at': isoInstant(DateTime.now()),
      });
      final next = (step['timer'] ?? step) as Map<String, Object?>;
      _sampledAt = watch;
      _sent = elapsed;
      _sampledTotal = next['elapsedMilliseconds'] as int? ?? 0;
      if (next['status'] != 'running') {
        _watch.stop();
        owner = null;
        await _stopTrack(pauseOnly: next['status'] == 'paused');
        meditationAudio.keepScreenOn(false);
        if (next['status'] == 'awaitingConfirmation') {
          if (practice?['saveWhenDone'] != true) HapticFeedback.heavyImpact();
          if (next['termination'] == 'target') _ring(_sounds['end']);
        }
      }
      if (mounted) setState(() => clock = next);
      await _saveIfDone();
    } on BodyTmiException catch (e) {
      _show(e.message);
    } finally {
      _sending = false;
    }
    if (!mounted) return;
  }

  Future<void> _pause() async {
    while (_sending) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    _stopping = true;
    try {
      if (_running) await _sample('pause');
      _watch.stop();
      owner = null;
      if (clock?['status'] == 'paused') await _stopTrack(pauseOnly: true);
    } finally {
      _stopping = false;
    }
    meditationAudio.keepScreenOn(false);
  }

  /// The practice's bells; a guided session plays only its track.
  Map<String, Object?> get _sounds => session?['trackId'] != null
      ? const {}
      : (practice?['sounds'] as Map<String, Object?>?) ?? const {};

  Future<void> _ring(Object? sound) async {
    final file = await soundFile(sound as Map<String, Object?>?);
    if (file != null) await meditationAudio.play('bell', file);
  }

  Future<void> _stopTrack({required bool pauseOnly}) async {
    if (_trackFile == null) return;
    _trackPlaying = false;
    await (pauseOnly
        ? meditationAudio.pauseLong(_tag)
        : meditationAudio.stopLong(_tag));
  }

  /// Starts the guided track where the clock is, after any settling in.
  Future<void> _startTrack() async {
    final file = _trackFile;
    if (file == null || _trackFailed) return;
    final total = _totalNow;
    final ok = await meditationAudio.startLong(
      _tag,
      file,
      title: _trackTitle ?? '',
      positionMilliseconds: max(0, total - _preparation),
      delayMilliseconds: max(0, _preparation - total),
    );
    if (!mounted) {
      if (ok) await meditationAudio.stopLong(_tag);
      return;
    }
    if (ok && _running) {
      _trackPlaying = true;
    } else if (ok) {
      await meditationAudio.pauseLong(_tag);
    } else {
      _trackFailed = true;
      meditationAudio.keepScreenOn(_running);
      _show(S.of(context).audioUnplayable);
    }
  }

  /// With the clock paused: a track resumed from the lock screen resumes
  /// the clock too.
  Future<void> _followTrack() async {
    if (_trackFile == null || _stopping || _sending || _checking || busy) {
      return;
    }
    if (clock?['status'] != 'paused' || recover) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _checkedAt < 1000) return;
    _checkedAt = now;
    _checking = true;
    try {
      final t = await meditationAudio.longStatus();
      if (!mounted || _stopping || _running) return;
      if (t?.tag == _tag && t?.state == 'playing') await _resume(attach: true);
    } finally {
      _checking = false;
    }
  }

  /// Bells at the start of effort time (after settling in) and at each
  /// interval. Ticks follow the clock estimate, so a pause stops them and a
  /// resume picks up where the clock is.
  void _sound() {
    final effort = _effortNow;
    final before = _lastEffort;
    _lastEffort = effort;
    if (before == 0 && effort > 0) _ring(_sounds['start']);
    final interval = _sounds['interval'] as Map?;
    final every = (interval?['everySeconds'] as int?) ?? 0;
    final total = _total;
    if (every > 0) {
      final ms = every * 1000;
      final mark = effort ~/ ms * ms;
      if (mark > before && mark > 0 && (total == null || mark < total)) {
        _ring(interval!['sound']);
      }
    }
  }

  Future<void> _endNow() async {
    await _pause();
    try {
      final next = await profile.call<Map<String, Object?>>('practice end', {
        'id': widget.sessionId,
        'at': isoInstant(DateTime.now()),
      });
      await _stopTrack(pauseOnly: false);
      setState(() => clock = next);
    } on BodyTmiException catch (e) {
      _show(e.message);
    }
  }

  Future<void> _recover() async {
    try {
      final next = await profile.call<Map<String, Object?>>(
        'practice recover',
        {'id': widget.sessionId, 'at': isoInstant(DateTime.now())},
      );
      setState(() {
        clock = next;
        recover = false;
      });
    } on BodyTmiException catch (e) {
      _show(e.message);
    }
  }

  /// A practice that saves itself is saved once its time is up; nothing
  /// needs answering.
  Future<void> _saveIfDone() async {
    if (_saved ||
        practice?['saveWhenDone'] != true ||
        clock?['status'] != 'awaitingConfirmation' ||
        clock?['termination'] != 'target') {
      return;
    }
    final s = await profile.write<Map<String, Object?>>(
      'practice save-if-done',
      {'id': widget.sessionId, 'at': isoInstant(DateTime.now())},
    );
    if (mounted && s['status'] == 'confirmed') setState(() => _saved = true);
  }

  /// The app stopped while its recording played (closed by the phone, for
  /// example overnight): the player's own last position says how far it
  /// got, so the time is not lost.
  Future<void> _recoverFromTrack() async {
    if (_trackFile == null) return;
    final t = await meditationAudio.longStatus();
    if (t == null || t.tag != _tag || !mounted) return;
    final missing =
        _trackTotal(t) - (clock?['elapsedMilliseconds'] as int? ?? 0);
    if (missing <= 0) return;
    final next = await profile.call<Map<String, Object?>>('practice recover', {
      'id': widget.sessionId,
      'at': isoInstant(DateTime.now()),
      'adjustmentMilliseconds': missing,
    });
    if (!mounted) return;
    setState(() {
      clock = next;
      recover = false;
    });
    // Still playing: go on from there.
    if (t.state == 'playing' && next['status'] == 'paused') {
      await _resume(attach: true);
    }
  }

  Future<void> _confirm() async {
    if (_saved && after.isEmpty && notes.text.trim().isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => busy = true);
    try {
      final s = await profile.call<Map<String, Object?>>('practice session', {
        'id': widget.sessionId,
      });
      await profile.write(_saved ? 'practice rate' : 'practice confirm', {
        'id': widget.sessionId,
        'expectedVersion': s['version'],
        if (!_saved) 'at': isoInstant(DateTime.now()),
        if (after.isNotEmpty) 'after': after,
        if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } on BodyTmiException catch (e) {
      _show(e.message);
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _abandon() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.of(context).abandonTitle),
        content: Text(S.of(context).nothingRecorded),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.of(context).keepGoing),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.of(context).abandon),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _pause();
    try {
      final s = await profile.call<Map<String, Object?>>('practice session', {
        'id': widget.sessionId,
      });
      await profile.write('practice abandon', {
        'id': widget.sessionId,
        'expectedVersion': s['version'],
        'confirm': true,
      });
      await _stopTrack(pauseOnly: false);
      if (mounted) Navigator.pop(context);
    } on BodyTmiException catch (e) {
      _show(e.message);
    }
  }

  void _show(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  int get _preparation =>
      at(clock, ['plan', 'preparationMilliseconds']) as int? ?? 0;

  /// Clock time now (preparation included): the last sample plus the
  /// stopwatch since it.
  int get _totalNow => _running
      ? _sampledTotal + (_watch.elapsedMilliseconds - _sampledAt)
      : (clock?['elapsedMilliseconds'] as int? ?? 0);

  /// Preparation (settling in) left now; 0 once effort time runs.
  int get _settlingLeft => clock?['phase'] == 'preparation' || _running
      ? max(0, _preparation - _totalNow)
      : 0;

  /// Effort time now.
  int get _effortNow => _running
      ? max(0, _totalNow - _preparation)
      : (clock?['effortElapsedMilliseconds'] as int? ?? 0);

  int get _elapsed => _effortNow;

  int? get _total => at(clock, ['plan', 'effortMilliseconds']) as int?;

  /// The current phase id and milliseconds left in it, from the clock's
  /// tempo plan.
  (String, int)? _phase() {
    final phases =
        (at(clock, ['plan', 'tempo', 'phases']) as List?) ?? const [];
    if (phases.isEmpty) return null;
    final lengths = [for (final p in phases) (p as Map)['milliseconds'] as int];
    final cycle = lengths.reduce((a, b) => a + b);
    var t = _elapsed % cycle;
    for (var i = 0; i < phases.length; i++) {
      if (t < lengths[i]) {
        return ('${(phases[i] as Map)['id']}', lengths[i] - t);
      }
      t -= lengths[i];
    }
    return null;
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
    if (session == null || clock == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final status = '${clock!['status']}';
    final done = status == 'awaitingConfirmation';
    final total = _total;
    final elapsed = min(_elapsed, total ?? _elapsed);
    final settling = done ? 0 : _settlingLeft;
    final phase = settling > 0 ? null : _phase();
    final scheme = Theme.of(context).colorScheme;
    final track = [
      for (final t in (practice?['playlist'] as List?) ?? const <Object?>[])
        if ((t as Map)['id'] == session!['trackId']) '${t['title']}',
    ].firstOrNull;
    String mmss(int ms) {
      final s = (ms / 1000).ceil();
      return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          practice == null
              ? S.of(context).practice
              : _practiceName(S.of(context), practice!),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (recover)
            SectionCard(
              title: S.of(context).interrupted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Muted(S.of(context).interruptedNote),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _recover,
                    child: Text(S.of(context).recover),
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 260,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 240,
                  height: 240,
                  child: CircularProgressIndicator(
                    value: total == null || total == 0 ? null : elapsed / total,
                    strokeWidth: 10,
                    backgroundColor: AppColors.of(context).line,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      done
                          ? S.of(context).done
                          : settling > 0
                          ? S.of(context).settleIn
                          : phase == null
                          ? mmss(elapsed)
                          : _phaseLabel(context, phase.$1),
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (settling > 0 || (phase != null && !done))
                      Text(
                        '${((settling > 0 ? settling : phase!.$2) / 1000).ceil()}',
                        style: TextStyle(fontSize: 48, color: scheme.primary),
                      ),
                    Muted(
                      total == null
                          ? S.of(context).soFar(mmss(elapsed))
                          : S.of(context).left(mmss(max(0, total - elapsed))),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (track != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.headphones, size: 18),
                const SizedBox(width: 8),
                Flexible(child: Text(track, overflow: TextOverflow.ellipsis)),
              ],
            ),
          const SizedBox(height: 16),
          if (done) ...[
            if (_saved) ...[
              Muted(S.of(context).savedByItself, align: TextAlign.center),
              const SizedBox(height: 12),
            ],
            _RatingInputs(
              ratings: practice == null
                  ? const []
                  : _ratings(practice!, 'after'),
              values: after,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              onChanged: (_) => setState(() {}),
              maxLines: 2,
              decoration: InputDecoration(
                labelText: S.of(context).notesOptional,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : _confirm,
              child: Text(
                !_saved
                    ? S.of(context).saveTime(mmss(elapsed))
                    : after.isEmpty && notes.text.trim().isEmpty
                    ? S.of(context).close
                    : S.of(context).save,
              ),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: recover
                  ? null
                  : _running
                  ? _pause
                  : _resume,
              icon: Icon(_running ? Icons.pause : Icons.play_arrow),
              label: Text(
                _running
                    ? S.of(context).pause
                    : elapsed == 0
                    ? S.of(context).start
                    : S.of(context).resume,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: recover || elapsed == 0 ? null : _endNow,
              child: Text(S.of(context).endNow),
            ),
            TextButton(onPressed: _abandon, child: Text(S.of(context).abandon)),
            Muted(
              _trackFile == null || _trackFailed
                  ? S.of(context).screenStaysOn
                  : S.of(context).trackKeepsPlaying,
              align: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Adds box breathing, or with [current] (its latest revision) publishes
/// new timing as its next revision; past sessions keep theirs.
Future<void> setUpBoxBreathing(
  BuildContext context, {
  Map<String, Object?>? current,
}) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final phases = (at(current, ['practice', 'phases', 'phases']) as List?) ?? [];
  final chosen = await showDialog<(int, int)>(
    context: context,
    builder: (_) => _BoxTimingDialog(
      seconds: phases.isEmpty
          ? 4
          : ((phases.first as Map)['milliseconds'] as int) ~/ 1000,
      minutes:
          ((at(current, ['practice', 'durationSeconds']) as int?) ?? 300) ~/ 60,
    ),
  );
  if (chosen == null) return;
  try {
    await profile.write('practice box-breathing', {
      'secondsPerSide': chosen.$1,
      'durationSeconds': chosen.$2 * 60,
      'expectedRevision': current?['revision'] ?? 0,
    });
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

final class _BoxTimingDialog extends StatefulWidget {
  const _BoxTimingDialog({required this.seconds, required this.minutes});
  final int seconds, minutes;

  @override
  State<_BoxTimingDialog> createState() => _BoxTimingDialogState();
}

final class _BoxTimingDialogState extends State<_BoxTimingDialog> {
  late int seconds = widget.seconds.clamp(2, 20);
  late int minutes = widget.minutes.clamp(1, 60);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(S.of(context).boxBreathing),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.of(context).secondsPerSide(seconds)),
        Slider(
          key: const ValueKey('box-seconds'),
          value: seconds.toDouble(),
          min: 2,
          max: 20,
          divisions: 18,
          label: '$seconds s',
          onChanged: (v) => setState(() => seconds = v.round()),
        ),
        Text('$minutes min'),
        Slider(
          key: const ValueKey('box-minutes'),
          value: minutes.toDouble(),
          min: 1,
          max: 60,
          divisions: 59,
          label: '$minutes min',
          onChanged: (v) => setState(() => minutes = v.round()),
        ),
        Muted(S.of(context).boxSetupNote),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(S.of(context).cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (seconds, minutes)),
        child: Text(S.of(context).save),
      ),
    ],
  );
}
