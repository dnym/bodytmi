import 'dart:io';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'support.dart';

WorkoutDefinition _workout() =>
    WorkoutDefinition.fromJson(example('rest-range-practice')['definition']);

void restRangeTests() {
  test('as many reps as possible with a minimum ("6+")', () {
    final def = WorkoutDefinition.fromJson({
      'id': 'press',
      'name': 'Press',
      'slots': [
        {
          'id': 'press',
          'exercise': 'press',
          'implementation': 'barbell',
          'targets': {
            'mass': {'value': '50', 'unit': 'kg'},
            'reps': {'value': '8', 'unit': 'rep'},
          },
        },
      ],
      'plan': {
        'id': 'sets',
        'type': 'repeat',
        'count': 2,
        'restBetweenSeconds': 120,
        'restBetweenFailedSeconds': 240,
        'child': {
          'id': 'set',
          'type': 'effort',
          'slot': 'press',
          'objectives': {
            'reps': {
              'mode': 'maxEffort',
              'unit': 'rep',
              'minimum': {'value': '6', 'unit': 'rep'},
            },
          },
        },
      },
    });
    jsonEqual(WorkoutDefinition.fromJson(def.toJson()).toJson(), def.toJson());
    var s = const TrainingService().start(
      sessionId: 's',
      revision: WorkoutRevision.publish(def),
      startedAt: instant(1),
    );
    final first = s.sets.first;
    equal(first.maxEffortMinimums['reps']!.enteredValue, '6');
    check(!first.suggested.containsKey('reps'));
    jsonEqual(sessionFromJson(s.toJson()).toJson(), s.toJson());
    final rest = s.definition.plan.occurrences().firstWhere(
      (o) => o.activity is Rest,
    );
    Rest restOf() => rest.activity as Rest;
    s = const TrainingService().complete(
      s,
      first.id,
      metricsFromJson({
        'mass': {'value': '50', 'unit': 'kg'},
        'reps': {'value': '5', 'unit': 'rep'},
      }),
    );
    equal(restAfter(s, rest.id, restOf()).basis, 'failed');
    s = const TrainingService().complete(
      s,
      first.id,
      metricsFromJson({
        'mass': {'value': '50', 'unit': 'kg'},
        'reps': {'value': '9', 'unit': 'rep'},
      }),
    );
    equal(restAfter(s, rest.id, restOf()).basis, 'normal');
    rejects(
      () => NumericObjective.fromJson({
        'mode': 'maxEffort',
        'unit': 'rep',
        'minimum': {'value': '0', 'unit': 'rep'},
      }),
    );
  });

  test('rests suggest a length by how the set went', () async {
    final def = WorkoutDefinition.fromJson({
      'id': 'press',
      'name': 'Press',
      'slots': [
        {
          'id': 'press',
          'exercise': 'press',
          'implementation': 'barbell',
          'targets': {
            'mass': {'value': '50', 'unit': 'kg'},
            'reps': {'value': '8', 'unit': 'rep'},
          },
        },
      ],
      'plan': {
        'id': 'sets',
        'type': 'repeat',
        'count': 5,
        'restBetweenSeconds': 120,
        'restBetweenHardSeconds': 180,
        'restBetweenFailedSeconds': 240,
        'child': {'id': 'set', 'type': 'effort', 'slot': 'press', 'rpe': '8'},
      },
    });
    jsonEqual(WorkoutDefinition.fromJson(def.toJson()).toJson(), def.toJson());
    rejects(
      () => Activity.fromJson({
        'id': 'r',
        'type': 'rest',
        'manual': true,
        'hardSeconds': 60,
      }),
    );
    for (final bad in ['11', '7.25', '0']) {
      rejects(
        () => Activity.fromJson({
          'id': 'e',
          'type': 'effort',
          'slot': 'press',
          'rpe': bad,
        }),
      );
    }

    final dir = await Directory.systemTemp.createTemp('bodytmi-rest-out-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      final timing = TimingService(store);
      final execution = ExecutionService(store);
      await training.publish(def, 0);
      var session = await training.start('s', 'press', 1, instant(1));
      var e = await execution.start('x', 's', instant(1));
      var n = 0;
      Future<int> logAndRest({
        Map<String, Object?> actuals = const {},
        Map<String, Object?>? observations,
      }) async {
        e = await execution.step(
          e.id,
          e.version,
          session.contentVersion,
          'r${n++}',
          instant(1),
          action: 'complete',
          actuals: metricsFromJson(actuals),
          acceptSuggested: true,
          observations: observations == null
              ? null
              : SetObservations.fromJson(observations),
        );
        session = await training.session('s');
        final clock = (await store.timingActivity(e.clockId('rest')))!;
        // Every outcome rest counts on to twice the longest length.
        equal(clock.plan.restMaximumMilliseconds, 480000);
        final suggested = clock.plan.restMilliseconds;
        // Ending the rest after the suggestion moves on.
        var c = await timing.resume(clock.id, clock.version, 'o$n', instant(1));
        c = (await timing.advance(
          c.id,
          c.version,
          'o$n',
          suggested,
          instant(1),
          action: 'pause',
        )).activity;
        e = await execution.step(
          e.id,
          e.version,
          session.contentVersion,
          'r${n++}',
          instant(1),
        );
        return suggested;
      }

      // Rated RPE 9 against a target of 8: hard.
      equal(
        await logAndRest(
          observations: {
            'rpe': {'value': '9', 'scale': '0-10'},
          },
        ),
        180000,
      );
      equal(session.sets.first.observations!.rpe.toString(), '9');
      // Half a point above the target is not hard.
      equal(
        await logAndRest(
          observations: {
            'rpe': {'value': '8.5', 'scale': '0-10'},
          },
        ),
        120000,
      );
      // Six of eight reps: failed.
      equal(
        await logAndRest(
          actuals: {
            'reps': {'value': '6', 'unit': 'rep'},
          },
        ),
        240000,
      );
      // As planned, unrated: the normal rest.
      equal(await logAndRest(), 120000);

      // The archive validates outcome rest clocks.
      await store.archive();
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });

  test('rest ranges validate and round-trip', () {
    final definition = _workout();
    jsonEqual(
      WorkoutDefinition.fromJson(definition.toJson()).toJson(),
      definition.toJson(),
    );
    final between =
        definition.plan
                .occurrences()
                .firstWhere((o) => o.id.endsWith('/between'))
                .activity
            as Rest;
    equal(between.durationSeconds, 120);
    equal(between.maxDurationSeconds, 180);
    Map<String, Object?> rest(Map<String, Object?> fields) => {
      'id': 'r',
      'type': 'rest',
      ...fields,
    };
    rejects(
      () => Activity.fromJson(
        rest({'durationSeconds': 120, 'maxDurationSeconds': 120}),
      ),
    );
    rejects(
      () => Activity.fromJson(rest({'manual': true, 'maxDurationSeconds': 9})),
    );
    rejects(
      () => Activity.fromJson({
        'id': 'x',
        'type': 'repeat',
        'count': 2,
        'restBetweenMaxSeconds': 60,
        'child': {'id': 'e', 'type': 'effort', 'slot': 'rows'},
      }),
    );
    rejects(
      () => TimingPlan.fromJson({
        'effortMilliseconds': 1000,
        'restMilliseconds': 1000,
        'restMaximumMilliseconds': 2000,
      }),
    );
  });

  test('traversal records the rest actually taken', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-rest-');
    final store = await TrainingStore.open('${dir.path}/db.sqlite');
    try {
      final training = StoredTrainingService(store);
      final timing = TimingService(store);
      final execution = ExecutionService(store);
      await training.publish(_workout(), 0);
      var session = await training.start(
        's',
        'rest-range-practice',
        1,
        instant(1),
      );
      var e = await execution.start('x', 's', instant(1));
      var n = 0;
      Future<void> complete() async {
        e = await execution.step(
          e.id,
          e.version,
          session.contentVersion,
          'r${n++}',
          instant(1),
          action: 'complete',
          acceptSuggested: true,
        );
        session = await training.session('s');
      }

      Future<WorkoutExecution> advance() => execution.step(
        e.id,
        e.version,
        session.contentVersion,
        'r${n++}',
        instant(1),
      );

      await complete();
      // The range rest clock is prepared; its minimum is a ready cue, not
      // the end of the rest.
      var clock = (await store.timingActivity(e.clockId('rest')))!;
      equal(clock.plan.restMaximumMilliseconds, 180000);
      clock = await timing.resume(clock.id, clock.version, 'o1', instant(1));
      final ready = await timing.advance(
        clock.id,
        clock.version,
        'o1',
        125000,
        instant(1),
      );
      jsonEqual(ready.cues.map((c) => c['kind']).toList(), ['rest-ready']);
      equal(ready.activity.status, 'running');
      // A running clock must be paused before the user ends the rest.
      await expectRejects(advance);
      final paused = await timing.advance(
        clock.id,
        ready.activity.version,
        'o1',
        150000,
        instant(1),
        action: 'pause',
      );
      e = await advance();
      equal(e.receipts.last['restElapsedMilliseconds'], 150000);
      equal(
        (await store.timingActivity(paused.activity.id))!.status,
        'completed',
      );

      await complete();
      // A fixed rest still runs to its boundary and records it.
      clock = (await store.timingActivity(e.clockId('rest')))!;
      equal(clock.plan.restMaximumMilliseconds, null);
      clock = await timing.resume(clock.id, clock.version, 'o2', instant(1));
      await expectRejects(advance);
      final done = await timing.advance(
        clock.id,
        clock.version,
        'o2',
        60000,
        instant(1),
      );
      equal(done.activity.status, 'completed');
      e = await advance();
      equal(e.receipts.last['restElapsedMilliseconds'], 60000);
      final totals = restTotals([e])!;
      equal(totals['timed'], 2);
      equal((totals['elapsed']! as Map)['value'], '210');

      // Portability validates the recorded rest against its clock.
      await store.backup('${dir.path}/native');
      await LogicalArchiveFiles.export(
        await store.archive(),
        '${dir.path}/logical.json',
      );
      await LogicalArchiveFiles.prepare('${dir.path}/logical.json');
      rejects(
        () => WorkoutExecution.fromJson({
          ...e.toJson(),
          'receipts': [
            for (final r in e.receipts)
              {...r, if (r['kind'] == 'effort') 'restElapsedMilliseconds': 1},
          ],
        }),
      );
    } finally {
      await store.close();
      await dir.delete(recursive: true);
    }
  });
}

Future<void> expectRejects(Future<Object?> Function() action) async {
  try {
    await action();
  } on BodyTmiException catch (error) {
    equal(error.code, 'validation');
    return;
  }
  throw StateError('Expected a validation error.');
}
