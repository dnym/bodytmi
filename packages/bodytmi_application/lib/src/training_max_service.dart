import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

/// Diet-record kind holding run training max chains: id
/// `<runId>__<trainingMax>`, number = sequence.
const trainingMaxKind = 'training-max';

(String, int) decodeTrainingMaxEntry(Map<String, Object?> s) {
  final e = TrainingMaxEntry.fromJson(s);
  return (e.chainId, e.sequence);
}

List<TrainingMaxEntry> _chain(
  Iterable<DietRecord> records,
  String runId,
  String track,
) => [
  for (final r in records)
    if (r.kind == trainingMaxKind && r.id == trainingMaxChainId(runId, track))
      TrainingMaxEntry.fromJson(r.snapshot),
]..sort((a, b) => a.sequence.compareTo(b.sequence));

/// The run's training max values as of [asOf]: the newest entry at or
/// before it, else the programme's initial value (sequence 0).
Map<String, TrainingMaxInput> trainingMaxValuesAt(
  ProgramRun run,
  Iterable<DietRecord> records,
  DateTime asOf,
) => {
  for (final e in run.program.definition.trainingMaxes.entries)
    e.key: () {
      final entry = _chain(
        records,
        run.id,
        e.key,
      ).where((x) => !x.at.isAfter(asOf)).lastOrNull;
      return entry == null
          ? TrainingMaxInput(e.value.initial, 0)
          : TrainingMaxInput(entry.value, entry.sequence);
    }(),
};

/// Chains name runs whose programme keeps the training max, count from one
/// in time order, add exactly the recorded step on session entries (one
/// entry per session) and name finalized sessions of that run; sessions
/// freeze values their run's chain (or a programme revision's initial
/// value) actually had.
void validateTrainingMaxes({
  required List<DietRecord> records,
  required List<ProgramRun> runs,
  required List<ProgramRevision> programs,
  required List<TrainingSession> sessions,
  required List<SessionProgramBinding> bindings,
}) {
  final runById = {for (final r in runs) r.id: r};
  final sessionById = {for (final s in sessions) s.id: s};
  final bindingById = {for (final b in bindings) b.sessionId: b};
  final chains = <String, List<TrainingMaxEntry>>{};
  for (final r in records.where((r) => r.kind == trainingMaxKind)) {
    final e = TrainingMaxEntry.fromJson(r.snapshot);
    (chains['${e.runId}\u0000${e.track}'] ??= []).add(e);
  }
  for (final chain in chains.values) {
    chain.sort((a, b) => a.sequence.compareTo(b.sequence));
    final first = chain.first;
    final run =
        runById[first.runId] ??
        invalid('Training max entries name an unknown run.');
    final declaration =
        run.program.definition.trainingMaxes[first.track] ??
        invalid('Run ${run.id} keeps no training max ${first.track}.');
    final sources = <String>{};
    for (var i = 0; i < chain.length; i++) {
      final e = chain[i];
      if (i > 0 && e.at.isBefore(chain[i - 1].at))
        invalid('Training max entries go back in time.');
      if (e.value.dimension != declaration.initial.dimension)
        invalid('A training max entry changes dimension.');
      if (e.origin != 'session') continue;
      if (!sources.add(e.sessionId!))
        invalid('A session moved a training max twice.');
      final session = sessionById[e.sessionId];
      if (session == null ||
          bindingById[e.sessionId]?.runId != run.id ||
          session.status != SessionStatus.finalized)
        invalid('A training max entry names no finalized session of its run.');
      if (i > 0 &&
          e.value.compareTo(
                Quantity(
                  (chain[i - 1].value.value + e.increment!.value).toString(),
                  e.value.unit.name,
                ),
              ) !=
              0)
        invalid('A training max entry does not add its recorded step.');
    }
  }
  for (final session in sessions) {
    if (session.trainingMaxInputs.isEmpty) continue;
    final binding =
        bindingById[session.id] ??
        invalid('Training max inputs need a programme run.');
    final run = runById[binding.runId]!;
    for (final input in session.trainingMaxInputs.entries) {
      final ok = input.value.sequence == 0
          ? programs.any(
              (p) =>
                  p.definition.id == run.program.definition.id &&
                  p.definition.trainingMaxes[input.key]?.initial.compareTo(
                        input.value.value,
                      ) ==
                      0,
            )
          : (chains['${run.id}\u0000${input.key}'] ?? const []).any(
              (e) =>
                  e.sequence == input.value.sequence &&
                  e.value.compareTo(input.value.value) == 0,
            );
      if (!ok)
        invalid('Session ${session.id} froze an unknown training max value.');
    }
  }
}

