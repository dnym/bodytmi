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

  test('a range of time works like a range of reps', () async {
    // A carry held 30 to 60 seconds a side, five more each workout; at the
    // top the weight goes up and the time starts over.
    rejects(
      () => DoubleRange.fromJson({
        'lower': _q('30', 's'),
        'upper': _q('60', 's'),
      }),
    );
    rejects(
      () => DoubleRange.fromJson({
        'lower': _q('30', 's'),
        'upper': _q('60', 's'),
        'step': _q('1', 'rep'),
      }),
    );
    rejects(
      () => DoubleRange.fromJson({
        'lower': _q('30', 'm'),
        'upper': _q('60', 'm'),
        'step': _q('5', 'm'),
      }),
    );
    final dir = await Directory.systemTemp.createTemp('bodytmi-timerange-');
    final db = '${dir.path}/db.sqlite';
    Future<Object?> run(String command, Map<String, Object?> fields) async =>
        (await executeCommand(command, {
          'schemaVersion': 1,
          'database': db,
          ...fields,
        }))['data'];
    try {
      final rule = {
        'lower': _q('30', 's'),
        'upper': _q('60', 's'),
        'step': _q('15', 's'),
      };
      final saved = await run('preset publish', {
        'preset': {'id': 'hold-30-60', 'ruleType': 'double', 'rule': rule},
        'expectedRevision': 0,
      });
      jsonEqual(at(saved, ['preset', 'rule']), rule);
      await run('store publish', {
        'definition': {
          'id': 'carries',
          'name': 'Carries',
          'slots': [
            {
              'id': 'carry',
              'exercise': 'suitcase-carry',
              'implementation': 'kettlebell',
              'targets': {'mass': _q('20', 'kg'), 'duration': _q('30', 's')},
              // The clock counts on past the target until the set is ended.
              'timing': {'metric': 'duration', 'overrun': 'continue'},
              'progression': {
                'preset': {'id': 'hold-30-60', 'revision': 1},
                'step': _q('4', 'kg'),
              },
            },
          ],
          'plan': {
            'id': 'pair',
            'type': 'sequence',
            'children': [
              {'id': 'left', 'type': 'effort', 'slot': 'carry', 'side': 'left'},
              {
                'id': 'right',
                'type': 'effort',
                'slot': 'carry',
                'side': 'right',
              },
            ],
          },
        },
        'expectedRevision': 0,
      });
      var day = 0;
      // One workout: both sides held for [held] seconds (the target when
      // null); returns what it started from and the accepted proposal.
      Future<({String mass, String seconds, String outcome})> workout([
        int? held,
      ]) async {
        day++;
        final date = '2026-10-${'$day'.padLeft(2, '0')}';
        var session =
            await run('store start', {
                  'id': 's$day',
                  'templateId': 'carries',
                  'revision': 1,
                  'startedAt': '${date}T12:00:00Z',
                })
                as Map<String, Object?>;
        final first = (session['sets']! as List).first as Map;
        for (final set
            in (session['sets']! as List).cast<Map<String, Object?>>()) {
          session =
              await run('store complete', {
                    'id': 's$day',
                    'expectedVersion': session['contentVersion'],
                    'setId': set['id'],
                    if (held == null)
                      'acceptSuggested': true
                    else
                      'actuals': {
                        'mass': at(set, ['suggested', 'mass']),
                        'duration': _q('$held', 's'),
                      },
                  })
                  as Map<String, Object?>;
        }
        await run('store finish', {
          'id': 's$day',
          'expectedVersion': session['contentVersion'],
          'finishedAt': '${date}T13:00:00Z',
        });
        final decision =
            await run('progression propose', {
                  'sessionId': 's$day',
                  'slotId': 'carry',
                })
                as Map<String, Object?>;
        equal(at(decision, ['rule', 'objective']), 'duration');
        equal(at(decision, ['rule', 'lever']), 'mass');
        await run('progression accept', {
          'sessionId': 's$day',
          'slotId': 'carry',
          'expectedVersion': decision['version'],
          'acceptedAt': '${date}T14:00:00Z',
        });
        return (
          mass: '${at(first, ['suggested', 'mass', 'value'])}',
          seconds: '${at(first, ['suggested', 'duration', 'value'])}',
          outcome: '${at(decision, ['proposal', 'outcome'])}',
        );
      }

      var w = await workout();
      equal((w.mass, w.seconds, w.outcome), ('20', '30', 'increaseObjective'));
      w = await workout();
      equal((w.mass, w.seconds, w.outcome), ('20', '45', 'increaseObjective'));
      // Cut short on a side: the targets stay.
      w = await workout(40);
      equal((w.mass, w.seconds, w.outcome), ('20', '60', 'failed'));
      // Both sides at the top: heavier, and back to the bottom of the range.
      w = await workout();
      equal((w.mass, w.seconds, w.outcome), ('20', '60', 'increaseLever'));
      w = await workout();
      equal((w.mass, w.seconds, w.outcome), ('24', '30', 'increaseObjective'));

      // Timed well past the top of the range while the target is still
      // low: the weight goes up at once, without working up the range.
      var session =
          await run('store start', {
                'id': 'timed',
                'templateId': 'carries',
                'revision': 1,
                'startedAt': '2026-10-20T12:00:00Z',
              })
              as Map<String, Object?>;
      const at_ = '2026-10-20T12:10:00Z';
      for (final set
          in (session['sets']! as List).cast<Map<String, Object?>>()) {
        equal(at(set, ['suggested', 'duration', 'value']), '45');
        final id =
            'clock-${'${set['id']}'.replaceAll(RegExp('[^a-z0-9]'), '-')}';
        var clock =
            await run('timer start', {
                  'id': id,
                  'sessionId': 'timed',
                  'setId': set['id'],
                  'at': at_,
                })
                as Map<String, Object?>;
        equal(at(clock, ['plan', 'overrun']), 'continue');
        clock =
            await run('timer resume', {
                  'id': id,
                  'expectedVersion': clock['version'],
                  'ownerId': 'test',
                  'at': at_,
                })
                as Map<String, Object?>;
        final paused =
            await run('timer pause', {
                  'id': id,
                  'expectedVersion': clock['version'],
                  'ownerId': 'test',
                  'elapsedMilliseconds': 70000,
                  'at': at_,
                })
                as Map<String, Object?>;
        clock = (paused['timer'] ?? paused) as Map<String, Object?>;
        equal(clock['status'], 'paused');
        clock =
            await run('timer end-effort', {
                  'id': id,
                  'expectedVersion': clock['version'],
                  'at': at_,
                })
                as Map<String, Object?>;
        equal(clock['termination'], 'overrun');
        await run('timer confirm', {
          'id': id,
          'expectedVersion': clock['version'],
          'expectedSessionVersion': session['contentVersion'],
          'at': at_,
          'acceptSuggested': true,
        });
        session =
            await run('store show', {'id': 'timed'}) as Map<String, Object?>;
      }
      equal(
        at((session['sets']! as List).first, ['actuals', 'duration', 'value']),
        '70',
      );
      await run('store finish', {
        'id': 'timed',
        'expectedVersion': session['contentVersion'],
        'finishedAt': '2026-10-20T13:00:00Z',
      });
      final jump =
          await run('progression propose', {
                'sessionId': 'timed',
                'slotId': 'carry',
              })
              as Map<String, Object?>;
      equal(at(jump, ['proposal', 'outcome']), 'increaseLever');
      final next = (at(jump, ['proposal', 'nextSets'])! as List).first;
      equal(at(next, ['mass', 'value']), '28');
      equal(at(next, ['duration', 'value']), '30');

      // A step of zero: the target stays at the bottom, anything from there
      // up is good, and only the top moves the weight.
      final fixed = DoubleProgressionRule.fromJson(
        DoubleRange.fromJson({
          'lower': _q('30', 's'),
          'upper': _q('60', 's'),
          'step': _q('0', 's'),
        }).compose(
          objective: 'duration',
          lever: 'mass',
          step: Quantity('4', 'kg'),
        ),
      );
      Metrics held(int seconds) => {
        'mass': Quantity('20', 'kg'),
        'duration': Quantity('$seconds', 's'),
      };
      DoubleProgressionProposal after(int left, int right) => fixed.evaluate(
        currentSets: [held(30), held(30)],
        results: [held(left), held(right)],
        failedSessions: 1,
      );
      equal(after(45, 59).outcome, 'hold');
      equal(after(45, 59).failedSessions, 0);
      equal(after(45, 59).nextSets.first['duration']!.enteredValue, '30');
      equal(after(25, 59).outcome, 'failed');
      equal(after(70, 60).outcome, 'increaseLever');
      equal(after(70, 60).nextSets.first['mass']!.enteredValue, '24');
      equal(after(70, 60).nextSets.first['duration']!.enteredValue, '30');
      rejects(
        () => DoubleRange.fromJson({
          'lower': _q('30', 's'),
          'upper': _q('60', 's'),
          'step': _q('-5', 's'),
        }),
      );
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('a threshold preset is its rule without the exercise settings', () {
    final preset = <String, Object?>{
      'metric': 'reps',
      'performance': {
        'direction': 'higher',
        'failureLimit': _q('5', 'rep'),
        'advancementLimit': _q('8', 'rep'),
      },
      'incrementBands': {
        'aggregation': {'mode': 'last'},
        'bands': [
          {'id': 'plenty', 'threshold': _q('10', 'rep'), 'multiplier': '2'},
        ],
      },
    };
    validatePresetRulePayload('threshold', preset);
    // Steps, bounds, scales and (without stages) the deload are not its.
    for (final extra in <Map<String, Object?>>[
      {
        'increments': {'mass': _q('2.5', 'kg')},
      },
      {
        'maximums': {'mass': _q('100', 'kg')},
      },
      {'equipmentStep': true},
      {'deloadAfter': 2},
      {
        'incrementBands': {
          'aggregation': {'mode': 'last'},
          'bands': [
            {
              'id': 'plenty',
              'threshold': _q('10', 'rep'),
              'increments': {'mass': _q('5', 'kg')},
            },
          ],
        },
      },
    ]) {
      rejects(
        () => validatePresetRulePayload('threshold', {...preset, ...extra}),
      );
    }
    final deload = DeloadRule.fromJson({
      'id': 'd',
      'after': 2,
      'percent': '15',
    });
    final rule = composeThresholdRule(
      preset,
      steps: {'mass': Quantity('5', 'lb')},
      equipmentStep: true,
      deload: deload,
    );
    final parsed = ThresholdRule.fromJson(rule);
    equal(parsed.increments['mass']!.enteredValue, '5');
    equal(parsed.deloadAfter, 2);
    jsonEqual(rule['deloadMetrics'], ['mass']);
    // A band is the exercise's step times its multiplier, in its unit.
    jsonEqual(
      at((at(rule, ['incrementBands', 'bands'])! as List).single, [
        'increments',
        'mass',
        'entered',
      ]),
      {'value': '10', 'unit': 'lb'},
    );
    // Another step, equipment use or deload is the same track; another
    // lever or limit is not.
    final other = composeThresholdRule(
      preset,
      steps: {'mass': Quantity('2.5', 'kg')},
    );
    jsonEqual(thresholdIdentity(rule), thresholdIdentity(other));
    check(
      jsonEncode(thresholdIdentity(rule)) !=
          jsonEncode(
            thresholdIdentity(
              composeThresholdRule(
                preset,
                steps: {'load': Quantity('2.5', 'kg')},
              ),
            ),
          ),
      'another lever is another track',
    );
    // A staged rule keeps what follows its last stage; the exercise names
    // no deload for it.
    final staged = <String, Object?>{
      'metric': 'reps',
      'performance': {
        'direction': 'higher',
        'failureLimit': _q('15', 'rep'),
        'advancementLimit': _q('15', 'rep'),
      },
      'aggregation': {'mode': 'total'},
      'failureAggregation': {'mode': 'total'},
      'deloadAfter': 1,
      'stages': {
        'lever': 'scheme',
        'order': [
          {
            'value': 'triples',
            'failureLimit': _q('15', 'rep'),
            'advancementLimit': _q('15', 'rep'),
          },
          {
            'value': 'doubles',
            'failureLimit': _q('12', 'rep'),
            'advancementLimit': _q('12', 'rep'),
          },
        ],
      },
    };
    validatePresetRulePayload('threshold', staged);
    composeThresholdRule(staged, steps: {'mass': Quantity('2.5', 'kg')});
    rejects(
      () => composeThresholdRule(
        staged,
        steps: {'mass': Quantity('2.5', 'kg')},
        deload: deload,
      ),
    );
  });

  test(
    'a threshold rule takes step, equipment and deload from the exercise',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-slotthr-');
      final db = '${dir.path}/db.sqlite';
      Future<Object?> run(String command, Map<String, Object?> fields) async =>
          (await executeCommand(command, {
            'schemaVersion': 1,
            'database': db,
            ...fields,
          }))['data'];
      try {
        await run('equipment publish', {
          'equipment': {'id': 'gym-bar-1', 'name': 'Barbell'},
          'expectedRevision': 0,
        });
        await run('gym publish', {
          'gym': {'id': 'garage', 'name': 'Garage'},
          'expectedRevision': 0,
        });
        // Bar 20 kg with pairs of 20, 20, 10, 10 and 5: every 10 kg to 150.
        await run('instance publish', {
          'instance': example('load-context-instance')['instance'],
          'expectedRevision': 0,
        });
        await run('preset publish', {
          'preset': {
            'id': 'all-eights',
            'name': 'Every set at 8 reps',
            'ruleType': 'threshold',
            'rule': {
              'metric': 'reps',
              'performance': {
                'direction': 'higher',
                'failureLimit': _q('5', 'rep'),
                'advancementLimit': _q('8', 'rep'),
              },
              'incrementBands': {
                'aggregation': {'mode': 'last'},
                'bands': [
                  {
                    'id': 'plenty',
                    'threshold': _q('12', 'rep'),
                    'multiplier': '2',
                  },
                ],
              },
            },
          },
          'expectedRevision': 0,
        });
        await run('deload save', {
          'deload': {'id': 'two-fails', 'after': 2, 'percent': '10'},
        });
        Map<String, Object?> workout(Map<String, Object?> settings) {
          final d = copyJson(
            jsonObject(example('upper-a')['definition'], 'definition'),
          );
          ((d['slots']! as List).first
              as Map<String, Object?>)['progression'] = {
            'preset': {'id': 'all-eights', 'revision': 1},
            ...settings,
          };
          return d;
        }

        // The rule alone does not progress an exercise: it needs the step.
        try {
          await run('store publish', {
            'definition': workout({}),
            'expectedRevision': 0,
          });
          throw StateError('a threshold preset without a step was accepted');
        } on BodyTmiException catch (e) {
          equal(e.code, 'validation');
        }
        await run('store publish', {
          'definition': workout({
            'step': _q('2.5', 'kg'),
            'equipmentStep': true,
            'equipmentMaximum': true,
            'deload': 'two-fails',
          }),
          'expectedRevision': 0,
        });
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
          return await run('progression propose', {
                'sessionId': id,
                'slotId': 'bench-heavy',
              })
              as Map<String, Object?>;
        }

        String next(Map<String, Object?> decision) =>
            '${at((at(decision, ['proposal', 'nextSets'])! as List).first, ['mass', 'value'])}';
        Future<void> answer(String id, Map<String, Object?> d, bool accept) =>
            run(accept ? 'progression accept' : 'progression decline', {
              'sessionId': id,
              'slotId': 'bench-heavy',
              'expectedVersion': d['version'],
              accept ? 'acceptedAt' : 'declinedAt':
                  '2026-10-${'$day'.padLeft(2, '0')}T14:00:00Z',
            });

        // No equipment chosen: the exercise's own step.
        var d = await done('s1', 1, 8, bound: false);
        equal(d['ruleType'], 'threshold');
        equal(at(d, ['rule', 'deloadAfter']), 2);
        jsonEqual(at(d, ['rule', 'deloadMetrics']), ['mass']);
        equal(at(d, ['preset', 'id']), 'all-eights');
        equal(next(d), '62.5');
        await answer('s1', d, false);
        // On the bar: the next weight its plates make.
        d = await done('s2', 1, 8);
        equal(next(d), '70');
        await answer('s2', d, true);
        // A different step and no equipment use: the same track, no
        // reconciliation; twelve reps on the last set doubles the step.
        await run('store publish', {
          'definition': workout({'step': _q('5', 'kg')}),
          'expectedRevision': 1,
        });
        d = await done('s3', 2, 12);
        equal(next(d), '80');
        await answer('s3', d, true);
        // The archive (presets, deloads, decisions) still validates.
        await run('archive export', {'destination': '${dir.path}/out.json'});
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  test('a level ladder takes only its deload from the exercise', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-slotord-');
    final db = '${dir.path}/db.sqlite';
    Future<Object?> run(String command, Map<String, Object?> fields) async =>
        (await executeCommand(command, {
          'schemaVersion': 1,
          'database': db,
          ...fields,
        }))['data'];
    try {
      final full = jsonObject(example('ordinal-practice')['rule'], 'rule');
      final ladder = {...full}..remove('deloadAfter');
      Map<String, Object?> preset(Map<String, Object?> rule) => {
        'preset': {'id': 'bands', 'ruleType': 'ordinal', 'rule': rule},
        'expectedRevision': 0,
      };
      // How many failures bring a deload is not the ladder's to say.
      try {
        await run('preset publish', preset(full));
        throw StateError('an ordinal preset with deloadAfter was accepted');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
      await run('preset publish', preset(ladder));
      await run('deload save', {
        'deload': {'id': 'two-fails', 'after': 2, 'percent': '10'},
      });
      Map<String, Object?> workout(Map<String, Object?> settings) {
        final d = copyJson(
          jsonObject(example('ordinal-practice')['definition'], 'definition'),
        );
        ((d['slots']! as List).single
            as Map<String, Object?>)['progression'] = {
          'preset': {'id': 'bands', 'revision': 1},
          ...settings,
        };
        return d;
      }

      // A ladder has no step to take from the exercise.
      try {
        await run('store publish', {
          'definition': workout({'step': _q('2.5', 'kg')}),
          'expectedRevision': 0,
        });
        throw StateError('a step on a ladder was accepted');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
      await run('store publish', {
        'definition': workout({'deload': 'two-fails'}),
        'expectedRevision': 0,
      });
      var day = 0;
      Future<Map<String, Object?>> done(
        String id,
        int revision,
        int reps,
      ) async {
        day++;
        final date = '2026-10-${'$day'.padLeft(2, '0')}';
        var session =
            await run('store start', {
                  'id': id,
                  'templateId': 'ordinal-practice',
                  'revision': revision,
                  'startedAt': '${date}T12:00:00Z',
                })
                as Map<String, Object?>;
        for (final set
            in (session['sets']! as List).cast<Map<String, Object?>>()) {
          session =
              await run('store complete', {
                    'id': id,
                    'expectedVersion': session['contentVersion'],
                    'setId': set['id'],
                    if (set['role'] == 'work')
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
        final d =
            await run('progression propose', {'sessionId': id, 'slotId': 'row'})
                as Map<String, Object?>;
        await run('progression accept', {
          'sessionId': id,
          'slotId': 'row',
          'expectedVersion': d['version'],
          'acceptedAt': '${date}T14:00:00Z',
        });
        return d;
      }

      String next(Map<String, Object?> d) =>
          '${at((at(d, ['proposal', 'nextSets'])! as List).first, ['mass', 'value'])}';
      var d = await done('s1', 1, 8);
      equal(at(d, ['rule', 'deloadAfter']), 2);
      equal(at(d, ['rule', 'deloadLevel']), 'band-a');
      equal(at(d, ['preset', 'id']), 'bands');
      equal(next(d), '22.5');
      // Two failed workouts in a row: back to the level the ladder names.
      d = await done('s2', 1, 3);
      equal(at(d, ['proposal', 'outcome']), 'failed');
      d = await done('s3', 1, 3);
      equal(at(d, ['proposal', 'outcome']), 'deload');
      equal(next(d), '20');
      // Without a deload on the exercise nothing is ever reduced, and
      // taking it away needs no reconciliation.
      await run('store publish', {
        'definition': workout({}),
        'expectedRevision': 1,
      });
      d = await done('s4', 2, 8);
      equal(next(d), '22.5');
      check(!(d['rule']! as Map).containsKey('deloadLevel'), 'no deload');
      for (final id in ['s5', 's6', 's7']) {
        d = await done(id, 2, 3);
        equal(at(d, ['proposal', 'outcome']), 'failed');
        equal(next(d), '22.5');
      }
      await run('archive export', {'destination': '${dir.path}/out.json'});
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('rules saved complete before the change still read and work', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-oldrule-');
    final db = '${dir.path}/db.sqlite';
    Future<Object?> run(String command, Map<String, Object?> fields) async =>
        (await executeCommand(command, {
          'schemaVersion': 1,
          'database': db,
          ...fields,
        }))['data'];
    try {
      final complete = jsonObject(
        example('double-progression')['rule'],
        'rule',
      );
      // As an older profile holds it: written without today's check.
      final store = await TrainingStore.open(db);
      await store.insertProgressionPresetRevision(
        ProgressionPresetRevision.publish(
          ProgressionPreset.fromJson({
            'id': 'old-double',
            'name': 'Double 8–12 reps, +2.5 kg',
            'ruleType': 'double',
            'rule': complete,
          }),
        ),
      );
      await store.insertProgressionPresetRevision(
        ProgressionPresetRevision.publish(
          ProgressionPreset.fromJson({
            'id': 'old-unused',
            'ruleType': 'double',
            'rule': complete,
          }),
        ),
      );
      await store.close();
      // One that nothing uses can be deleted for good, by itself.
      await run('preset delete', {'id': 'old-unused', 'confirm': true});
      final listed = (await run('preset list', {}))! as List;
      equal(at(listed.single, ['preset', 'rule', 'leverStep', 'value']), '2.5');
      // A new preset cannot be saved that way.
      try {
        await run('preset publish', {
          'preset': {'id': 'new', 'ruleType': 'double', 'rule': complete},
          'expectedRevision': 0,
        });
        throw StateError('a complete rule was saved as a new preset');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
      // A workout pins it without settings, as it always did.
      final d = copyJson(
        jsonObject(example('upper-a')['definition'], 'definition'),
      );
      final slot = (d['slots']! as List).first as Map<String, Object?>;
      slot['progression'] = {
        'preset': {'id': 'old-double', 'revision': 1},
      };
      await run('store publish', {'definition': d, 'expectedRevision': 0});
      var session =
          await run('store start', {
                'id': 's1',
                'templateId': 'upper-a',
                'revision': 1,
                'startedAt': '2026-10-01T12:00:00Z',
              })
              as Map<String, Object?>;
      for (final set
          in (session['sets']! as List).cast<Map<String, Object?>>()) {
        session =
            await run('store complete', {
                  'id': 's1',
                  'expectedVersion': session['contentVersion'],
                  'setId': set['id'],
                  'acceptSuggested': true,
                })
                as Map<String, Object?>;
      }
      await run('store finish', {
        'id': 's1',
        'expectedVersion': session['contentVersion'],
        'finishedAt': '2026-10-01T13:00:00Z',
      });
      final decision =
          await run('progression propose', {
                'sessionId': 's1',
                'slotId': slot['id'],
              })
              as Map<String, Object?>;
      equal(at(decision, ['rule', 'leverStep', 'value']), '2.5');
      equal(at(decision, ['rule', 'deloadAfter']), 3);
      equal(at(decision, ['rule', 'upper', 'value']), '12');
      equal(at(decision, ['preset', 'id']), 'old-double');
      // It takes nothing from the exercise.
      slot['progression'] = {
        'preset': {'id': 'old-double', 'revision': 1},
        'step': _q('5', 'kg'),
      };
      try {
        await run('store publish', {'definition': d, 'expectedRevision': 1});
        throw StateError('settings on a complete rule were accepted');
      } on BodyTmiException catch (e) {
        equal(e.code, 'validation');
      }
      await run('archive export', {'destination': '${dir.path}/out.json'});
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
