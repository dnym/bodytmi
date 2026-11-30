import 'dart:convert';
import 'dart:io';
import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';
import 'fixtures.dart';
import 'support.dart';

Map<String, Object?> _q(String v, String u) => {'value': v, 'unit': u};

Map<String, Object?> _share(String factor) => {
  'load': {
    'of': 'trainingMax',
    'trainingMax': 'squat',
    'factor': factor,
    'roundTo': _q('2.5', 'kg'),
    'rounding': 'nearest',
  },
};

final _workout = {
  'id': 'squat-day',
  'name': 'Squat day',
  'slots': [
    {
      'id': 'squat',
      'exercise': 'squat',
      'implementation': 'barbell',
      'targets': {'load': _q('20', 'kg'), 'reps': _q('5', 'rep')},
    },
  ],
  'plan': {
    'id': 'workout',
    'type': 'sequence',
    'children': [
      {
        'id': 'a',
        'type': 'effort',
        'slot': 'squat',
        'relative': _share('0.65'),
      },
      {
        'id': 'b',
        'type': 'effort',
        'slot': 'squat',
        'relative': _share('0.75'),
      },
      {
        'id': 'c',
        'type': 'effort',
        'slot': 'squat',
        'relative': _share('0.85'),
        'objectives': {
          'reps': {
            'mode': 'maxEffort',
            'unit': 'rep',
            'minimum': _q('5', 'rep'),
          },
        },
      },
    ],
  },
};

Map<String, Object?> _program({bool declare = true}) => {
  'id': 'tm-program',
  'name': 'Training max programme',
  'plan': {
    'id': 'week',
    'type': 'group',
    'children': [
      {'id': 'day', 'type': 'day', 'templateId': 'squat-day', 'revision': 1},
    ],
  },
  if (declare)
    'trainingMaxes': {
      'squat': {
        'initial': _q('100', 'kg'),
        'rule': {
          'day': 'day',
          'slot': 'squat',
          'metric': 'reps',
          'bands': [
            {'minimum': _q('0', 'rep'), 'increment': _q('0', 'kg')},
            {'minimum': _q('2', 'rep'), 'increment': _q('2.5', 'kg')},
            {'minimum': _q('6', 'rep'), 'increment': _q('5', 'kg')},
          ],
        },
      },
    },
};

void trainingMaxTests() {
  test(
    'training maxes set loads, step from AMRAP bands and stay frozen',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-tm-');
      final store = await TrainingStore.open('${dir.path}/db.sqlite');
      try {
        final training = StoredTrainingService(store);
        final programs = ProgramService(store);
        final maxes = TrainingMaxService(store);
        await training.publish(WorkoutDefinition.fromJson(_workout), 0);
        // A programme must declare the training maxes its workouts use.
        try {
          await programs.publish(
            ProgramDefinition.fromJson(_program(declare: false)),
            0,
          );
          throw StateError('expected validation');
        } on BodyTmiException catch (e) {
          equal(e.code, 'validation');
        }
        await programs.publish(ProgramDefinition.fromJson(_program()), 0);
        // Outside a run there is no training max to take a share of.
        try {
          await training.start('adhoc', 'squat-day', 1, instant(1));
          throw StateError('expected validation');
        } on BodyTmiException catch (e) {
          equal(e.code, 'validation');
        }
        var run = await programs.create(
          'r',
          'tm-program',
          1,
          instant(1),
          loop: true,
        );
        Future<TrainingSession> day(String id, int at, int lastReps) async {
          run = await programs.run('r');
          var s = await programs.start(
            'r',
            run.contentVersion,
            id,
            instant(at),
          );
          s = await training.edit(id, s.contentVersion, (s) {
            for (final set in s.sets) {
              s = const TrainingService().complete(s, set.id, {
                'load': set.suggested['load']!,
                'reps': Quantity.fromJson(
                  _q(set.id.endsWith('/c') ? '$lastReps' : '5', 'rep'),
                ),
              });
            }
            return s.finish(instant(at).add(const Duration(hours: 1)));
          });
          return s;
        }

        final first = await day('s1', 2, 7);
        jsonEqual(
          [for (final s in first.sets) s.suggested['load']!.enteredValue],
          ['65', '75', '85'],
        );
        equal(first.trainingMaxInputs['squat']!.sequence, 0);
        final proposal = await maxes.propose('r', 'squat', 's1');
        jsonEqual(proposal['next'], _q('105', 'kg'));
        final entry = await maxes.apply(
          'r',
          'squat',
          's1',
          expectedSequence: 0,
          at: instant(3),
          confirm: true,
        );
        equal(entry.sequence, 1);
        // A retry returns the same entry; a session moves it once.
        jsonEqual(
          (await maxes.apply(
            'r',
            'squat',
            's1',
            expectedSequence: 0,
            at: instant(4),
            confirm: true,
          )).toJson(),
          entry.toJson(),
        );
        final second = await day('s2', 5, 3);
        // 105 kg: 68.25, 78.75, 89.25 to the nearest 2.5 kg.
        jsonEqual(
          [for (final s in second.sets) s.suggested['load']!.enteredValue],
          ['67.5', '80', '90'],
        );
        equal(second.trainingMaxInputs['squat']!.sequence, 1);
        // Stale sequence conflicts; a manual value lowers it.
        try {
          await maxes.apply(
            'r',
            'squat',
            's2',
            expectedSequence: 0,
            at: instant(6),
            confirm: true,
          );
          throw StateError('expected conflict');
        } on BodyTmiException catch (e) {
          equal(e.code, 'conflict');
        }
        await maxes.set(
          'r',
          'squat',
          Quantity.fromJson(_q('90', 'kg')),
          expectedSequence: 1,
          at: instant(6),
          confirm: true,
          reason: 'Stalled for a cycle.',
        );
        final values = await maxes.values('r');
        jsonEqual(values.single['value'], _q('90', 'kg'));
        // The earlier session keeps what it froze.
        equal(
          (await training.session(
            's2',
          )).sets.first.suggested['load']!.enteredValue,
          '67.5',
        );

        // Archives check chains and frozen inputs.
        final archive = await training.exportArchive();
        TrainingArchive.fromJson(archive.toJson());
        final forged = jsonDecode(jsonEncode(archive.toJson())) as Map;
        final sessions = forged['sessions'] as List;
        final s2 = sessions.firstWhere((s) => (s as Map)['id'] == 's2') as Map;
        ((s2['trainingMaxInputs'] as Map)['squat'] as Map)['value'] = _q(
          '110',
          'kg',
        );
        rejects(() => TrainingArchive.fromJson(forged.cast<String, Object?>()));
      } finally {
        await store.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
