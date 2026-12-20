import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'format.dart';
import 'gym_start.dart';
import 'help.dart';
import 'history.dart';
import 'muscle_sets.dart';
import 'imported_session.dart';
import 'l10n/strings.dart';
import 'program_start.dart';
import 'profile.dart';
import 'session.dart';
import 'widgets.dart';

final class _TrainData {
  _TrainData(
    this.next,
    this.history,
    this.gymNames,
    this.names,
    this.paused,
    this.finished,
  );

  /// Ended or completed runs: kept with their history, or deleted.
  final List<Map<String, Object?>> finished;

  /// Paused runs: shown so they can be resumed or ended.
  final List<Map<String, Object?>> paused;
  final Map<String, String> gymNames;
  final CatalogNames names;
  final List<
    ({
      Map<String, Object?> run,
      Map<String, Object?> day,
      Map<String, Object?>? workout,
    })
  >
  next;
  final List<Map<String, Object?>> history;
}

/// The Train tab: the next workout of each active program and recent
/// finished sessions. Logging a session comes in the next increment.
final class TrainScreen extends StatelessWidget {
  const TrainScreen({super.key});

  static Future<_TrainData> _load(ProfileClient p) async {
    final next =
        <
          ({
            Map<String, Object?> run,
            Map<String, Object?> day,
            Map<String, Object?>? workout,
          })
        >[];
    for (final run in await p.call<List<Object?>>('run list', {
      'status': 'active',
    })) {
      final r = run! as Map<String, Object?>;
      final schedule = await p.call<Map<String, Object?>>('run schedule', {
        'runId': r['id'],
        'count': 1,
      });
      final day = at(schedule, ['days', 0, 'day']) as Map<String, Object?>?;
      if (day == null) continue;
      final revision = await p.call<Map<String, Object?>>('store revision', {
        'templateId': day['templateId'],
        'revision': day['revision'],
      });
      next.add((
        run: r,
        day: day,
        workout: await _progressed(
          p,
          revision['definition'] as Map<String, Object?>?,
          day,
          '${r['id']}',
        ),
      ));
    }
    String when(Map<String, Object?> s) => '${s['startedAt'] ?? s['date']}';
    final history = [
      for (final s in await p.call<List<Object?>>('store history'))
        if ((s! as Map)['status'] == 'finalized') s as Map<String, Object?>,
      ...await importedWorkouts(p),
    ]..sort((a, b) => when(b).compareTo(when(a)));
    final gymNames = <String, String>{
      for (final r in await p.call<List<Object?>>('gym list'))
        '${at(r, ['gym', 'id'])}':
            '${at(r, ['gym', 'name']) ?? at(r, ['gym', 'id'])}',
    };
    return _TrainData(
      next,
      history,
      gymNames,
      await CatalogNames.load(p),
      [
        for (final r in await p.call<List<Object?>>('run list', {
          'status': 'paused',
        }))
          r! as Map<String, Object?>,
      ],
      [
        for (final r in (await p.call<List<Object?>>(
          'run list',
        )).cast<Map<String, Object?>>())
          if (r['status'] == 'ended' || r['status'] == 'completed') r,
      ],
    );
  }

  /// The workout with each progressing slot's targets replaced by what its
  /// accepted progression prescribes next (the first working set).
  static Future<Map<String, Object?>?> _progressed(
    ProfileClient p,
    Map<String, Object?>? workout,
    Map<String, Object?> day,
    String runId,
  ) async {
    if (workout == null) return null;
    final slots = <Object?>[];
    for (final slot in (workout['slots'] as List?) ?? const []) {
      final s = slot as Map<String, Object?>;
      Map<String, Object?>? next;
      if (s['progression'] != null) {
        try {
          final track = await p.call<Map<String, Object?>>(
            'progression track',
            {
              'templateId': day['templateId'],
              'revision': day['revision'],
              'slotId': s['id'],
              'runId': runId,
              'asOf': isoInstant(DateTime.now()),
            },
          );
          if (track['resolved'] == true) {
            next = at(track, ['state', 'nextSets', 0]) as Map<String, Object?>?;
          }
        } on BodyTmiException {
          next = null;
        }
      }
      slots.add(
        next == null
            ? s
            : {
                ...s,
                'targets': {
                  ...((s['targets'] as Map<String, Object?>?) ?? const {}),
                  ...next,
                },
              },
      );
    }
    return {...workout, 'slots': slots};
  }

