import 'dart:convert';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'dispatch.dart';

/// The read-only tools an external AI service may call (D25). Each tool is a
/// thin, budgeted view over existing JSON commands: it reads, shapes the
/// answer compactly and reports which commands it ran.
const assistantToolsPolicy = 'bodytmi-assistant-tools/1';
const assistantToolPolicy = 'bodytmi-assistant-tool/1';

/// Default and allowed sizes of one tool result, in characters of its JSON.
const assistantDefaultCharacters = 12000;
const assistantMinimumCharacters = 2000;
const assistantMaximumCharacters = 200000;

/// Every command a tool may run. A tool cannot run anything else, so the
/// tool layer cannot write.
const assistantReadCommands = {
  'inventory show',
  'series list',
  'series get',
  'series stats',
  'digest period',
  'digest day',
  'digest changes',
  'diary day',
  'diary reference',
  'food contributors',
  'food timing',
  'water day',
  'sleep stats',
  'sleep regularity',
  'sleep list',
  'run list',
  'run schedule',
  'store history',
  'store summary',
  'store records',
  'store muscle-sets',
  'progression states',
  'body report',
  'body composition',
  'energy estimate',
  'today show',
  'goal list',
  'goal progress',
  'plan list',
  'diet schedule',
  'routine list',
  'trial list',
  'trial report',
  'observation list',
};

/// The only commands the opt-in `suggest` tool may run besides the read
/// commands. Each leaves something for the person to accept or decline and
/// changes no goal, trial, plan or target by itself.
const assistantDraftCommands = {'assistant draft', 'plan review'};

const _from = {
  'type': 'string',
  'description': 'First date of the range, YYYY-MM-DD.',
};
const _until = {
  'type': 'string',
  'description':
      'Date after the last date of the range (exclusive), '
      'YYYY-MM-DD.',
};
const _seriesName = {
  'type': 'string',
  'description':
      'A series name exactly as series_list gives it, for '
      'example measure:body-mass;context=health.',
};

final class _Tool {
  const _Tool(
    this.name,
    this.description,
    this.properties,
    this.required,
    this.run, {
    this.ops = const {},
  });
  final String name, description;
  final Map<String, Map<String, Object?>> properties;
  final List<String> required;

  /// Per op: the arguments it takes besides `op` (all tools without ops
  /// take every property).
  final Map<String, Set<String>> ops;
  final Future<Object?> Function(_Call) run;

  Map<String, Object?> toJson() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': {
        'type': 'object',
        'properties': properties,
        'required': required,
        'additionalProperties': false,
      },
    },
  };
}

/// One tool call in progress: its arguments and the commands it runs.
final class _Call {
  _Call(
    this.database,
    this.args,
    this.now,
    this.exerciseDataset, {
    this.drafts = false,
    this.origin,
  });

  /// Whether the person turned suggestions on.
  final bool drafts;

  /// Where a suggestion came from: {conversationId?, endpoint, model}.
  final Map<String, Object?>? origin;
  final String database;
  final Map<String, Object?> args;

  /// The caller's current instant with its UTC offset, as entered.
  final String now;
  final String? exerciseDataset;
  final commands = <Map<String, Object?>>[];

  String get today => now.substring(0, 10);
  String get offset {
    final m = RegExp(r'(Z|[+-]\d\d:\d\d)$').firstMatch(now)!.group(1)!;
    return m == 'Z' ? '+00:00' : m;
  }

  Future<Object?> command(
    String name, [
    Map<String, Object?> fields = const {},
  ]) async {
    if (!assistantReadCommands.contains(name) &&
        !(drafts && assistantDraftCommands.contains(name)))
      throw StateError('Tool tried to run $name.');
    commands.add({'command': name, 'request': fields});
    final response = await executeCommand(name, {
      'schemaVersion': 1,
      'database': database,
      ...fields,
    });
    return response['data'];
  }

  bool has(String key) => args[key] != null;

  String text(String key) {
    final v = args[key];
    if (v is! String || v.trim().isEmpty) invalid('$key is required (text).');
    return v.trim();
  }

  String? optionalText(String key) => has(key) ? text(key) : null;

  String date(String key, {String? fallback}) {
    if (!has(key)) {
      if (fallback != null) return fallback;
      invalid('$key is required (a date, YYYY-MM-DD).');
    }
    return checkDate(args[key], key);
  }

  int? integer(String key, {int min = 1, int max = 100000}) {
    var v = args[key];
    if (v == null) return null;
    if (v is String) v = int.tryParse(v.trim());
    if (v is double && v == v.roundToDouble()) v = v.toInt();
    if (v is! int || v < min || v > max)
      invalid('$key is a whole number $min–$max.');
    return v;
  }

  num? number(String key) {
    var v = args[key];
    if (v == null) return null;
    if (v is String) v = num.tryParse(v.trim());
    if (v is! num) invalid('$key is a number.');
    return v;
  }

  bool? flag(String key) {
    final v = args[key];
    if (v == null) return null;
    if (v is bool) return v;
    if (v == 'true') return true;
    if (v == 'false') return false;
    invalid('$key is true or false.');
  }

  /// The range from/until, at most [maxDays] long.
  (String, String) range({int maxDays = 3660}) {
    final from = date('from'), until = date('until');
    final days = rangeDays(from, until);
    if (days < 1)
      invalid(
        'until is after from (until is exclusive: one day is from '
        '2026-01-01 until 2026-01-02).',
      );
    if (days > maxDays)
      invalid('The range is $days days; this takes at most $maxDays.');
    return (from, until);
  }

  /// Local midnight of [date] as an instant in the caller's offset.
  String midnight(String date) => '${date}T00:00:00$offset';
}

Map<String, Object?> _m(Object? v) =>
    v is Map ? v.cast<String, Object?>() : const {};
List<Object?> _l(Object? v) => v is List ? v : const [];

final _longDecimal = RegExp(r'^-?\d+\.\d{4,}$');

