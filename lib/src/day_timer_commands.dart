import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

/// Timers through the day (sit/stand, breaks). Chimes belong to the GUI.
const dayTimerCommandNames = [
  'day-timer preview',
  'day-timer define',
  'day-timer show',
  'day-timer list',
  'day-timer start',
  'day-timer act',
  'day-timer active',
  'day-timer run',
  'day-timer runs',
  'day-timer delete-run',
  'day-timer archive',
  'day-timer unarchive',
  'day-timer delete',
];

Future<Map<String, Object?>> executeDayTimer(
  String command,
  Map<String, Object?> request,
) async {
  final fields = switch (command) {
    'day-timer preview' => {'timer', 'at'},
    'day-timer define' => {'timer', 'expectedRevision'},
    'day-timer show' => {'timerId', 'revision'},
    'day-timer list' => <String>{},
    'day-timer start' => {'id', 'timerId', 'at'},
    'day-timer act' => {
      'id',
      'expectedVersion',
      'expectedIndex',
      'at',
      'action',
      'level',
      'seconds',
    },
    'day-timer active' => {'at'},
    'day-timer run' => {'id', 'at'},
    'day-timer runs' => {'from', 'until'},
    'day-timer delete-run' => {'id', 'expectedVersion', 'confirm'},
    'day-timer archive' => {'timerId', 'at'},
    'day-timer unarchive' => {'timerId'},
    'day-timer delete' => {'timerId', 'withHistory', 'confirm'},
    _ => invalid('Unknown command.'),
  };
  checkKeys(request, {
    'schemaVersion',
    if (command != 'day-timer preview') 'database',
    ...fields,
  });
  Map<String, Object?> ok(Object? data) => {'schemaVersion': 1, 'data': data};
  int integer(String key, {int min = 1}) {
    final v = request[key];
    if (v is! int || v < min) invalid('$key must be an integer >= $min.');
    return v;
  }

  void confirmed() {
    if (request['confirm'] != true) invalid('Deleting requires confirm:true.');
  }

  DateTime at() => parseInstant(request['at'], 'at');

  if (command == 'day-timer preview') {
    final timer = DayTimer.fromJson(request['timer']);
    final run = DayTimerRun.fromJson({
      'schemaVersion': 1,
      'id': 'preview',
      'version': 1,
      'timer': {'id': timer.id, 'revision': 1},
      'startedAt': requiredString(request, 'at'),
      'events': <Object?>[],
    });
    return ok(dayTimerState(run, timer, at()));
  }

  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final service = DayTimerService(store);
    switch (command) {
      case 'day-timer define':
        return ok(
          (await service.define(
            DayTimer.fromJson(request['timer']),
            integer('expectedRevision', min: 0),
          )).toJson(),
        );
      case 'day-timer show':
        return ok(
          (await service.revision(
            identifier(request, 'timerId'),
            request['revision'] == null ? null : integer('revision'),
          )).toJson(),
        );
      case 'day-timer list':
        final archived = await service.archivedIds();
        final latest = {
          for (final r in await service.revisions()) r.timer.id: r,
        };
        final runs = await service.runs();
        return ok([
          for (final r in latest.values)
            {
              ...r.toJson(),
              'archived': archived.contains(r.timer.id),
              'runs': runs.where((x) => x.timerId == r.timer.id).length,
            },
        ]);
      case 'day-timer start':
        final r = await service.start(
          identifier(request, 'id'),
          identifier(request, 'timerId'),
          requiredString(request, 'at'),
        );
        return ok(await service.view(r, at()));
      case 'day-timer act':
        final r = await service.act(
          identifier(request, 'id'),
          integer('expectedVersion'),
          {
            'at': request['at'],
            'action': request['action'],
            for (final k in ['level', 'seconds'])
              if (request.containsKey(k)) k: request[k],
          },
          expectedIndex: request['expectedIndex'] == null
              ? null
              : integer('expectedIndex', min: 0),
        );
        return ok(await service.view(r, at()));
      case 'day-timer active':
        return ok(await service.active(at()));
      case 'day-timer run':
        return ok(
          await service.view(
            await service.run(identifier(request, 'id')),
            at(),
          ),
        );
      case 'day-timer runs':
        String? date(String key) =>
            request[key] == null ? null : checkDate(request[key], key);
        final from = date('from'), until = date('until');
        return ok([
          for (final r in await service.runs())
            if ((from == null || r.date.compareTo(from) >= 0) &&
                (until == null || r.date.compareTo(until) < 0))
              r.toJson(),
        ]);
      case 'day-timer delete-run':
        confirmed();
        await service.deleteRun(
          identifier(request, 'id'),
          integer('expectedVersion'),
        );
        return ok({'deleted': identifier(request, 'id')});
      case 'day-timer archive' || 'day-timer unarchive':
        final id = identifier(request, 'timerId');
        final archive = command == 'day-timer archive';
        await service.setArchived(id, archive ? at() : null);
        return ok({'timerId': id, 'archived': archive});
      default:
        confirmed();
        final withHistory = request['withHistory'] ?? false;
        if (withHistory is! bool) invalid('withHistory is a boolean.');
        final id = identifier(request, 'timerId');
        return ok({
          'deleted': id,
          'runs': await service.delete(id, withHistory: withHistory),
        });
    }
  } finally {
    await store.close();
  }
}
