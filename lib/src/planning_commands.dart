import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

/// Goals, routines, today, trials and saved reviews (stage 6).
const planningCommandNames = [
  'metric evaluate',
  'series list',
  'series get',
  'series stats',
  'inventory show',
  'digest period',
  'digest day',
  'digest changes',
  'goal save',
  'goal show',
  'goal list',
  'goal progress',
  'goal delete',
  'routine save',
  'routine list',
  'routine check',
  'routine skip',
  'routine next',
  'routine anchors',
  'routine delete',
  'today show',
  'trial save',
  'trial show',
  'trial list',
  'trial report',
  'trial conclude',
  'trial delete',
  'review save',
  'review list',
  'review run',
  'review delete',
];

Future<Map<String, Object?>> executePlanning(
  String command,
  Map<String, Object?> request,
) async {
  final fields = switch (command) {
    'metric evaluate' => {'metric', 'from', 'until'},
    'series list' => {'source'},
    'series get' => {'name', 'from', 'until'},
    'inventory show' => {'date'},
    'digest period' => {'from', 'until', 'baseline'},
    'digest day' => {'date', 'usualDays'},
    'digest changes' => {'from', 'until', 'baseline', 'minKnown', 'limit'},
    'series stats' => {
      'name',
      'from',
      'until',
      'op',
      'period',
      'how',
      'weekStart',
      'window',
      'minKnown',
      'per',
      'baseline',
      'condition',
      'other',
      'lag',
      'buckets',
      'width',
      'threshold',
      'maxPoints',
      'minSegment',
      'penalty',
      'acuteDays',
      'chronicDays',
    },
    'goal save' => {'goal', 'expectedVersion'},
    'goal show' || 'trial show' || 'trial report' => {'id'},
    'goal list' ||
    'routine list' ||
    'trial list' ||
    'review list' => <String>{},
    'goal progress' => {'id', 'asOf'},
    'routine save' => {'routine', 'expectedVersion'},
    'routine check' || 'routine skip' => {'routineId', 'date', 'at', 'undo'},
    'routine next' || 'routine anchors' => {'date'},
    'goal delete' ||
    'routine delete' ||
    'trial delete' ||
    'review delete' => {'id', 'expectedVersion', 'confirm'},
    'today show' => {'date'},
    'trial save' => {'trial', 'expectedVersion'},
    'trial conclude' => {'id', 'expectedVersion', 'decision', 'at', 'notes'},
    'review save' => {'review', 'expectedVersion'},
    'review run' => {'id', 'from', 'until'},
    _ => invalid('Unknown command.'),
  };
  checkKeys(request, {'schemaVersion', 'database', ...fields});
  int integer(String key, {int min = 1}) {
    final value = request[key];
    if (value is! int || value < min)
      invalid('$key must be an integer >= $min.');
    return value;
  }

  Map<String, Object?> ok(Object? data) => {'schemaVersion': 1, 'data': data};
  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final planning = PlanningService(store);
    switch (command) {
      case 'metric evaluate':
        final metric = DailyMetric.fromJson(request['metric']);
        final days = await DailyMetricService(store).evaluate(
          metric,
          checkDate(request['from'], 'from'),
          checkDate(request['until'], 'until'),
        );
        return ok({
          'policy': 'bodytmi-daily-metric/1',
          'metric': metric.toJson(),
          'summary': describeValues(days),
          'days': [
            for (final d in days)
              {
                'date': d.date,
                'status': d.status,
                'value': ?(d.value == null ? null : round3(d.value!)),
              },
          ],
        });
      case 'series list':
        final source = request['source'];
        if (source != null && source is! String)
          invalid('source is a string when given.');
        final entries = await SeriesRegistry(
          store,
        ).catalog(source: source as String?);
        return ok({
          'policy': seriesCatalogPolicy,
          'count': entries.length,
          'derived': derivedSeriesForms,
          'series': [
            for (final (spec, coverage) in entries)
              {...spec.toJson(), 'coverage': coverage.toJson()},
          ],
        });
      case 'series get':
        return ok(
          await SeriesRegistry(store).series(
            requiredString(request, 'name'),
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
          ),
        );
      case 'digest period':
        final baseline = request['baseline'] == null
            ? null
            : jsonObject(request['baseline'], 'baseline');
        if (baseline != null) checkKeys(baseline, {'from', 'until'});
        return ok(
          await PeriodDigest(store).digest(
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
            baselineFrom: baseline == null
                ? null
                : checkDate(baseline['from'], 'baseline from'),
            baselineUntil: baseline == null
                ? null
                : checkDate(baseline['until'], 'baseline until'),
          ),
        );
      case 'inventory show':
        return ok(
          await Inventory(store).show(
            date: request['date'] == null
                ? null
                : checkDate(request['date'], 'date'),
          ),
        );
      case 'digest day':
        return ok(
          await PeriodDigest(store).day(
            checkDate(request['date'], 'date'),
            usualDays: request.containsKey('usualDays')
                ? integer('usualDays')
                : 28,
          ),
        );
      case 'digest changes':
        final baseline = request['baseline'] == null
            ? null
            : jsonObject(request['baseline'], 'baseline');
        if (baseline != null) checkKeys(baseline, {'from', 'until'});
        return ok(
          await PeriodDigest(store).changes(
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
            baselineFrom: baseline == null
                ? null
                : checkDate(baseline['from'], 'baseline from'),
            baselineUntil: baseline == null
                ? null
                : checkDate(baseline['until'], 'baseline until'),
            minKnown: request.containsKey('minKnown') ? integer('minKnown') : 3,
            limit: request.containsKey('limit') ? integer('limit') : 10,
          ),
        );
      case 'series stats':
        return ok(
          await SeriesRegistry(store).stats(
            requiredString(request, 'op'),
            requiredString(request, 'name'),
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
            {
              for (final e in request.entries)
                if (!const {
                  'schemaVersion',
                  'database',
                  'name',
                  'from',
                  'until',
                  'op',
                }.contains(e.key))
                  e.key: e.value,
            },
          ),
        );
      case 'goal save':
        return ok(
          (await planning.saveGoal(
            jsonObject(request['goal'], 'goal'),
            integer('expectedVersion', min: 0),
          )).toJson(),
        );
      case 'goal show':
        return ok((await planning.goal(identifier(request, 'id'))).toJson());
      case 'goal list':
        return ok({
          'goals': [for (final g in await planning.goals()) g.toJson()],
          'planGoals': await planning.planGoals(),
        });
      case 'goal progress':
        return ok(
          await planning.progress(
            await planning.goal(identifier(request, 'id')),
            checkDate(request['asOf'], 'asOf'),
          ),
        );
      case 'routine save':
        return ok(
          (await planning.saveRoutine(
            jsonObject(request['routine'], 'routine'),
            integer('expectedVersion', min: 0),
          )).toJson(),
        );
      case 'routine list':
        return ok([for (final r in await planning.routines()) r.toJson()]);
      case 'routine anchors':
        return ok(
          await planning.anchorTimes(checkDate(request['date'], 'date')),
        );
      case 'routine next':
        return ok(await planning.nextDue(checkDate(request['date'], 'date')));
      case 'routine check' || 'routine skip':
        final undo = request['undo'] ?? false;
        if (undo is! bool) invalid('undo is a boolean.');
        return ok(
          await (command == 'routine skip' ? planning.skip : planning.check)(
            identifier(request, 'routineId'),
            checkDate(request['date'], 'date'),
            requiredString(request, 'at'),
            undo: undo,
          ),
        );
      case 'goal delete' ||
          'routine delete' ||
          'trial delete' ||
          'review delete':
        if (request['confirm'] != true)
          invalid('Deleting requires confirm:true.');
        return ok(
          await planning.delete(
            switch (command) {
              'goal delete' => goalKind,
              'routine delete' => routineKind,
              'trial delete' => trialKind,
              _ => savedReviewKind,
            },
            identifier(request, 'id'),
            integer('expectedVersion'),
          ),
        );
      case 'today show':
        return ok(await planning.today(checkDate(request['date'], 'date')));
      case 'trial save':
        return ok(
          (await planning.saveTrial(
            jsonObject(request['trial'], 'trial'),
            integer('expectedVersion', min: 0),
          )).toJson(),
        );
      case 'trial show':
        return ok((await planning.trial(identifier(request, 'id'))).toJson());
      case 'trial list':
        return ok([for (final t in await planning.trials()) t.toJson()]);
      case 'trial report':
        return ok(await planning.report(identifier(request, 'id')));
      case 'trial conclude':
        final notes = request['notes'];
        if (notes != null && notes is! String) invalid('notes is text.');
        return ok(
          (await planning.conclude(
            identifier(request, 'id'),
            integer('expectedVersion'),
            requiredString(request, 'decision'),
            requiredString(request, 'at'),
            notes: notes as String?,
          )).toJson(),
        );
      case 'review save':
        return ok(
          (await planning.saveReview(
            jsonObject(request['review'], 'review'),
            integer('expectedVersion', min: 0),
          )).toJson(),
        );
      case 'review list':
        return ok([for (final r in await planning.reviews()) r.toJson()]);
      case 'review run':
        return ok(
          await planning.runReview(
            identifier(request, 'id'),
            checkDate(request['from'], 'from'),
            checkDate(request['until'], 'until'),
          ),
        );
    }
    invalid('Unknown command.');
  } finally {
    await store.close();
  }
}
