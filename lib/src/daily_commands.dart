import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

import 'timing_runner.dart';

/// Practice and activity commands (stage 5).
const dailyCommandNames = [
  'practice define',
  'practice box-breathing',
  'practice show',
  'practice list',
  'practice start',
  'practice run',
  'practice recover',
  'practice end',
  'practice confirm',
  'practice save-if-done',
  'practice rate',
  'practice abandon',
  'practice log',
  'practice session',
  'practice sessions',
  'practice usage',
  'practice archive',
  'practice unarchive',
  'practice archived',
  'practice delete',
  'practice delete-session',
  'activity record',
  'activity update',
  'activity delete',
  'activity show',
  'activity list',
  'activity summary',
  'activity import-validate',
  'activity import-preview',
  'activity import-apply',
  'water cups',
  'water set-cups',
  'water drink',
  'water day',
  'water sweat-rate',
  'water settings',
  'water set-settings',
  'water set-extra',
];

Future<Map<String, Object?>> executeDaily(
  String command,
  Map<String, Object?> request,
) async {
  const pure = {'activity import-validate'};
  final fields = switch (command) {
    'practice define' => {'practice', 'expectedRevision'},
    'practice show' => {'practiceId', 'revision'},
    'practice list' => <String>{},
    'practice start' => {
      'id',
      'practiceId',
      'revision',
      'at',
      'before',
      'trackId',
      'durationSeconds',
      'openEnded',
    },
    'practice box-breathing' => {
      'id',
      'secondsPerSide',
      'durationSeconds',
      'expectedRevision',
    },
    'practice run' => {'id', 'runForMilliseconds', 'stream'},
    'practice recover' => {'id', 'at', 'adjustmentMilliseconds'},
    'practice end' => {'id', 'at'},
    'practice save-if-done' => {'id', 'at'},
    'practice rate' => {'id', 'expectedVersion', 'after', 'notes'},
    'practice confirm' => {'id', 'expectedVersion', 'at', 'after', 'notes'},
    'practice abandon' => {'id', 'expectedVersion', 'confirm'},
    'practice log' => {
      'id',
      'practiceId',
      'revision',
      'at',
      'milliseconds',
      'before',
      'after',
      'notes',
    },
    'practice session' => {'id'},
    'practice sessions' => {'from', 'until', 'status'},
    'practice usage' || 'practice unarchive' => {'practiceId'},
    'practice archive' => {'practiceId', 'at'},
    'practice archived' => <String>{},
    'practice delete' => {'practiceId', 'confirm', 'withHistory'},
    'practice delete-session' => {'id', 'expectedVersion', 'confirm'},
    'activity record' => {'activity'},
    'activity update' => {'id', 'expectedVersion', 'activity'},
    'activity delete' => {'id', 'expectedVersion', 'confirm'},
    'activity show' => {'id'},
    'activity list' => {'from', 'until'},
    'activity summary' => {'from', 'until'},
    'activity import-validate' => {'document'},
    'activity import-preview' => {'document'},
    'activity import-apply' => {'document', 'onChanged', 'confirm'},
    'water cups' => <String>{},
    'water set-cups' => {'cups', 'expectedRevision'},
    'water drink' => {'id', 'at', 'volume'},
    'water day' => {'date'},
    'water settings' => <String>{},
    'water set-settings' => {'exerciseRule', 'expectedRevision'},
    'water set-extra' => {'date', 'hot', 'sauna', 'expectedRevision'},
    'water sweat-rate' => {
      'sessionId',
      'context',
      'windowMinutes',
      'fluid',
      'urine',
    },
    _ => invalid('Unknown command.'),
  };
  checkKeys(request, {
    'schemaVersion',
    if (!pure.contains(command)) 'database',
    ...fields,
  });
  int integer(String key, {int min = 1}) {
    final value = request[key];
    if (value is! int || value < min)
      invalid('$key must be an integer >= $min.');
    return value;
  }

  int? optionalInt(String key, {int min = 1}) =>
      request[key] == null ? null : integer(key, min: min);
  String? date(String key) =>
      request[key] == null ? null : checkDate(request[key], key);
  Map<String, Object?> ok(Object? data) => {'schemaVersion': 1, 'data': data};

  if (command == 'activity import-validate') {
    final d = ActivityImportDocument.fromJson(request['document']);
    return ok({
      'format': activityImportFormat,
      'namespace': d.namespace,
      'activities': d.activities.length,
    });
  }

  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final practices = PracticeService(store);
    final activities = ActivityService(store);
    final timing = TimingService(store);
    Future<Map<String, Object?>> sessionView(String id) async {
      final s = await practices.session(id);
      return {
        ...s.toJson(),
        if (s.clockId != null)
          'clock': {
            ...(await timing.show(s.clockId!)).toViewJson(),
            'requiresRecovery':
                (await timing.show(s.clockId!)).status == 'running',
          },
      };
    }

    switch (command) {
      case 'practice define':
        return ok(
          (await practices.define(
            PracticeDefinition.fromJson(request['practice']),
            integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'practice box-breathing':
        return ok(
          (await practices.define(
            boxBreathingPractice(
              id: request['id'] == null
                  ? 'box-breathing'
                  : identifier(request, 'id'),
              secondsPerSide: integer('secondsPerSide'),
              durationSeconds: optionalInt('durationSeconds') ?? 300,
            ),
            integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'practice show':
        return ok(
          (await practices.revision(
            identifier(request, 'practiceId'),
            optionalInt('revision'),
          )).toJson(),
        );
      case 'practice list':
        final latest = <String, PracticeRevision>{};
        for (final r in await practices.revisions()) {
          if ((latest[r.practice.id]?.number ?? 0) < r.number)
            latest[r.practice.id] = r;
        }
        final archivedPractices = (await practices.archivedIds()).toSet();
        return ok([
          for (final r in latest.values)
            {
              ...r.toJson(),
              if (archivedPractices.contains(r.practice.id)) 'archived': true,
            },
        ]);
      case 'practice usage':
        return ok(await practices.usage(identifier(request, 'practiceId')));
      case 'practice archive':
        return ok(
          await practices.archive(
            identifier(request, 'practiceId'),
            parseInstant(request['at'], 'at'),
          ),
        );
      case 'practice unarchive':
        return ok(await practices.unarchive(identifier(request, 'practiceId')));
      case 'practice archived':
        return ok(await practices.archivedIds());
      case 'practice delete':
        final withHistory = request['withHistory'] ?? false;
        if (withHistory is! bool) invalid('withHistory is a boolean.');
        return ok({
          'deleted': await practices.deletePractice(
            identifier(request, 'practiceId'),
            confirm: request['confirm'] == true,
            withHistory: withHistory,
          ),
        });
      case 'practice delete-session':
        return ok(
          await practices.deleteSession(
            identifier(request, 'id'),
            integer('expectedVersion'),
            confirm: request['confirm'] == true,
          ),
        );
      case 'practice start':
        final started = await practices.start(
          id: identifier(request, 'id'),
          practiceId: identifier(request, 'practiceId'),
          revision: optionalInt('revision'),
          at: requiredString(request, 'at'),
          before: request['before'],
          trackId: request['trackId'] == null
              ? null
              : identifier(request, 'trackId'),
          durationSeconds: optionalInt('durationSeconds'),
          openEnded: switch (request['openEnded']) {
            null => false,
            final bool b => b,
            _ => invalid('openEnded is a boolean.'),
          },
        );
        return ok({
          ...started.session.toJson(),
          'clock': started.clock.toViewJson(),
        });
      case 'practice run':
        final s = await practices.session(identifier(request, 'id'));
        if (s.status != 'active')
          invalid('The practice session is not active.');
        final clock = await timing.show(s.clockId!);
        final stream = request['stream'] ?? false;
        if (stream is! bool) invalid('stream is a boolean.');
        return ok(
          await runTiming(
            store,
            clock.id,
            clock.version,
            runForMilliseconds: optionalInt('runForMilliseconds'),
            stream: stream,
          ),
        );
      case 'practice recover':
        final s = await practices.session(identifier(request, 'id'));
        final clock = await timing.show(s.clockId!);
        return ok(
          (await timing.recover(
            clock.id,
            clock.version,
            parseInstant(request['at'], 'at'),
            adjustmentMilliseconds: optionalInt(
              'adjustmentMilliseconds',
              min: 0,
            ),
          )).toViewJson(),
        );
      case 'practice end':
        final s = await practices.session(identifier(request, 'id'));
        final clock = await timing.show(s.clockId!);
        if (clock.status == 'awaitingConfirmation')
          return ok(clock.toViewJson());
        if (clock.status == 'running')
          invalid('The clock is running; pause it or recover it first.');
        return ok(
          (await practices.end(
            s.id,
            clock.version,
            parseInstant(request['at'], 'at'),
          )).toViewJson(),
        );
      case 'practice confirm':
        final notes = request['notes'];
        if (notes != null && notes is! String) invalid('notes is text.');
        await practices.confirm(
          identifier(request, 'id'),
          integer('expectedVersion'),
          requiredString(request, 'at'),
          after: request['after'],
          notes: notes as String?,
        );
        return ok(await sessionView(identifier(request, 'id')));
      case 'practice save-if-done':
        await practices.saveIfDone(
          identifier(request, 'id'),
          requiredString(request, 'at'),
        );
        return ok(await sessionView(identifier(request, 'id')));
      case 'practice rate':
        final notes = request['notes'];
        if (notes != null && notes is! String) invalid('notes is text.');
        await practices.rate(
          identifier(request, 'id'),
          integer('expectedVersion'),
          after: request['after'],
          notes: notes as String?,
        );
        return ok(await sessionView(identifier(request, 'id')));
      case 'practice abandon':
        if (request['confirm'] != true)
          invalid('Abandoning a practice session requires confirm:true.');
        await practices.abandon(
          identifier(request, 'id'),
          integer('expectedVersion'),
        );
        return ok(await sessionView(identifier(request, 'id')));
      case 'practice log':
        final notes = request['notes'];
        if (notes != null && notes is! String) invalid('notes is text.');
        return ok(
          (await practices.log(
            id: identifier(request, 'id'),
            practiceId: identifier(request, 'practiceId'),
            revision: optionalInt('revision'),
            at: requiredString(request, 'at'),
            milliseconds: integer('milliseconds', min: 0),
            before: request['before'],
            after: request['after'],
            notes: notes as String?,
          )).toJson(),
        );
      case 'practice session':
        return ok(await sessionView(identifier(request, 'id')));
      case 'practice sessions':
        final from = date('from'), until = date('until');
        return ok([
          for (final s in await practices.sessions())
            if ((from == null || s.date.compareTo(from) >= 0) &&
                (until == null || s.date.compareTo(until) < 0) &&
                (request['status'] == null || s.status == request['status']))
              s.toJson(),
        ]);
      case 'activity record':
        return ok(
          (await activities.add(
            jsonObject(request['activity'], 'activity'),
          )).describe(),
        );
      case 'activity update':
        return ok(
          (await activities.update(
            identifier(request, 'id'),
            integer('expectedVersion'),
            jsonObject(request['activity'], 'activity'),
          )).describe(),
        );
      case 'activity delete':
        if (request['confirm'] != true)
          invalid('Deleting an activity requires confirm:true.');
        await activities.delete(
          identifier(request, 'id'),
          integer('expectedVersion'),
        );
        return ok({'deleted': identifier(request, 'id')});
      case 'activity show':
        return ok(
          (await activities.record(identifier(request, 'id'))).toJson(),
        );
      case 'activity list':
        return ok([
          for (final r in await store.activityRecords(
            fromDate: date('from'),
            untilDate: date('until'),
          ))
            r.describe(),
        ]);
      case 'activity summary':
        return ok(
          await activities.summary(
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
          ),
        );
      case 'activity import-preview':
        return ok(
          await ActivityImportService(
            store,
          ).preview(ActivityImportDocument.fromJson(request['document'])),
        );
      case 'activity import-apply':
        return ok(
          await ActivityImportService(store).apply(
            ActivityImportDocument.fromJson(request['document']),
            onChanged: (request['onChanged'] ?? 'reject') as String,
            confirm: request['confirm'] == true,
          ),
        );
      case 'water cups':
        return ok(await WaterService(store).cups());
      case 'water set-cups':
        return ok(
          (await WaterService(store).setCups(
            parseWaterCups(request['cups']),
            integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'water drink':
        parseInstant(request['at'], 'at');
        return ok(
          (await WaterService(store).drink(
            id: identifier(request, 'id'),
            at: requiredString(request, 'at'),
            volume: Quantity.fromJson(request['volume']),
          )).toJson(),
        );
      case 'water sweat-rate':
        return ok(
          await WaterService(store).sweatRate(
            requiredString(request, 'sessionId'),
            context: request['context'] == null
                ? 'training'
                : identifier(request, 'context'),
            windowMinutes: optionalInt('windowMinutes') ?? 120,
            fluid: request['fluid'] == null
                ? null
                : Quantity.fromJson(request['fluid']),
            urine: request['urine'] == null
                ? null
                : Quantity.fromJson(request['urine']),
          ),
        );
      case 'water settings':
        return ok(await WaterService(store).settings());
      case 'water set-settings':
        return ok(
          (await WaterService(store).setSettings(
            requiredString(request, 'exerciseRule'),
            integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'water set-extra':
        return ok(
          (await WaterService(store).setExtra(
            checkDate(request['date'], 'date'),
            hot: optionalInt('hot'),
            sauna: optionalInt('sauna'),
            expectedRevision: integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'water day':
        return ok(
          await WaterService(store).day(checkDate(request['date'], 'date')),
        );
    }
    invalid('Unknown command.');
  } finally {
    await store.close();
  }
}