/// Training maxes of programme runs: read, step from a finalized session by
/// the programme's rule (read-only proposal, then an exactly-once apply),
/// or set explicitly.
final class TrainingMaxService {
  const TrainingMaxService(this.repository);
  final TrainingRepository repository;

  Future<ProgramRun> _run(String runId) async =>
      (await repository.programRuns())
          .where((r) => r.id == runId)
          .firstOrNull ??
      (throw const BodyTmiException('not_found', 'Program run not found.'));

  TrainingMaxDeclaration _declaration(ProgramRun run, String track) =>
      run.program.definition.trainingMaxes[track] ??
      (throw BodyTmiException(
        'not_found',
        'Run ${run.id} keeps no training max $track.',
      ));

  Future<List<TrainingMaxEntry>> history(String runId, String track) =>
      repository.transaction(() async {
        final run = await _run(runId);
        _declaration(run, track);
        return _chain(
          await repository.dietRecords(kind: trainingMaxKind),
          runId,
          track,
        );
      });

  /// Every training max of the run: its declaration and current value
  /// (at [asOf], default the newest).
  Future<List<Map<String, Object?>>> values(String runId, {DateTime? asOf}) =>
      repository.transaction(() async {
        final run = await _run(runId);
        final records = await repository.dietRecords(kind: trainingMaxKind);
        final values = trainingMaxValuesAt(
          run,
          records,
          asOf ?? DateTime.utc(9999),
        );
        return [
          for (final e in run.program.definition.trainingMaxes.entries)
            {
              'trainingMax': e.key,
              ...e.value.toJson(),
              'value': enteredJson(values[e.key]!.value),
              'sequence': values[e.key]!.sequence,
            },
        ];
      });

  /// Every training max whose rule reads [sessionId]'s programme day, with
  /// its proposal (or the reason there is none); empty for sessions outside
  /// a run or on days no rule reads. Writes nothing.
  Future<List<Map<String, Object?>>> forSession(String sessionId) =>
      repository.transaction(() async {
        final binding = (await repository.sessionPrograms())
            .where((b) => b.sessionId == sessionId)
            .firstOrNull;
        if (binding == null) return const [];
        final run = await _run(binding.runId);
        final day = binding.path.split('/').last;
        return [
          for (final e in run.program.definition.trainingMaxes.entries)
            if (e.value.rule?.day == day)
              await () async {
                try {
                  return {
                    'name': ?e.value.name,
                    ...(await _proposal(run.id, e.key, sessionId)).view,
                  };
                } on BodyTmiException catch (error) {
                  return {
                    'runId': run.id,
                    'trainingMax': e.key,
                    'name': ?e.value.name,
                    'sessionId': sessionId,
                    'problem': error.message,
                  };
                }
              }(),
        ];
      });

  /// What [apply] would record for [sessionId]; writes nothing.
  Future<Map<String, Object?>> propose(
    String runId,
    String track,
    String sessionId,
  ) => repository.transaction(() async {
    final p = await _proposal(runId, track, sessionId);
    return p.view;
  });