  @override
  Widget build(BuildContext context) => ProfileLoader<_TrainData>(
    load: _load,
    builder: (context, data) {
      final f = Fmt.of(context);
      final s = S.of(context);
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (data.next.isEmpty)
            SectionCard(
              title: s.nextWorkout,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EmptyNote(s.noActiveProgram),
                  const HelpLink(HelpTopic.training),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: data.next.isEmpty
                  ? FilledButton.icon(
                      onPressed: () => openProgramStart(context),
                      icon: const Icon(Icons.add),
                      label: Text(s.startProgram),
                    )
                  : TextButton.icon(
                      onPressed: () => openProgramStart(context),
                      icon: const Icon(Icons.add),
                      label: Text(s.startAnotherProgram),
                    ),
            ),
          ),
          for (final n in data.next)
            SectionCard(
              title: at(n.run, ['program', 'definition', 'name']) as String?,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (n.run['gym'] != null)
                    Pill(data.gymNames['${n.run['gym']}'] ?? '${n.run['gym']}'),
                  _RunMenu(run: n.run),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    n.day['label'] as String? ??
                        at(n.workout, ['name']) as String? ??
                        '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final slot
                      in (at(n.workout, ['slots']) as List?) ?? const [])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              data.names.exercise(
                                context,
                                '${(slot as Map)['exercise']}',
                              ),
                            ),
                          ),
                          Muted(
                            _summary(
                              f,
                              slot['targets'],
                              _setCounts(
                                at(n.workout, ['plan']),
                              )['${slot['id']}'],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => openRunSession(
                      context,
                      '${n.run['id']}',
                      day: n.day,
                      workout: n.workout,
                    ),
                    child: Text(
                      n.run['currentSessionId'] != null
                          ? s.resumeThisWorkout
                          : s.startThisWorkout,
                    ),
                  ),
                ],
              ),
            ),
          if (data.paused.isNotEmpty)
            SectionCard(
              title: s.pausedPrograms,
              child: Column(
                children: [
                  for (final r in data.paused)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${at(r, ['program', 'definition', 'name']) ?? r['id']}',
                      ),
                      trailing: _RunMenu(run: r),
                    ),
                ],
              ),
            ),
          if (data.finished.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(s.finishedPrograms(data.finished.length)),
              children: [
                for (final r in data.finished)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${at(r, ['program', 'definition', 'name']) ?? r['id']}',
                    ),
                    trailing: _RunMenu(run: r),
                  ),
              ],
            ),
          // Kept while scrolled away: reloading them changed their height
          // and made the list jump.
          const KeepAliveBox(child: ProgressCard()),
          const KeepAliveBox(child: MuscleSetsCard()),
          SectionCard(
            title: s.history,
            child: data.history.isEmpty
                ? EmptyNote(s.noFinishedWorkouts)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final h in data.history.take(historyShown))
                        _historyTile(context, h),
                      if (data.history.length > historyShown)
                        ListTile(
                          key: const ValueKey('all-workouts'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.allWorkouts(data.history.length)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  WorkoutHistoryScreen(data.history),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      );
    },
  );

  /// Sets per exercise in a plan: (work, back-off and drop sets). Warm-ups
  /// are not counted.
  static Map<String, (int, int)> _setCounts(Object? plan) {
    final out = <String, (int, int)>{};
    void walk(Object? node, int times) {
      if (node is! Map) return;
      switch (node['type']) {
        case 'effort':
          final (work, after) = out['${node['slot']}'] ?? (0, 0);
          final role = node['role'] ?? 'work';
          out['${node['slot']}'] = (
            work + (role == 'work' ? times : 0),
            after + (role == 'backoff' || role == 'drop' ? times : 0),
          );
        case 'repeat':
          walk(node['child'], times * ((node['count'] as num?)?.toInt() ?? 1));
        default:
          for (final child in (node['children'] as List?) ?? const []) {
            walk(child, times);
          }
          if (node['child'] != null) walk(node['child'], times);
      }
    }

    walk(plan, 1);
    return out;
  }

  /// `100 kg × 3 · 3 sets + 2 back-off`: the first set and how many follow.
  static String _summary(Fmt f, Object? targets, (int, int)? counts) {
    final first = _targets(f, targets);
    final (work, after) = counts ?? (0, 0);
    return [
      [
        first,
        if (work > 1) f.s.sets(work),
      ].where((t) => t.isNotEmpty).join(' · '),
      if (after > 0) f.s.plusBackoff(after),
    ].where((t) => t.isNotEmpty).join(' ');
  }

  static String _targets(Fmt f, Object? targets) {
    if (targets is! Map) return '';
    final mass = targets['mass'] ?? targets['load'];
    final reps = targets['reps'];
    if (mass != null && reps != null) {
      return '${f.quantity(mass, digits: 2)} × ${f.number((reps as Map)['value'])}';
    }
    return targets.values.map((q) => f.quantity(q, digits: 2)).join(' · ');
  }
}

/// How many finished workouts the Train tab lists.
const historyShown = 5;

Widget _historyTile(BuildContext context, Map<String, Object?> h) => InkWell(
  onTap: () => h['imported'] == true
      ? openImportedSession(context, '${h['namespace']}', '${h['sourceId']}')
      : openSession(context, '${h['id']}'),
  child: _HistoryRow(h),
);

/// Every finished workout, newest first.
final class WorkoutHistoryScreen extends StatelessWidget {
  const WorkoutHistoryScreen(this.history, {super.key});
  final List<Map<String, Object?>> history;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).history)),
    body: ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: history.length,
      itemBuilder: (context, i) => _historyTile(context, history[i]),
    ),
  );
}