String _shortDecimal(String v) {
  if (!_longDecimal.hasMatch(v)) return v;
  var s = double.parse(v).toStringAsFixed(3);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

const _dropped = {
  'schemaVersion',
  'contentVersion',
  'sessionContentVersion',
  'setContentVersion',
  'version',
  'fingerprint',
  'requestId',
  'policySource',
};

/// A smaller rendering of command output for a model: quantities become
/// "value unit" text, long decimals are rounded to three places, and
/// bookkeeping fields (versions, fingerprints) are left out.
Object? compactForModel(Object? value) {
  if (value is Map) {
    final keys = value.keys.toSet();
    if (keys.contains('value') &&
        keys.contains('unit') &&
        keys.difference(const {'value', 'unit', 'entered'}).isEmpty &&
        value['unit'] is String) {
      final v = value['value'];
      if (v == null) return null;
      if (v is String || v is num)
        return '${_shortDecimal('$v')} ${value['unit']}';
    }
    return {
      for (final e in value.entries)
        if (!_dropped.contains(e.key)) '${e.key}': compactForModel(e.value),
    };
  }
  if (value is List) return [for (final v in value) compactForModel(v)];
  if (value is String) return _shortDecimal(value);
  return value;
}

Map<String, Object?> _without(Object? map, Set<String> keys) => {
  for (final e in _m(map).entries)
    if (!keys.contains(e.key)) e.key: e.value,
};

// ---------------------------------------------------------------- tools

Future<Object?> _inventory(_Call c) async => _without(
  await c.command('inventory show', {'date': c.today}),
  {'commands'},
);

Future<Object?> _seriesList(_Call c) async {
  final source = c.optionalText('source');
  final contains = c.optionalText('contains')?.toLowerCase();
  final data = _m(await c.command('series list', {'source': ?source}));
  final rows = <List<Object?>>[];
  var withoutData = 0, filtered = 0;
  for (final raw in _l(data['series'])) {
    final s = _m(raw), coverage = _m(s['coverage']);
    if (contains != null &&
        !'${s['name']} ${s['description']}'.toLowerCase().contains(contains)) {
      filtered++;
      continue;
    }
    if (coverage['days'] == 0) {
      withoutData++;
      continue;
    }
    rows.add([
      s['name'],
      s['unit'],
      s['aggregation'],
      coverage['firstDate'],
      coverage['lastDate'],
      coverage['days'],
    ]);
  }
  return {
    'columns': [
      'name',
      'unit',
      'dailyValue',
      'firstDate',
      'lastDate',
      'daysWithData',
    ],
    'rows': rows,
    'omittedWithoutData': withoutData,
    if (contains != null) 'omittedNotMatching': filtered,
    'derived':
        'Series can be combined in a name: ratio(A,B), difference(A,B), '
        'sum(A,B) and latest(A,days) (the latest value within that many '
        'days, for sparse series such as body mass).',
    'note': rows.isEmpty && withoutData > 0
        ? 'These series exist but none has a value yet. Food series count '
              'only diary days marked complete; use the food tool for '
              'days that are partly logged.'
        : 'Food series count only diary days marked complete. series_get '
              'gives a series description.',
  };
}

Future<Object?> _seriesGet(_Call c) async {
  final name = c.text('name');
  final by = c.optionalText('by') ?? 'day';
  if (by == 'day') {
    final (from, until) = c.range(maxDays: 124);
    final data = _m(
      await c.command('series get', {
        'name': name,
        'from': from,
        'until': until,
      }),
    );
    final values = <String, Object?>{};
    var none = 0;
    for (final raw in _l(data['values'])) {
      final d = _m(raw);
      if (d['status'] == 'value') values['${d['date']}'] = d['value'];
      if (d['status'] == 'none') none++;
    }
    return {
      'series': _without(data['series'], {'metric', 'source'}),
      'from': from,
      'until': until,
      'days': data['days'],
      'daysWithValue': data['daysWithValue'],
      'summary': data['summary'],
      'values': values,
      'note':
          'Dates not listed have no value: unknown, not zero'
          '${none > 0 ? ' ($none of them are known to have none)' : ''}.',
    };
  }
  if (by != 'week' && by != 'month') invalid('by is day, week or month.');
  final (from, until) = c.range();
  final data = _m(
    await c.command('series stats', {
      'name': name,
      'from': from,
      'until': until,
      'op': 'resample',
      'period': by,
      'how': ?c.optionalText('how'),
    }),
  );
  final result = _m(data['result']);
  return {
    'series': data['series'],
    'from': from,
    'until': until,
    'by': by,
    'how': result['how'],
    'columns': ['from', 'until', 'daysWithValue', 'value'],
    'rows': [
      for (final raw in _l(result['buckets']))
        [_m(raw)['from'], _m(raw)['until'], _m(raw)['known'], _m(raw)['value']],
    ],
    'note': 'A null value means no day of that period has a value.',
  };
}

const _statsOps = {
  'summary': <String>{},
  'trend': {'per'},
  'compare': {'baseline_from', 'baseline_until'},
  'weekday': <String>{},
  'threshold': {'relation', 'value', 'minimum', 'maximum'},
  'correlate': {'other', 'lag'},
  'split': {'other', 'lag', 'relation', 'value', 'minimum', 'maximum'},
  'rolling': {'window', 'how'},
  'distribution': {'buckets'},
  'outliers': {'window'},
  'changepoints': <String>{},
  'loadRatio': <String>{},
};

Future<Object?> _seriesStats(_Call c) async {
  final op = c.text('op');
  final (from, until) = c.range();
  Map<String, Object?>? baseline;
  if (c.has('baseline_from') || c.has('baseline_until')) {
    baseline = {
      'from': c.date('baseline_from'),
      'until': c.date('baseline_until'),
    };
  }
  Map<String, Object?>? condition;
  if (op == 'threshold' || op == 'split') {
    condition = {
      'relation': c.text('relation'),
      'value': ?c.number('value'),
      'minimum': ?c.number('minimum'),
      'maximum': ?c.number('maximum'),
    };
  }
  final data = _m(
    await c.command('series stats', {
      'name': c.text('name'),
      'from': from,
      'until': until,
      'op': op,
      'per': ?c.optionalText('per'),
      'baseline': ?baseline,
      'condition': ?condition,
      'other': ?c.optionalText('other'),
      'lag': ?c.integer('lag', min: -366, max: 366),
      'window': ?c.integer('window', min: 2, max: 366),
      'how': ?c.optionalText('how'),
      'buckets': ?c.integer('buckets', min: 2, max: 50),
    }),
  );
  return data;
}

Map<String, Object?>? _baseline(_Call c) =>
    c.has('baseline_from') || c.has('baseline_until')
    ? {'from': c.date('baseline_from'), 'until': c.date('baseline_until')}
    : null;

Future<Object?> _digest(_Call c) async {
  switch (c.text('op')) {
    case 'period':
      final (from, until) = c.range(maxDays: 366);
      return c.command('digest period', {
        'from': from,
        'until': until,
        'baseline': ?_baseline(c),
      });
    case 'day':
      return c.command('digest day', {
        'date': c.date('date', fallback: c.today),
      });
    default:
      final (from, until) = c.range(maxDays: 366);
      return c.command('digest changes', {
        'from': from,
        'until': until,
        'baseline': ?_baseline(c),
        'limit': ?c.integer('limit', max: 50),
      });
  }
}

/// Nutrient totals as text: "190 kcal", or the status when not fully known.
Map<String, Object?> _nutrients(Object? nutrition) => {
  for (final e in _m(_m(nutrition)['nutrients']).entries)
    e.key: switch (_m(e.value)) {
      {'status': 'known', 'value': final v?, 'unit': final u} =>
        '${_shortDecimal('$v')} $u',
      final n => {
        'status': n['status'],
        if (n['value'] != null)
          'knownPart': '${_shortDecimal('${n['value']}')} ${n['unit']}',
        'itemsWithValue': n['knownItems'],
      },
    },
};

Future<Object?> _food(_Call c) async {
  switch (c.text('op')) {
    case 'day':
      final data = _m(
        await c.command('diary day', {
          'date': c.date('date', fallback: c.today),
        }),
      );
      return {
        'date': data['date'],
        'status': data['status'],
        'statusNote':
            'Only a day marked complete is a full record of what was eaten.',
        'entries': [
          for (final raw in _l(data['entries']))
            {
              'at': _m(_m(raw)['entry'])['at'],
              'meal': _m(_m(raw)['entry'])['meal'],
              'food': _m(raw)['foodName'] ?? _m(_m(raw)['entry'])['name'],
              'amount': compactForModel(_m(_m(raw)['nutrition'])['mass']),
              'nutrients': _nutrients(_m(raw)['nutrition']),
            },
        ],
        'totals': _nutrients(data['totals']),
        'goals': compactForModel(_m(data['budget'])['goals']),
      };
    case 'reference':
      final (from, until) = c.range(maxDays: 366);
      final data = _m(
        await c.command('diary reference', {'from': from, 'until': until}),
      );
      return {
        ..._without(compactForModel(data), {'references', 'summary'}),
        'columns': [
          'nutrient',
          'kind',
          'reference',
          'intake',
          'relation',
          'reason',
        ],
        'rows': [
          for (final raw in _l(compactForModel(data['references'])))
            if (_m(raw)['kind'] != 'info')
              [
                _m(raw)['nutrient'],
                _m(raw)['kind'],
                _reference(_m(raw)),
                _m(raw)['intake'],
                _m(raw)['relation'],
                _m(raw)['reason'],
              ],
        ],
      };
    case 'contributors':
      final (from, until) = c.range(maxDays: 366);
      return c.command('food contributors', {
        'from': from,
        'until': until,
        'nutrient': c.text('nutrient'),
        'limit': ?c.integer('limit', max: 50),
        'onlyComplete': ?c.flag('only_complete_days'),
      });
    case 'timing':
      final (from, until) = c.range(maxDays: 92);
      return c.command('food timing', {
        'from': from,
        'until': until,
        'onlyComplete': ?c.flag('only_complete_days'),
      });
    default:
      return c.command('water day', {
        'date': c.date('date', fallback: c.today),
      });
  }
}

String _reference(Map<String, Object?> r) {
  final unit = r['unit'] ?? '';
  final amount = r['amount'] == null ? '' : ' (= ${r['amount']})';
  if (r['minimum'] != null && r['maximum'] != null)
    return '${r['minimum']}–${r['maximum']} $unit$amount';
  if (r['value'] != null) return '${r['value']} $unit$amount';
  if (r['maximum'] != null) return 'at most ${r['maximum']} $unit$amount';
  if (r['minimum'] != null) return 'at least ${r['minimum']} $unit$amount';
  return '$unit$amount'.trim();
}

Future<Object?> _sleep(_Call c) async {
  final op = c.text('op');
  final (from, until) = c.range(maxDays: op == 'nights' ? 62 : 3660);
  final request = {'from': from, 'until': until};
  switch (op) {
    case 'stats':
      return c.command('sleep stats', request);
    case 'regularity':
      return c.command('sleep regularity', request);
    default:
      return {
        'from': from,
        'until': until,
        'nights': [
          for (final raw in _l(await c.command('sleep list', request)))
            _without(raw, {'id', 'version', 'onset'}),
        ],
        'note':
            'date is the wake date. A night not listed was not logged: '
            'unknown, not sleepless.',
      };
  }
}

Map<String, int> _setCounts(Object? sets) {
  final counts = <String, int>{};
  for (final s in _l(sets)) {
    final status = '${_m(s)['status']}';
    counts[status] = (counts[status] ?? 0) + 1;
  }
  return counts;
}

Future<Object?> _training(_Call c) async {
  switch (c.text('op')) {
    case 'programs':
      final runs = <Object?>[];
      for (final raw in _l(await c.command('run list'))) {
        final run = _m(raw);
        final definition = _m(_m(run['program'])['definition']);
        Object? next;
        if (run['status'] == 'active') {
          final schedule = _m(
            await c.command('run schedule', {'runId': run['id'], 'count': 5}),
          );
          next = [
            for (final d in _l(schedule['days']))
              {
                'day': _m(_m(d)['day'])['label'] ?? _m(_m(d)['day'])['id'],
                'workout': _m(_m(d)['day'])['templateId'],
              },
          ];
        }
        runs.add({
          'runId': run['id'],
          'program': definition['name'] ?? definition['id'],
          'status': run['status'],
          'startedAt': run['startedAt'],
          'endedAt': ?run['endedAt'],
          'loops': run['loop'],
          'workoutsDoneOrSkipped': run['cursor'],
          'sessionInProgress': run['currentSessionId'],
          'nextDays': ?next,
        });
      }
      return {
        'runs': runs,
        'note': 'Programs have no calendar: nextDays is an order, not dates.',
      };
    case 'sessions':
      final (from, until) = c.range();
      final limit = c.integer('limit', max: 200) ?? 50;
      final rows = <Map<String, Object?>>[];
      for (final raw in _l(await c.command('store history'))) {
        final s = _m(raw);
        final day = '${s['startedAt']}'.substring(0, 10);
        if (day.compareTo(from) < 0 || day.compareTo(until) >= 0) continue;
        rows.add({
          'sessionId': s['id'],
          'workout':
              _m(_m(s['revision'])['definition'])['name'] ??
              _m(_m(s['revision'])['definition'])['id'],
          'startedAt': s['startedAt'],
          'finishedAt': s['finishedAt'],
          'status': s['status'],
          'sets': _setCounts(s['sets']),
        });
      }
      rows.sort((a, b) => '${b['startedAt']}'.compareTo('${a['startedAt']}'));
      return {
        'from': from,
        'until': until,
        'count': rows.length,
        'sessions': rows.take(limit).toList(),
        'omittedOlder': rows.length > limit ? rows.length - limit : 0,
        'note': 'Newest first. op session gives the sets of one session.',
      };
    case 'session':
      final data = _m(
        compactForModel(
          await c.command('store summary', {
            'id': c.text('session_id'),
            'includeWarmups': true,
          }),
        ),
      );
      return {
        ..._without(data, {'policy', 'sets', 'source'}),
        'workout': _m(data['source'])['templateId'],
        'sets': [
          for (final raw in _l(data['sets'])) _without(raw, {'id', 'ordinal'}),
        ],
      };
    case 'progression':
      return compactForModel(
        await c.command('progression states', {
          'runId': ?c.optionalText('run_id'),
        }),
      );
    case 'records':
      final exercise = c.optionalText('exercise');
      final data = _m(
        await c.command('store records', {
          'metric': c.optionalText('metric') ?? 'mass',
          'direction': 'higher',
        }),
      );
      final rows = <Object?>[];
      for (final raw in _l(data['groups'])) {
        final g = _m(compactForModel(raw)), context = _m(g['context']);
        if (exercise != null && context['exercise'] != exercise) continue;
        final source = _m(_l(g['bestSources']).firstOrNull);
        rows.add({
          'exercise': context['exercise'],
          'implementation': context['implementation'],
          'equipment': context['equipment'],
          'role': context['role'],
          'runId': context['runId'],
          'with': g['heldActuals'],
          'best': g['best'],
          'sessionId': source['sessionId'],
          'startedAt': source['startedAt'],
        });
      }
      return {
        'metric': _m(data['policy'])['metric'],
        'rule':
            'The highest value in one finished set, compared only among '
            'sets with the same other values (for example the heaviest '
            'weight for 5 reps), per exercise, equipment, role and '
            'program run. No estimated one-rep maximum.',
        'records': rows,
      };
    default:
      final dataset = c.exerciseDataset;
      if (dataset == null)
        throw const BodyTmiException(
          'unavailable',
          'Sets per muscle group need the exercise library file, which '
              'this session does not have.',
        );
      final (from, until) = c.range();
      return c.command('store muscle-sets', {
        'from': c.midnight(from),
        'until': c.midnight(until),
        'exerciseDataset': dataset,
      });
  }
}

Future<Object?> _body(_Call c) async {
  switch (c.text('op')) {
    case 'report':
      final data = _m(
        compactForModel(await c.command('body report', {'asOf': c.now})),
      );
      Map<String, Object?> measure(Object? raw) {
        final m = _m(raw);
        return {
          'status': m['status'],
          if (m['value'] != null) ...{
            'value': m['value'],
            'observedOn': m['observedOn'],
            'used': m['used'],
            if (m['stale'] == true) 'stale': true,
          },
        };
      }

      final measures = _m(data['measures']);
      final missing = [
        for (final e in measures.entries)
          if (_m(e.value)['value'] == null) e.key,
      ];
      return {
        'asOf': data['asOf'],
        'context': data['context'],
        'profile': _without(data['profile'], {'location'}),
        'measures': {
          for (final e in measures.entries)
            if (_m(e.value)['value'] != null) e.key: measure(e.value),
        },
        'measuresWithoutValue': missing,
        'bodyFatSource': data['bodyFatSource'],
        'calculations': {
          for (final e in _m(data['calculations']).entries)
            e.key: {
              'status': _m(e.value)['status'],
              'value': ?_m(e.value)['value'],
              'category': ?_m(_m(e.value)['category'])['label'],
              'categorySource': ?_m(_m(e.value)['category'])['source'],
              'formula': _m(e.value)['formula'],
              'source': _m(e.value)['source'],
              'reason': ?_m(e.value)['reason'],
            },
        },
        'note':
            'Body mass is the smoothed trend unless used says otherwise; '
            'body fat is a fraction (0.19 = 19 %).',
      };
    case 'composition':
      final (from, until) = c.range();
      return compactForModel(
        await c.command('body composition', {'from': from, 'until': until}),
      );
    default:
      return compactForModel(
        await c.command('energy estimate', {'asOf': c.now}),
      );
  }
}

Future<Object?> _plans(_Call c) async {
  switch (c.text('op')) {
    case 'today':
      return compactForModel(
        await c.command('today show', {
          'date': c.date('date', fallback: c.today),
        }),
      );
    case 'goals':
      final data = _m(await c.command('goal list'));
      final goals = <Object?>[];
      for (final raw in _l(data['goals'])) {
        final goal = _m(raw);
        goals.add({
          'goal': compactForModel(goal),
          'progress': compactForModel(
            await c.command('goal progress', {'id': goal['id'], 'asOf': c.now}),
          ),
        });
      }
      return {
        'goals': goals,
        'dietPlanGoals': compactForModel(data['planGoals']),
      };
    case 'diet':
      final plans = _l(compactForModel(await c.command('plan list')));
      final days = c.integer('days', max: 31) ?? 7;
      final from = c.date('date', fallback: c.today);
      final out = <Object?>[];
      for (final raw in plans) {
        final plan = _m(raw);
        Object? schedule;
        if (plan['status'] == 'active') {
          schedule = [
            for (final d in _l(
              _m(
                await c.command('diet schedule', {
                  'runId': plan['id'],
                  'from': from,
                  'days': days,
                }),
              )['days'],
            ))
              {
                'date': _m(d)['date'],
                'dayType': _m(_m(d)['dayType'])['name'],
                'goals': {
                  for (final g in _m(_m(d)['goals']).entries)
                    g.key:
                        compactForModel(_m(g.value)['value']) ??
                        _m(g.value)['status'],
                },
              },
          ];
        }
        out.add({...plan, 'schedule': ?schedule});
      }
      return {'plans': out};
    case 'routines':
      return {'routines': compactForModel(await c.command('routine list'))};
    default:
      final trials = <Object?>[];
      for (final raw in _l(await c.command('trial list'))) {
        final trial = _m(raw);
        trials.add({
          'trial': compactForModel(trial),
          'report': compactForModel(
            await c.command('trial report', {'id': trial['id']}),
          ),
        });
      }
      return {'trials': trials};
  }
}

Future<Object?> _observations(_Call c) async {
  final limit = c.integer('limit', max: 500) ?? 50;
  String? from, until;
  if (c.has('from') || c.has('until')) (from, until) = c.range();
  final all = [
    for (final raw in _l(
      await c.command('observation list', {
        'measure': c.text('measure'),
        'from': ?from,
        'until': ?until,
      }),
    ))
      _without(compactForModel(_m(raw)['observation']), {'id', 'measure'}),
  ];
  final shown = all.length > limit ? all.sublist(all.length - limit) : all;
  return {
    'measure': c.text('measure'),
    'count': all.length,
    'observations': shown,
    'omittedOlder': all.length - shown.length,
  };
}

Future<Object?> _suggest(_Call c) async {
  const waits =
      'Nothing is set: this waits for the person to accept or decline it '
      'in the app. Tell them you suggested it and why.';
  switch (c.text('op')) {
    case 'plan_review':
      final review = _m(
        await c.command('plan review', {
          'planId': c.text('plan_id'),
          'asOf': c.now,
        }),
      );
      return {
        'review': compactForModel(review),
        'note':
            'The review and any proposals in it were worked out by BodyTMI '
            'from the records, not by you. Proposals change nothing until '
            'the person accepts them in the diet plan screen.',
      };
    case 'goal':
      final draft = _m(
        await c.command('assistant draft', {
          'suggestion': <String, Object?>{
            'kind': 'goal',
            'name': c.text('name'),
            'series': c.text('series'),
            'aggregate': ?c.optionalText('aggregate'),
            'relation': c.text('relation'),
            'value': ?c.number('value'),
            'minimum': ?c.number('minimum'),
            'maximum': ?c.number('maximum'),
            'from': ?(c.has('from') ? c.date('from') : null),
            'until': ?(c.has('until') ? c.date('until') : null),
            'reason': ?c.optionalText('reason'),
          },
          'now': c.now,
          'origin': ?c.origin,
        }),
      );
      return {'suggested': _suggested(draft), 'note': waits};
    default:
      final outcomes = c.args['outcomes'];
      final draft = _m(
        await c.command('assistant draft', {
          'suggestion': <String, Object?>{
            'kind': 'trial',
            'question': c.text('question'),
            'action': c.text('action'),
            'outcomes': outcomes is String
                ? [for (final o in outcomes.split(',')) o.trim()]
                : outcomes,
            'baselineFrom': c.date('baseline_from'),
            'baselineUntil': c.date('baseline_until'),
            'trialFrom': c.date('trial_from'),
            'trialUntil': c.date('trial_until'),
            'reason': ?c.optionalText('reason'),
          },
          'now': c.now,
          'origin': ?c.origin,
        }),
      );
      return {'suggested': _suggested(draft), 'note': waits};
  }
}

Map<String, Object?> _suggested(Map<String, Object?> draft) => {
  'suggestionId': draft['id'],
  'kind': draft['kind'],
  'status': draft['status'],
  'series': draft['series'],
  'record': _without(draft['record'], const {'metric', 'outcomes'}),
};

/// Offered only when the person turned suggestions on.
final _suggestTool = _Tool(
  'suggest',
  'Suggest something for the person to accept or decline in the app; it '
      'changes nothing by itself. goal: a named series (from series_list) '
      'aggregated from a start date against a target, e.g. mean steps at '
      'least 8000. trial: a personal experiment with a baseline period, a '
      'later trial period and the series to compare. plan_review: have '
      'BodyTMI review a diet plan (ids from plans op diet) against the '
      'records, which may produce proposals for the person. Suggest only '
      'what the person asked for or agreed to in the conversation.',
  const {
    'op': {
      'type': 'string',
      'enum': ['goal', 'trial', 'plan_review'],
    },
    'name': {'type': 'string', 'description': 'goal: a short name.'},
    'series': {
      'type': 'string',
      'description':
          'goal: one series name exactly as series_list gives it '
          '(not a ratio/difference/sum/latest formula).',
    },
    'aggregate': {
      'type': 'string',
      'enum': ['mean', 'sum', 'min', 'max', 'latest', 'daysMet'],
      'description':
          'goal: how the days combine. Default mean. daysMet '
          'counts the days whose value meets the target.',
    },
    'relation': {
      'type': 'string',
      'enum': ['atLeast', 'atMost', 'within'],
      'description': 'goal: the target relation.',
    },
    'value': {
      'type': 'number',
      'description':
          'goal: the target for atLeast or atMost, in the series unit.',
    },
    'minimum': {
      'type': 'number',
      'description': 'goal: lower bound for within.',
    },
    'maximum': {
      'type': 'number',
      'description': 'goal: upper bound for within.',
    },
    'from': {
      'type': 'string',
      'description': 'goal: first date counted, YYYY-MM-DD. Default today.',
    },
    'until': {
      'type': 'string',
      'description': 'goal: date after the last one counted. Default open.',
    },
    'question': {
      'type': 'string',
      'description': 'trial: the question the trial should answer.',
    },
    'action': {
      'type': 'string',
      'description': 'trial: what the person does differently during it.',
    },
    'outcomes': {
      'type': 'array',
      'items': {'type': 'string'},
      'description': 'trial: 1–16 series names to compare between the periods.',
    },
    'baseline_from': {'type': 'string', 'description': 'trial: YYYY-MM-DD.'},
    'baseline_until': {
      'type': 'string',
      'description': 'trial: date after the baseline period.',
    },
    'trial_from': {
      'type': 'string',
      'description':
          'trial: first date of the trial period, not before baseline_until.',
    },
    'trial_until': {
      'type': 'string',
      'description': 'trial: date after the trial period.',
    },
    'plan_id': {
      'type': 'string',
      'description': 'plan_review: the diet plan id.',
    },
    'reason': {
      'type': 'string',
      'description':
          'goal, trial: one or two sentences shown to the person on why '
          'you suggest it, with the numbers it rests on.',
    },
  },
  const ['op'],
  _suggest,
  ops: const {
    'goal': {
      'name',
      'series',
      'aggregate',
      'relation',
      'value',
      'minimum',
      'maximum',
      'from',
      'until',
      'reason',
    },
    'trial': {
      'question',
      'action',
      'outcomes',
      'baseline_from',
      'baseline_until',
      'trial_from',
      'trial_until',
      'reason',
    },
    'plan_review': {'plan_id'},
  },
);

final _tools = <_Tool>[
  _Tool(
    'inventory',
    'What the profile holds: per area the number of records and first/last '
        'dates, the measures with data, profile facts (sex, birth date, '
        'height, time zone), active diet plans, program runs, goals, '
        'routines and trials, and how many series exist. Call this first '
        'when you do not know what data there is.',
    const {},
    const [],
    _inventory,
  ),
  _Tool(
    'series_list',
    'The named daily series that have data (one value per date): body '
        'measures, food nutrients, diet-plan targets, sleep, activity, '
        'practices and training. Gives each exact name, unit, how a day\'s '
        'value is formed, date coverage. Use the names with series_get and '
        'series_stats.',
    const {
      'source': {
        'type': 'string',
        'enum': [
          'measure',
          'food',
          'plan',
          'sleep',
          'activity',
          'practice',
          'training',
        ],
        'description': 'Only series of this area.',
      },
      'contains': {
        'type': 'string',
        'description':
            'Only series whose name or description contains '
            'this text, e.g. protein.',
      },
    },
    const [],
    _seriesList,
  ),
  _Tool(
    'series_get',
    'The values of one series over a date range: per day (at most 124 '
        'days), or per week or month for longer ranges. Also gives the '
        'series description, days with a value, mean, median, min and max.',
    const {
      'name': _seriesName,
      'from': _from,
      'until': _until,
      'by': {
        'type': 'string',
        'enum': ['day', 'week', 'month'],
        'description': 'Default day.',
      },
      'how': {
        'type': 'string',
        'enum': ['mean', 'sum', 'min', 'max', 'last', 'count'],
        'description':
            'How days combine into a week or month. Default '
            'mean.',
      },
    },
    const ['name', 'from', 'until'],
    _seriesGet,
  ),
  _Tool(
    'series_stats',
    'One statistic of a series over a date range, chosen by op. '
        'summary: count, mean, median, sd, min, max. '
        'trend: fitted change per week (or day) with its uncertainty. '
        'compare: this range against a baseline range (default: the '
        'equally long range just before). '
        'weekday: mean per weekday, weekdays against weekend. '
        'threshold: on how many days the value meets a condition '
        '(relation + value, or within + minimum/maximum). '
        'correlate: correlation with another series (other), optionally '
        'with the other series shifted by lag days. '
        'split: this series on days when the other series meets a '
        'condition against days when it does not. '
        'rolling: moving average over window days. '
        'distribution: histogram. outliers: unusual days. '
        'changepoints: dates where the level shifted. '
        'loadRatio: last 7 days against the last 28 (training, activity '
        'and practice series only).',
    const {
      'op': {
        'type': 'string',
        'enum': [
          'summary',
          'trend',
          'compare',
          'weekday',
          'threshold',
          'correlate',
          'split',
          'rolling',
          'distribution',
          'outliers',
          'changepoints',
          'loadRatio',
        ],
      },
      'name': _seriesName,
      'from': _from,
      'until': _until,
      'other': {
        'type': 'string',
        'description': 'correlate, split: the second series name.',
      },
      'lag': {
        'type': 'integer',
        'description':
            'correlate, split: days the other series is '
            'shifted; -1 pairs each day with the other series\' day before.',
      },
      'relation': {
        'type': 'string',
        'enum': ['atLeast', 'atMost', 'above', 'below', 'within'],
        'description': 'threshold, split: the condition.',
      },
      'value': {
        'type': 'number',
        'description':
            'threshold, split: the value for atLeast, atMost, '
            'above or below, in the series unit.',
      },
      'minimum': {'type': 'number', 'description': 'For relation within.'},
      'maximum': {'type': 'number', 'description': 'For relation within.'},
      'baseline_from': {
        'type': 'string',
        'description': 'compare: first date of the baseline range.',
      },
      'baseline_until': {
        'type': 'string',
        'description': 'compare: date after the baseline range.',
      },
      'per': {
        'type': 'string',
        'enum': ['day', 'week'],
        'description': 'trend: change per day or week. Default week.',
      },
      'window': {
        'type': 'integer',
        'description':
            'rolling (default 7) and outliers (default 28): '
            'days in the window.',
      },
      'how': {
        'type': 'string',
        'enum': ['mean', 'sum', 'min', 'max', 'last', 'count'],
        'description': 'rolling: how the window combines. Default mean.',
      },
      'buckets': {
        'type': 'integer',
        'description': 'distribution: number of bars. Default 10.',
      },
    },
    const ['op', 'name', 'from', 'until'],
    _seriesStats,
    ops: _statsOps,
  ),
  _Tool(
    'digest',
    'A cross-area summary, the usual starting point for open questions. '
        'period: the main series (body mass, intake, sleep, steps, '
        'training) over a range against the range before, and the largest '
        'changes. day: everything about one date against that person\'s '
        'usual. changes: the series that changed most between a range and '
        'its baseline.',
    const {
      'op': {
        'type': 'string',
        'enum': ['period', 'day', 'changes'],
      },
      'from': _from,
      'until': _until,
      'date': {
        'type': 'string',
        'description': 'day: the date, YYYY-MM-DD. Default today.',
      },
      'baseline_from': {
        'type': 'string',
        'description':
            'period, changes: first date of another baseline '
            'range than the one just before.',
      },
      'baseline_until': {
        'type': 'string',
        'description': 'Date after the baseline range.',
      },
      'limit': {
        'type': 'integer',
        'description': 'changes: how many series. Default 10.',
      },
    },
    const ['op'],
    _digest,
    ops: const {
      'period': {'from', 'until', 'baseline_from', 'baseline_until'},
      'day': {'date'},
      'changes': {'from', 'until', 'baseline_from', 'baseline_until', 'limit'},
    },
  ),
  _Tool(
    'food',
    'Food and drink. day: what was eaten on one date, with totals and the '
        'diet-plan targets for it. reference: average intake of each '
        'nutrient over a range against the Nordic Nutrition '
        'Recommendations 2023. contributors: which foods gave most of one '
        'nutrient over a range. timing: first and last intake and eating '
        'window per day. water: water drunk and the target for one date. '
        'For a nutrient over time use series_get with a food: series.',
    const {
      'op': {
        'type': 'string',
        'enum': ['day', 'reference', 'contributors', 'timing', 'water'],
      },
      'date': {
        'type': 'string',
        'description': 'day, water: the date, YYYY-MM-DD. Default today.',
      },
      'from': _from,
      'until': _until,
      'nutrient': {
        'type': 'string',
        'description':
            'contributors: a nutrient id such as energy, '
            'protein, fat, carbohydrate, fibre, salt.',
      },
      'limit': {
        'type': 'integer',
        'description': 'contributors: how many foods. Default 10.',
      },
      'only_complete_days': {
        'type': 'boolean',
        'description':
            'contributors, timing: count only days marked '
            'complete. Default true.',
      },
    },
    const ['op'],
    _food,
    ops: const {
      'day': {'date'},
      'reference': {'from', 'until'},
      'contributors': {
        'from',
        'until',
        'nutrient',
        'limit',
        'only_complete_days',
      },
      'timing': {'from', 'until', 'only_complete_days'},
      'water': {'date'},
    },
  ),
  _Tool(
    'sleep',
    'Sleep over a date range (dates are wake dates). stats: averages of '
        'duration, bedtime, wake time and quality, and missing nights. '
        'regularity: how much timing varies night to night and weekdays '
        'against weekends. nights: each logged night (at most 62 days).',
    const {
      'op': {
        'type': 'string',
        'enum': ['stats', 'regularity', 'nights'],
      },
      'from': _from,
      'until': _until,
    },
    const ['op', 'from', 'until'],
    _sleep,
    ops: const {
      'stats': <String>{},
      'regularity': <String>{},
      'nights': <String>{},
    },
  ),
  _Tool(
    'training',
    'Strength training. programs: program runs, their status and the '
        'next workouts in order. sessions: workouts started in a date '
        'range. session: every set of one workout, planned against done. '
        'progression: per exercise the latest progression decision and '
        'next targets. records: best single sets per exercise. '
        'muscle_sets: completed sets per muscle group over a range. For '
        'volume over time use series_get with a training: series.',
    const {
      'op': {
        'type': 'string',
        'enum': [
          'programs',
          'sessions',
          'session',
          'progression',
          'records',
          'muscle_sets',
        ],
      },
      'from': _from,
      'until': _until,
      'session_id': {
        'type': 'string',
        'description': 'session: a sessionId from op sessions.',
      },
      'run_id': {
        'type': 'string',
        'description': 'progression: only this program run.',
      },
      'exercise': {
        'type': 'string',
        'description': 'records: only this exercise id.',
      },
      'metric': {
        'type': 'string',
        'description': 'records: the set value compared. Default mass.',
      },
      'limit': {
        'type': 'integer',
        'description': 'sessions: how many, newest first. Default 50.',
      },
    },
    const ['op'],
    _training,
    ops: const {
      'programs': <String>{},
      'sessions': {'from', 'until', 'limit'},
      'session': {'session_id'},
      'progression': {'run_id'},
      'records': {'exercise', 'metric'},
      'muscle_sets': {'from', 'until'},
    },
  ),
  _Tool(
    'body',
    'Body measurements now. report: current body mass (smoothed trend), '
        'height, circumferences, body fat and the calculations from them '
        '(BMI, fat-free mass, FFMI, waist-to-height, ...) with sources. '
        'composition: fat mass and fat-free mass at each date with a '
        'body-fat input over a range. energy: estimated maintenance '
        'energy and how it is calculated. For body mass over time use '
        'series_get or series_stats trend.',
    const {
      'op': {
        'type': 'string',
        'enum': ['report', 'composition', 'energy'],
      },
      'from': _from,
      'until': _until,
    },
    const ['op'],
    _body,
    ops: const {
      'report': <String>{},
      'composition': {'from', 'until'},
      'energy': <String>{},
    },
  ),
  _Tool(
    'plans',
    'What the person has planned. today: the routines due on a date and '
        'whether each was done. goals: goals with progress. diet: diet '
        'plans and the daily energy and protein targets for the coming '
        'days. routines: recurring routines. trials: personal experiments '
        'with their results.',
    const {
      'op': {
        'type': 'string',
        'enum': ['today', 'goals', 'diet', 'routines', 'trials'],
      },
      'date': {
        'type': 'string',
        'description':
            'today: the date; diet: first date of the '
            'schedule. YYYY-MM-DD, default today.',
      },
      'days': {
        'type': 'integer',
        'description': 'diet: days of schedule, 1–31. Default 7.',
      },
    },
    const ['op'],
    _plans,
    ops: const {
      'today': {'date'},
      'goals': <String>{},
      'diet': {'date', 'days'},
      'routines': <String>{},
      'trials': <String>{},
    },
  ),
  _Tool(
    'observations',
    'The individual records of one measure, newest last, with their '
        'attributes and notes: for example journal entries (symptom, '
        'pain, illness, mood, energy-level), weigh-ins (body-mass) or a '
        'custom measure. inventory lists the measures with data.',
    const {
      'measure': {'type': 'string', 'description': 'The measure id.'},
      'from': _from,
      'until': _until,
      'limit': {
        'type': 'integer',
        'description': 'How many of the newest records. Default 50.',
      },
    },
    const ['measure'],
    _observations,
  ),
];

/// The tool definitions in the OpenAI-compatible `tools` format.
List<Map<String, Object?>> assistantToolDefinitions({bool drafts = false}) => [
  for (final t in _tools) t.toJson(),
  if (drafts) _suggestTool.toJson(),
];

List<String> get assistantToolNames => [for (final t in _tools) t.name];

/// The standing instructions sent with the tools. [now] is the caller's
/// current instant with its UTC offset.
String assistantInstructions(String now, {bool drafts = false}) {
  final call = _Call('', const {}, now, null);
  return 'You answer questions about one person\'s own health and training '
      'records, kept in the app BodyTMI. Today is ${call.today} (UTC offset '
      '${call.offset}).\n'
      '- Read the records with the tools; never guess or invent a number. '
      'If you do not know what data exists, call inventory first. Series '
      'names come from series_list.\n'
      '- Date ranges run from `from` up to but not including `until` '
      '(YYYY-MM-DD): the last 7 days up to and including today are from '
      '${addDays(call.today, -6)} until ${addDays(call.today, 1)}.\n'
      '- A day without a record is unknown, not zero. Say so when data is '
      'missing or sparse instead of filling the gap.\n'
      '- In the answer give the numbers with units and the dates they '
      'cover. Reference values and categories come from the tool results '
      'and their stated sources, not from memory.\n'
      '${drafts ? '- The tools only read, except suggest, which leaves a goal, a trial '
                'or a diet-plan review for the person to accept or decline in '
                'the app. You cannot change records, plans or targets; never '
                'say a suggestion is set or active.\n' : '- The tools only read. You cannot change records, plans or '
                'targets.\n'}'
      '- A tool result with an error says what to change; correct the call '
      'and try again.';
}