  Future<
    ({
      Map<String, Object?> view,
      TrainingMaxInput current,
      TrainingMaxEntry? applied,
      TrainingSession session,
      TrainingSet set,
      TrainingMaxBand band,
      Quantity observed,
      Quantity next,
    })
  >
  _proposal(String runId, String track, String sessionId) async {
    final run = await _run(runId);
    final declaration = _declaration(run, track);
    final rule =
        declaration.rule ??
        invalid('Training max $track has no rule; set it explicitly.');
    final session =
        await repository.session(sessionId) ??
        (throw const BodyTmiException('not_found', 'Session not found.'));
    final binding = (await repository.sessionPrograms())
        .where((b) => b.sessionId == sessionId)
        .firstOrNull;
    if (binding == null || binding.runId != runId)
      invalid('Session $sessionId is not a session of run $runId.');
    if (binding.path.split('/').last != rule.day)
      invalid(
        'Training max $track moves from programme day ${rule.day}; this '
        'session is another day.',
      );
    if (session.status != SessionStatus.finalized)
      invalid('Finish the session before moving a training max from it.');
    final work = session.sets
        .where((s) => s.slotId == rule.slot && s.role == 'work')
        .toList();
    if (work.isEmpty) invalid('The session has no work set of ${rule.slot}.');
    work.sort((a, b) => a.ordinal.compareTo(b.ordinal));
    final set = rule.workSet == null
        ? work.last
        : work.length >= rule.workSet!
        ? work[rule.workSet! - 1]
        : invalid(
            'The session has no work set ${rule.workSet} of ${rule.slot}.',
          );
    final observed =
        set.status == SetStatus.completed && set.eligibleForPerformance
        ? set.actuals[rule.metric]
        : null;
    if (observed == null)
      invalid(
        'The ${rule.slot} set it reads has no confirmed ${rule.metric} '
        'result.',
      );
    final records = await repository.dietRecords(kind: trainingMaxKind);
    final chain = _chain(records, runId, track);
    final applied = chain.where((e) => e.sessionId == sessionId).firstOrNull;
    final current = chain.isEmpty
        ? TrainingMaxInput(declaration.initial, 0)
        : TrainingMaxInput(chain.last.value, chain.last.sequence);
    final band = rule.bandFor(observed);
    final next = Quantity(
      (current.value.value + band.increment.value).toString(),
      current.value.unit.name,
    );
    final nextValue = Quantity(
      next.value.toString(),
      declaration.initial.enteredUnit.name,
    );
    return (
      view: {
        'policy': 'bodytmi-training-max-proposal/1',
        'runId': runId,
        'trainingMax': track,
        'sessionId': sessionId,
        'setId': set.id,
        'observed': enteredJson(observed),
        'band': band.toJson(),
        'current': current.toJson(),
        'next': enteredJson(nextValue),
        if (applied != null) 'applied': applied.toJson(),
      },
      current: current,
      applied: applied,
      session: session,
      set: set,
      band: band,
      observed: observed,
      next: nextValue,
    );
  }

  /// Records the rule's step from [sessionId] as the next entry. One
  /// session moves a training max once: a retry returns that entry.
  Future<TrainingMaxEntry> apply(
    String runId,
    String track,
    String sessionId, {
    required int expectedSequence,
    required DateTime at,
    required bool confirm,
  }) => repository.transaction(() async {
    final p = await _proposal(runId, track, sessionId);
    if (p.applied case final applied?) return applied;
    if (!confirm) invalid('Moving a training max requires confirm:true.');
    if (p.current.sequence != expectedSequence)
      throw const BodyTmiException(
        'conflict',
        'The training max changed; read it again.',
      );
    await _checkTime(runId, track, at);
    if (at.isBefore(p.session.finishedAt!))
      invalid('A training max moves after its session finished.');
    final entry = TrainingMaxEntry(
      runId: runId,
      track: track,
      sequence: expectedSequence + 1,
      value: p.next,
      at: at,
      origin: 'session',
      sessionId: sessionId,
      setId: p.set.id,
      observed: p.observed,
      increment: p.band.increment,
    );
    await _save(entry);
    return entry;
  });

  /// Sets the training max explicitly (e.g. lowering it after a stall).
  Future<TrainingMaxEntry> set(
    String runId,
    String track,
    Quantity value, {
    required int expectedSequence,
    required DateTime at,
    required bool confirm,
    String? reason,
  }) => repository.transaction(() async {
    final run = await _run(runId);
    final declaration = _declaration(run, track);
    if (!confirm) invalid('Setting a training max requires confirm:true.');
    if (value.dimension != declaration.initial.dimension)
      invalid('A training max keeps its dimension.');
    final chain = _chain(
      await repository.dietRecords(kind: trainingMaxKind),
      runId,
      track,
    );
    if ((chain.lastOrNull?.sequence ?? 0) != expectedSequence)
      throw const BodyTmiException(
        'conflict',
        'The training max changed; read it again.',
      );
    await _checkTime(runId, track, at);
    final entry = TrainingMaxEntry(
      runId: runId,
      track: track,
      sequence: expectedSequence + 1,
      value: value,
      at: at,
      origin: 'manual',
      reason: reason,
    );
    await _save(entry);
    return entry;
  });

  Future<void> _checkTime(String runId, String track, DateTime at) async {
    final run = await _run(runId);
    if (at.isBefore(run.startedAt))
      invalid('A training max cannot change before its run started.');
    final last = _chain(
      await repository.dietRecords(kind: trainingMaxKind),
      runId,
      track,
    ).lastOrNull;
    if (last != null && at.isBefore(last.at))
      invalid('Training max entries cannot go back in time.');
  }

  Future<void> _save(TrainingMaxEntry e) => repository.saveDietRecord(
    DietRecord(trainingMaxKind, e.chainId, e.sequence, e.toJson()),
  );
}