final class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.s);
  final Map<String, Object?> s;

  Widget _importedRow(Fmt f) {
    final day = '${s['startedAt'] ?? s['date'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s['name'] ?? f.s.importedWorkout}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Muted(
                  f.s.importedSets(s['sets'] as int? ?? 0, '${s['namespace']}'),
                ),
              ],
            ),
          ),
          Muted(day.length >= 10 ? f.shortDate(day.substring(0, 10)) : ''),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    if (s['imported'] == true) return _importedRow(f);
    final sets = (s['sets'] as List?) ?? const [];
    final done = sets.where((x) => (x as Map)['status'] == 'completed').length;
    final started = DateTime.tryParse('${s['startedAt']}');
    final finished = DateTime.tryParse('${s['finishedAt']}');
    final minutes = started != null && finished != null
        ? finished.difference(started).inMinutes
        : null;
    final date = '${s['startedAt']}'.length >= 10
        ? f.shortDate('${s['startedAt']}'.substring(0, 10))
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  at(s, ['revision', 'definition', 'name']) as String? ??
                      '${s['id']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Muted(
                  '${f.s.setsOf(done, sets.length)} · ${f.minutes(minutes)}',
                ),
              ],
            ),
          ),
          Muted(date),
        ],
      ),
    );
  }
}

/// Starts (or resumes) the next workout of [runId] and opens it.
///
/// A new workout first asks where it is done when the profile has gyms and
/// the workout uses equipment; the chosen gym binds each exercise's
/// equipment for the session.
Future<void> openRunSession(
  BuildContext context,
  String runId, {
  Map<String, Object?>? day,
  Map<String, Object?>? workout,
}) async {
  final profile = ProfileScope.of(context);
  try {
    final run = await profile.call<Map<String, Object?>>('run show', {
      'runId': runId,
    });
    GymChoice? gym;
    final usesEquipment = ((workout?['slots'] as List?) ?? const []).any(
      (s) => (s as Map)['equipment'] != null,
    );
    if (run['currentSessionId'] == null && day != null && usesEquipment) {
      final gyms = await profile.call<List<Object?>>('gym list');
      if (gyms.isNotEmpty) {
        if (!context.mounted) return;
        gym = await chooseGym(
          context,
          templateId: '${day['templateId']}',
          revision: day['revision']! as int,
          runGym: run['gym'] as String?,
          workout: workout!,
        );
        if (gym == null) return;
      }
    }
    final id = await startRunSession(profile, runId, gym: gym);
    if (context.mounted) await openSession(context, id);
  } on BodyTmiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

Future<void> openSession(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => SessionScreen(sessionId: id)));

/// Pause, resume or end one program run.
final class _RunMenu extends StatelessWidget {
  const _RunMenu({required this.run});
  final Map<String, Object?> run;

  bool get _finished =>
      run['status'] == 'ended' || run['status'] == 'completed';

  Future<void> _act(BuildContext context, String action) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = '${at(run, ['program', 'definition', 'name']) ?? run['id']}';
    if (action == 'delete' && _finished) {
      if (!await confirmDeleteForGood(
        context,
        title: s.deleteItemTitle(name),
        body: s.deleteEndedRunBody,
      )) {
        return;
      }
      try {
        await profile.write<Object?>('run delete', {
          'runId': run['id'],
          'confirm': true,
          'withHistory': true,
        });
      } on BodyTmiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (action == 'delete') {
      final choice = await askArchiveOrDelete(
        context,
        title: s.deleteItemTitle(name),
        body: s.deleteRunBody,
        archiveLabel: s.endProgram,
        deleteLabel: s.deleteForGood,
      );
      if (choice == null) return;
      if (choice == ArchiveOrDelete.delete) {
        try {
          await profile.write<Object?>('run delete', {
            'runId': run['id'],
            'confirm': true,
            'withHistory': true,
          });
        } on BodyTmiException catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        }
        return;
      }
      action = 'end';
    } else if (action == 'end') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.endProgramTitle(name)),
          content: Text(s.endProgramBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.endProgram),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    try {
      await profile.write('run $action', {
        'runId': run['id'],
        'expectedVersion': run['contentVersion'],
        if (action == 'end') ...{
          'at': isoInstant(DateTime.now()),
          'confirm': true,
        },
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (action) {
            'pause' => s.programPaused(name),
            'resume' => s.programResumed(name),
            _ => s.programEnded(name),
          }),
        ),
      );
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final paused = run['status'] == 'paused';
    return PopupMenuButton<String>(
      tooltip: s.moreOptions,
      onSelected: (a) => _act(context, a),
      itemBuilder: (_) => [
        if (!_finished) ...[
          PopupMenuItem(
            value: paused ? 'resume' : 'pause',
            child: Text(paused ? s.resumeProgram : s.pauseProgram),
          ),
          PopupMenuItem(value: 'end', child: Text(s.endProgram)),
        ],
        PopupMenuItem(value: 'delete', child: Text(s.deleteWorkout)),
      ],
    );
  }
}