/// Runs one tool. Problems with the tool name or its arguments come back as
/// an error result (for the model to correct), not as an exception.
Future<Map<String, Object?>> callAssistantTool({
  required String database,
  required String tool,
  required Object? arguments,
  required String now,
  int maxCharacters = assistantDefaultCharacters,
  String? exerciseDataset,
  bool drafts = false,
  Map<String, Object?>? origin,
}) async {
  Map<String, Object?> finish(
    String status,
    Object? result,
    List<Map<String, Object?>> commands,
  ) {
    final content = jsonEncode(result);
    return {
      'policy': assistantToolPolicy,
      'tool': tool,
      'arguments': arguments,
      'status': status,
      'commands': commands,
      'characters': content.length,
      'result': result,
    };
  }

  Map<String, Object?> error(
    String code,
    String message, [
    List<Map<String, Object?>> commands = const [],
  ]) => finish('error', {
    'error': {'code': code, 'message': message},
  }, commands);

  final found = [
    ..._tools,
    if (drafts) _suggestTool,
  ].where((t) => t.name == tool).firstOrNull;
  if (found == null)
    return error(
      'unknown-tool',
      'There is no tool $tool. The tools are: '
          '${assistantToolNames.join(', ')}.',
    );
  if (arguments is String) {
    try {
      arguments = jsonDecode(arguments.trim().isEmpty ? '{}' : arguments);
    } on FormatException {
      return error('arguments', 'The arguments are not valid JSON.');
    }
  }
  if (arguments is! Map)
    return error('arguments', 'The arguments are one JSON object.');
  // Models often send unused arguments as null or empty text.
  final args = <String, Object?>{
    for (final e in arguments.entries)
      if (e.value != null && '${e.value}'.trim().isNotEmpty)
        '${e.key}': e.value,
  };
  final unknown = args.keys.toSet().difference(found.properties.keys.toSet());
  if (unknown.isNotEmpty)
    return error(
      'arguments',
      '$tool does not take ${unknown.join(', ')}. It takes: '
          '${found.properties.keys.join(', ')}.',
    );
  if (found.ops.isNotEmpty) {
    final op = args['op'];
    final allowed = found.ops[op];
    if (allowed == null)
      return error('arguments', 'op is one of: ${found.ops.keys.join(', ')}.');
    final extra = args.keys.toSet().difference({
      'op',
      ...found.required,
      ...allowed,
    });
    if (extra.isNotEmpty)
      return error(
        'arguments',
        '$tool with op $op does not take ${extra.join(', ')}. '
            '${allowed.isEmpty ? 'It takes no other arguments.' : 'It takes: ${allowed.join(', ')}.'}',
      );
  }
  final call = _Call(
    database,
    args,
    now,
    exerciseDataset,
    drafts: drafts,
    origin: origin,
  );
  final Object? result;
  try {
    result = await found.run(call);
  } on BodyTmiException catch (e) {
    // Too many waiting suggestions is for the model to hear about too.
    if (!const {'validation', 'not_found', 'unavailable'}.contains(e.code) &&
        !(tool == 'suggest' && e.code == 'conflict'))
      rethrow;
    final hint = e.code == 'not_found' && tool.startsWith('series_')
        ? ' Series names come from series_list.'
        : '';
    return error(e.code, '${e.message}$hint', call.commands);
  }
  final size = jsonEncode(result).length;
  if (size > maxCharacters)
    return error(
      'too-large',
      'The result has $size characters, over the limit of $maxCharacters. '
          'Nothing was returned. Ask for less: a shorter date range, by '
          'week or month, a smaller limit, or a statistic instead of the '
          'values.',
      call.commands,
    );
  return finish('ok', result, call.commands);
}
