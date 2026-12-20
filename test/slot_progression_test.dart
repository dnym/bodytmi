import 'dart:convert';
import 'dart:io';
import 'package:bodytmi/bodytmi.dart';
import 'package:bodytmi_application/bodytmi_application.dart' hide at;
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'slot_preset_test.dart' show at;
import 'support.dart';

Map<String, Object?> _q(String value, String unit) => {
  'value': value,
  'unit': unit,
};

Metrics _set(String mass, int reps) => {
  'mass': Quantity(mass, 'kg'),
  'reps': Quantity('$reps', 'rep'),
};

/// What belongs to the exercise rather than to the progression: the step,
/// what the equipment gives, and a deload of its own.
void slotProgressionTests() {
  test('a double rule follows the equipment where its positions are known', () {
    final range = DoubleRange.fromJson({
      'lower': _q('8', 'rep'),
      'upper': _q('12', 'rep'),
    });
    final deload = DeloadRule.fromJson({
      'id': 'd',
      'after': 2,
      'percent': '10',
    });
    final rule = DoubleProgressionRule.fromJson(
      range.compose(
        objective: 'reps',
        lever: 'mass',
        step: Quantity('2.5', 'kg'),
        equipmentStep: true,
        equipmentMaximum: true,
        deload: deload,
      ),
    );
    equal(rule.deloadAfter, 2);
    final positions = NumericScale.derived('stack', Unit.parse('kg'), [
      for (final v in ['20', '30', '40']) Quantity(v, 'kg'),
    ]);
    DoubleProgressionProposal run(String mass, int reps, {bool known = true}) =>
        rule.evaluate(
          currentSets: [_set(mass, 12), _set(mass, 12)],
          results: [_set(mass, reps), _set(mass, reps)],
          failedSessions: 1,
          positions: known ? positions : null,
        );
    // Top of the range: the next position, not the fixed step.
    equal(run('30', 12).outcome, 'increaseLever');
    equal(run('30', 12).nextSets.first['mass']!.enteredValue, '40');
    // Between positions the next one above still counts.
    equal(run('32.5', 12).nextSets.first['mass']!.enteredValue, '40');
    // The highest position is the maximum.
    equal(run('40', 12).outcome, 'blocked');
    // A deload lands on a position at or under the reduced weight.
    equal(run('40', 6).outcome, 'deload');
    equal(run('40', 6).nextSets.first['mass']!.enteredValue, '30');
    // Nothing under the lowest position: the weight stays.
    equal(run('20', 6).nextSets.first['mass']!.enteredValue, '20');
    // Without known equipment the rule's own step applies and nothing bounds.
    equal(
      run('40', 12, known: false).nextSets.first['mass']!.enteredValue,
      '42.5',
    );
    equal(
      run('40', 6, known: false).nextSets.first['mass']!.enteredValue,
      '36',
    );

    // No deload named: failed workouts are counted, nothing is eased.
    final plain = DoubleProgressionRule.fromJson(
      range.compose(
        objective: 'reps',
        lever: 'mass',
        step: Quantity('5', 'kg'),
      ),
    );
    final failed = plain.evaluate(
      currentSets: [_set('40', 12)],
      results: [_set('40', 6)],
      failedSessions: 9,
    );
    equal(failed.outcome, 'failed');
    equal(failed.failedSessions, 10);
    rejects(
      () => DoubleProgressionRule.fromJson({
        ...range.compose(
          objective: 'reps',
          lever: 'mass',
          step: Quantity('5', 'kg'),
          equipmentMaximum: true,
        ),
        'maximumLever': _q('100', 'kg'),
      }),
    );
  });

  test('exercises carry the step, equipment use and a named deload', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-slotprog-');
    final db = '${dir.path}/db.sqlite';
    Future<Object?> run(String command, Map<String, Object?> fields) async =>
        (await executeCommand(command, {
          'schemaVersion': 1,
          'database': db,
          ...fields,
        }))['data'];
    Future<BodyTmiException> fails(
      String command,
      Map<String, Object?> fields,
    ) async {
      try {
        await run(command, fields);
      } on BodyTmiException catch (e) {
        return e;
      }
      throw StateError('$command should fail');
    }

    try {
      await run('equipment publish', {
        'equipment': {'id': 'gym-bar-1', 'name': 'Barbell'},
        'expectedRevision': 0,
      });
      await run('gym publish', {
        'gym': {'id': 'garage', 'name': 'Garage'},
        'expectedRevision': 0,
      });
      await run('instance publish', {
        'instance': example('load-context-instance')['instance'],
        'expectedRevision': 0,
      });
      // Bar 20 kg with pairs of 20, 20, 10, 10 and 5: every 10 kg to 150.
      final steps = await run('instance steps', {'instanceId': 'garage-bar-1'});
      equal(at(steps, ['smallestStep', 'value']), '10');
      equal(at(steps, ['lowest', 'value']), '20');
      equal(at(steps, ['highest', 'value']), '150');
      equal(at(steps, ['positions']), 14);

      await run('preset publish', {
        'preset': example('progression-preset')['preset'],
        'expectedRevision': 0,
      });
      // A deload is saved once and never changed.
      final deload = {
        'id': 'after-2-drop-10',
        'name': 'After 2 failed workouts, drop 10 %',
        'after': 2,
        'percent': '10',
      };
      jsonEqual(await run('deload save', {'deload': deload}), deload);
      jsonEqual(await run('deload save', {'deload': deload}), deload);
      equal(
        (await fails('deload save', {
          'deload': {...deload, 'after': 3},
        })).code,
        'conflict',
      );
      jsonEqual(await run('deload list', {}), [deload]);
      jsonEqual(await run('deload show', {'deloadId': deload['id']}), deload);
      equal(
        (await fails('deload show', {'deloadId': 'nope'})).code,
        'not_found',
      );

      Map<String, Object?> workout(Map<String, Object?> settings) {
        final d = copyJson(
          jsonObject(example('upper-a')['definition'], 'definition'),
        );
        ((d['slots']! as List).first as Map<String, Object?>)['progression'] = {
          'preset': {'id': 'double-8-12', 'revision': 1},
          ...settings,
        };
        return d;
      }

      await run('store publish', {
        'definition': workout({
          'step': _q('2.5', 'kg'),
          'equipmentStep': true,
          'equipmentMaximum': true,
          'deload': 'after-2-drop-10',
        }),
        'expectedRevision': 0,
      });
      // The deload is in use: it cannot be deleted for good.
      equal(
        (await fails('deload delete', {
          'id': 'after-2-drop-10',
          'confirm': true,
        })).code,
        'conflict',
      );

      var day = 0;
      Future<Map<String, Object?>> done(
        String id,
        int revision,
        int reps, {
        bool bound = true,
      }) async {
        day++;
        final date = '2026-10-${'$day'.padLeft(2, '0')}';
        var session =
            await run('store start', {
                  'id': id,
                  'templateId': 'upper-a',
                  'revision': revision,
                  'startedAt': '${date}T12:00:00Z',
                  if (bound) 'loadBindings': {'bench-heavy': 'garage-bar-1'},
                })
                as Map<String, Object?>;
        final first = (session['sets']! as List).first as Map;
        for (final set
            in (session['sets']! as List).cast<Map<String, Object?>>()) {
          session =
              await run('store complete', {
                    'id': id,
                    'expectedVersion': session['contentVersion'],
                    'setId': set['id'],
                    if (set['slot'] == 'bench-heavy' && set['role'] == 'work')
                      'actuals': {
                        'mass': at(set, ['suggested', 'mass']),
                        'reps': _q('$reps', 'rep'),
                      }
                    else
                      'acceptSuggested': true,
                  })
                  as Map<String, Object?>;
        }
        await run('store finish', {
          'id': id,
          'expectedVersion': session['contentVersion'],
          'finishedAt': '${date}T13:00:00Z',
        });
        final decision =
            await run('progression propose', {
                  'sessionId': id,
                  'slotId': 'bench-heavy',
                })
                as Map<String, Object?>;
        return {
          ...decision,
          'startedAt': at(first, ['suggested', 'mass', 'value']),
        };
      }

      String next(Map<String, Object?> decision) =>
          '${at((at(decision, ['proposal', 'nextSets'])! as List).first, ['mass', 'value'])}';
      Future<void> answer(Map<String, Object?> decision, bool accept) => run(
        accept ? 'progression accept' : 'progression decline',
        {
          'sessionId': decision['sessionId'] ?? at(decision, ['session', 'id']),
          'slotId': 'bench-heavy',
          'expectedVersion': decision['version'],
          accept ? 'acceptedAt' : 'declinedAt':
              '2026-10-${'$day'.padLeft(2, '0')}T14:00:00Z',
        },
      );

      // No equipment chosen for the workout: the exercise's own step.
      var d = await done('s1', 1, 12, bound: false);
      equal(at(d, ['rule', 'equipmentStep']), true);
      equal(at(d, ['rule', 'deloadAfter']), 2);
      equal(next(d), '62.5');
      await answer({...d, 'sessionId': 's1'}, false);
      // On the bar the next weight its plates make.
      d = await done('s2', 1, 12);
      equal(d['startedAt'], '60');
      equal(next(d), '70');
      await answer({...d, 'sessionId': 's2'}, true);

      // Changing the step, the deload or the equipment use is not a new
      // track: no reconciliation, the accepted weight carries on.
      await run('store publish', {
        'definition': workout({
          'step': _q('5', 'kg'),
          'equipmentMaximum': true,
        }),
        'expectedRevision': 1,
      });
      d = await done('s3', 2, 12);
      equal(d['startedAt'], '70');
      equal(at(d, ['rule', 'deload']), false);
      equal(next(d), '75');
      await answer({...d, 'sessionId': 's3'}, true);
      // A different range is another rule and still needs reconciling.
      await run('preset publish', {
        'preset': {
          ...jsonObject(example('progression-preset')['preset'], 'preset'),
          'rule': {'lower': _q('8', 'rep'), 'upper': _q('10', 'rep')},
        },
        'expectedRevision': 1,
      });
      final other = workout({'step': _q('5', 'kg')});
      (((other['slots']! as List).first as Map)['progression']
          as Map)['preset'] = {
        'id': 'double-8-12',
        'revision': 2,
      };
      await run('store publish', {'definition': other, 'expectedRevision': 2});
      day++;
      var session =
          await run('store start', {
                'id': 's4',
                'templateId': 'upper-a',
                'revision': 3,
                'startedAt': '2026-10-0${day}T12:00:00Z',
              })
              as Map<String, Object?>;
      session =
          await run('store skip-remaining', {
                'id': 's4',
                'expectedVersion': session['contentVersion'],
                'confirm': true,
              })
              as Map<String, Object?>;
      await run('store finish', {
        'id': 's4',
        'expectedVersion': session['contentVersion'],
        'finishedAt': '2026-10-0${day}T13:00:00Z',
      });
      final changed = await fails('progression propose', {
        'sessionId': 's4',
        'slotId': 'bench-heavy',
      });
      equal(changed.code, 'conflict');
      check(changed.message.contains('rule'), changed.message);

      // Portability keeps the settings and checks the deload exists.
      await run('archive export', {'destination': '${dir.path}/a.json'});
      await executeCommand('archive validate', {
        'schemaVersion': 1,
        'source': '${dir.path}/a.json',
      });
      final archive = jsonObject(
        jsonDecode(File('${dir.path}/a.json').readAsStringSync()),
        'archive',
      );
      final store = await TrainingStore.open(db);
      try {
        final json = (await store.archive()).toJson();
        TrainingArchive.fromJson(json);
        rejects(
          () => TrainingArchive.fromJson({
            ...json,
            'dietRecords': [
              for (final r in json['dietRecords']! as List)
                if ((r! as Map)['kind'] != 'deload') r,
            ],
          }),
        );
      } finally {
        await store.close();
      }
      check(archive.isNotEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('a shared program brings its deloads along', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-sharedeload-');
    final theirs = await TrainingStore.open('${dir.path}/a.sqlite');
    final mine = await TrainingStore.open('${dir.path}/b.sqlite');
    try {
      await PresetService(theirs).publish(
        ProgressionPreset.fromJson(example('progression-preset')['preset']),
        0,
      );
      await DeloadService(
        theirs,
      ).save(DeloadRule.fromJson({'id': 'easy', 'after': 3, 'percent': '10'}));
      final definition = copyJson(
        jsonObject(example('upper-a')['definition'], 'definition'),
      );
      ((definition['slots']! as List).first as Map)['progression'] = {
        'preset': {'id': 'double-8-12', 'revision': 1},
        'step': _q('2.5', 'kg'),
        'equipmentStep': true,
        'deload': 'easy',
      };
      await StoredTrainingService(
        theirs,
      ).publish(WorkoutDefinition.fromJson(definition), 0);
      await ProgramService(theirs).publish(
        ProgramDefinition.fromJson({
          'id': 'plan',
          'name': 'Plan',
          'plan': {
            'id': 'day',
            'type': 'day',
            'templateId': 'upper-a',
            'revision': 1,
          },
        }),
        0,
      );
      final shared = await ProgramShareService(theirs).share('plan');
      final blueprint = (shared['blueprints']! as List).single as Map;
      jsonEqual(blueprint['deloads'], {
        'easy': {'after': 3, 'percent': '10'},
      });
      final document = CatalogImportDocument.fromJson(
        jsonDecode(jsonEncode(shared)),
      );
      await ProgramShareService(mine).import(document, 'theirs', confirm: true);
      equal((await DeloadService(mine).deload('theirs-easy')).after, 3);
      final slot = (await StoredTrainingService(
        mine,
      ).revision('theirs-upper-a', 1)).definition.slots.first;
      equal(slot.progression!.deload, 'theirs-easy');
      equal(slot.progression!.equipmentStep, true);
      equal(slot.progression!.step!.enteredValue, '2.5');
    } finally {
      await theirs.close();
      await mine.close();
      await dir.delete(recursive: true);
    }
  });
}
