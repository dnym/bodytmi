import 'dart:math' as math;

import 'diet.dart' show addDays, daysBetween;
import 'errors.dart';
import 'planning.dart';

const seriesStatsPolicy = 'bodytmi-series-stats/1';

/// Generic, descriptive statistics over one daily series (or two, for
/// correlations and splits). Input is one [DayValue] per local date, in
/// order; a day without a value is unknown and is never treated as zero.
/// Results are rounded to three decimals. None of these say why values
/// differ, and none is a test of an effect.

List<double> _known(List<DayValue> days) => [
  for (final d in days)
    if (d.value != null) d.value!,
];

double _mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;

/// Linear-interpolated quantile (type 7) of sorted values.
double _quantile(List<double> sorted, double p) {
  final h = (sorted.length - 1) * p;
  final lo = h.floor();
  final hi = h.ceil();
  return sorted[lo] + (h - lo) * (sorted[hi] - sorted[lo]);
}

double? _sd(List<double> v) {
  if (v.length < 2) return null;
  final m = _mean(v);
  return math.sqrt(
    v.fold<double>(0, (s, x) => s + (x - m) * (x - m)) / (v.length - 1),
  );
}

Object? _r(double? v) => v == null || v.isNaN ? null : round3(v);

/// Count, coverage, mean, median, SD, min, max, sum and the 10th, 25th,
/// 75th and 90th percentiles of the known values.
Map<String, Object?> statsSummary(List<DayValue> days) {
  final v = _known(days)..sort();
  return {
    'days': days.length,
    'known': v.length,
    if (v.isNotEmpty) ...{
      'mean': _r(_mean(v)),
      'median': _r(_quantile(v, .5)),
      'sd': _r(_sd(v)),
      'min': _r(v.first),
      'p10': _r(_quantile(v, .1)),
      'p25': _r(_quantile(v, .25)),
      'p75': _r(_quantile(v, .75)),
      'p90': _r(_quantile(v, .9)),
      'max': _r(v.last),
      'sum': _r(v.reduce((a, b) => a + b)),
    },
  };
}

const resampleHows = {'mean', 'sum', 'min', 'max', 'last', 'count'};

double? _aggregate(List<double> v, String how) {
  if (how == 'count') return v.length.toDouble();
  if (v.isEmpty) return null;
  return switch (how) {
    'sum' => v.reduce((a, b) => a + b),
    'min' => v.reduce(math.min),
    'max' => v.reduce(math.max),
    'last' => v.last,
    _ => _mean(v),
  };
}

/// Calendar weeks (starting on ISO [weekStart], 1 = Monday) or months, each
/// clipped to the range, aggregated by [how] over its known days.
List<Map<String, Object?>> statsResample(
  List<DayValue> days, {
  required String period,
  required String how,
  int weekStart = 1,
}) {
  if (period != 'week' && period != 'month')
    invalid('period is week or month.');
  if (!resampleHows.contains(how))
    invalid('how is one of ${resampleHows.join(', ')}.');
  if (weekStart < 1 || weekStart > 7) invalid('weekStart is 1–7 (Monday 1).');
  final buckets = <String, List<DayValue>>{};
  for (final d in days) {
    final String key;
    if (period == 'month') {
      key = d.date.substring(0, 7);
    } else {
      final back = (DateTime.parse(d.date).weekday - weekStart + 7) % 7;
      key = addDays(d.date, -back);
    }
    buckets.putIfAbsent(key, () => []).add(d);
  }
  return [
    for (final e in buckets.entries)
      {
        'period': e.key,
        'from': e.value.first.date,
        'until': addDays(e.value.last.date, 1),
        'days': e.value.length,
        'known': _known(e.value).length,
        'value': _r(_aggregate(_known(e.value), how)),
      },
  ];
}

/// Trailing [window]-day aggregate ending on each date. [days] must start
/// window − 1 days before the first reported date ([lead]), so early windows
/// are complete. A window with fewer than [minKnown] known days has no value.
List<Map<String, Object?>> statsRolling(
  List<DayValue> days, {
  required int window,
  required String how,
  required int lead,
  int minKnown = 1,
}) {
  if (window < 2 || window > 366) invalid('window is 2–366 days.');
  if (how != 'mean' && how != 'sum') invalid('how is mean or sum.');
  if (minKnown < 1 || minKnown > window) invalid('minKnown is 1–window.');
  return [
    for (var i = lead; i < days.length; i++)
      () {
        final v = _known(days.sublist(math.max(0, i - window + 1), i + 1));
        return {
          'date': days[i].date,
          'known': v.length,
          'value': v.length < minKnown ? null : _r(_aggregate(v, how)),
        };
      }(),
  ];
}

/// Two-sided 97.5 % Student t quantiles; beyond 30 degrees of freedom the
/// nearest lower tabulated value (40, 60, 120) or 1.96 is used, which only
/// slightly widens the interval.
double _t975(int df) {
  const table = [
    12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, //
    2.201, 2.179, 2.160, 2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086,
    2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042,
  ];
  if (df <= 30) return table[df - 1];
  if (df < 40) return 2.042;
  if (df < 60) return 2.021;
  if (df < 120) return 2.000;
  return 1.980;
}

/// Least-squares line through the known values against the day number,
/// with the slope per [per] (day or week), its 95 % confidence interval,
/// r² and the fitted values at the first and last date.
Map<String, Object?> statsTrend(List<DayValue> days, {String per = 'week'}) {
  if (per != 'day' && per != 'week') invalid('per is day or week.');
  final xs = <double>[], ys = <double>[];
  for (var i = 0; i < days.length; i++) {
    if (days[i].value != null) {
      xs.add(i.toDouble());
      ys.add(days[i].value!);
    }
  }
  final n = xs.length;
  final base = {'per': per, 'known': n};
  if (n < 3) return {...base, 'status': 'too-few-values'};
  final mx = _mean(xs), my = _mean(ys);
  var sxx = 0.0, sxy = 0.0, syy = 0.0;
  for (var i = 0; i < n; i++) {
    sxx += (xs[i] - mx) * (xs[i] - mx);
    sxy += (xs[i] - mx) * (ys[i] - my);
    syy += (ys[i] - my) * (ys[i] - my);
  }
  final slope = sxy / sxx;
  final intercept = my - slope * mx;
  var sse = 0.0;
  for (var i = 0; i < n; i++) {
    final e = ys[i] - (intercept + slope * xs[i]);
    sse += e * e;
  }
  final se = math.sqrt(sse / (n - 2) / sxx);
  final scale = per == 'week' ? 7 : 1;
  final half = _t975(n - 2) * se * scale;
  return {
    ...base,
    'status': 'fitted',
    'slope': _r(slope * scale),
    'low': _r(slope * scale - half),
    'high': _r(slope * scale + half),
    'r2': syy == 0 ? null : _r(1 - sse / syy),
    'fittedFirst': _r(intercept),
    'fittedLast': _r(intercept + slope * (days.length - 1)),
  };
}

/// [days] against [baseline]: both summaries, and the differences of means
/// and medians (days − baseline), with the mean change as a percentage of
/// the baseline mean when that is not zero.
Map<String, Object?> statsCompare(
  List<DayValue> days,
  List<DayValue> baseline,
) {
  final a = _known(days)..sort(), b = _known(baseline)..sort();
  final out = {'range': statsSummary(days), 'baseline': statsSummary(baseline)};
  if (a.isEmpty || b.isEmpty) return {...out, 'status': 'too-few-values'};
  final ma = _mean(a), mb = _mean(b);
  return {
    ...out,
    'status': 'compared',
    'meanDifference': _r(ma - mb),
    'medianDifference': _r(_quantile(a, .5) - _quantile(b, .5)),
    'meanPercentChange': mb == 0 ? null : _r((ma - mb) / mb.abs() * 100),
  };
}

/// Mean per ISO weekday (1 = Monday), and Monday–Friday against
/// Saturday–Sunday.
Map<String, Object?> statsWeekday(List<DayValue> days) {
  final by = <int, List<double>>{};
  for (final d in days) {
    if (d.value == null) continue;
    by.putIfAbsent(DateTime.parse(d.date).weekday, () => []).add(d.value!);
  }
  Map<String, Object?> group(List<double> v) => {
    'known': v.length,
    'mean': v.isEmpty ? null : _r(_mean(v)),
  };
  return {
    'weekdays': [
      for (var w = 1; w <= 7; w++) {'weekday': w, ...group(by[w] ?? [])},
    ],
    'mondayToFriday': group([for (var w = 1; w <= 5; w++) ...?by[w]]),
    'saturdayAndSunday': group([...?by[6], ...?by[7]]),
  };
}

/// A condition on a day's value: atLeast, atMost, above, below (value) or
/// within (minimum, maximum), bounds inclusive except above/below.
final class ValueCondition {
  ValueCondition(this.relation, {this.value, this.minimum, this.maximum}) {
    switch (relation) {
      case 'atLeast' || 'atMost' || 'above' || 'below':
        if (value == null || minimum != null || maximum != null)
          invalid('$relation takes value.');
      case 'within':
        if (minimum == null || maximum == null || value != null)
          invalid('within takes minimum and maximum.');
        if (minimum! > maximum!) invalid('minimum is at most maximum.');
      default:
        invalid('relation is atLeast, atMost, above, below or within.');
    }
  }
  final String relation;
  final double? value, minimum, maximum;

  bool meets(double v) => switch (relation) {
    'atLeast' => v >= value!,
    'atMost' => v <= value!,
    'above' => v > value!,
    'below' => v < value!,
    _ => v >= minimum! && v <= maximum!,
  };

  Map<String, Object?> toJson() => {
    'relation': relation,
    'value': ?value,
    'minimum': ?minimum,
    'maximum': ?maximum,
  };
}

/// Days meeting [condition]: known and met days, the share of known days,
/// the longest run of consecutive met days and the run ending on the last
/// date of the range (an unknown or unmet day ends a run).
Map<String, Object?> statsThreshold(
  List<DayValue> days,
  ValueCondition condition,
) {
  var known = 0, met = 0, run = 0, longest = 0;
  String? longestEnd;
  for (final d in days) {
    final ok = d.value != null && condition.meets(d.value!);
    if (d.value != null) known++;
    if (ok) met++;
    run = ok ? run + 1 : 0;
    if (run > longest) {
      longest = run;
      longestEnd = d.date;
    }
  }
  return {
    'condition': condition.toJson(),
    'days': days.length,
    'known': known,
    'met': met,
    'share': known == 0 ? null : _r(met / known),
    'longestRun': longest,
    'longestRunUntil': longestEnd == null ? null : addDays(longestEnd, 1),
    'currentRun': run,
  };
}

List<double> _ranks(List<double> v) {
  final order = List.generate(v.length, (i) => i)
    ..sort((a, b) => v[a].compareTo(v[b]));
  final ranks = List<double>.filled(v.length, 0);
  var i = 0;
  while (i < order.length) {
    var j = i;
    while (j + 1 < order.length && v[order[j + 1]] == v[order[i]]) j++;
    final rank = (i + j) / 2 + 1;
    for (var k = i; k <= j; k++) ranks[order[k]] = rank;
    i = j + 1;
  }
  return ranks;
}

double? _pearson(List<double> x, List<double> y) {
  final mx = _mean(x), my = _mean(y);
  var sxy = 0.0, sxx = 0.0, syy = 0.0;
  for (var i = 0; i < x.length; i++) {
    sxy += (x[i] - mx) * (y[i] - my);
    sxx += (x[i] - mx) * (x[i] - mx);
    syy += (y[i] - my) * (y[i] - my);
  }
  if (sxx == 0 || syy == 0) return null;
  return sxy / math.sqrt(sxx * syy);
}

double _atanh(double x) => .5 * math.log((1 + x) / (1 - x));
double _tanh(double x) => (math.exp(2 * x) - 1) / (math.exp(2 * x) + 1);

/// Pearson and Spearman correlation between [a] on each date and [b]
/// [lag] days later ([b] is already shifted: b[i] is the date lag days
/// after a[i]). Only pairs where both are known count; Pearson has a 95 %
/// Fisher-z interval from n > 3.
Map<String, Object?> statsCorrelate(
  List<DayValue> a,
  List<DayValue> b, {
  int lag = 0,
}) {
  if (a.length != b.length) invalid('Correlated series have equal lengths.');
  final x = <double>[], y = <double>[];
  for (var i = 0; i < a.length; i++) {
    if (a[i].value != null && b[i].value != null) {
      x.add(a[i].value!);
      y.add(b[i].value!);
    }
  }
  final base = {'lag': lag, 'pairs': x.length};
  if (x.length < 3) return {...base, 'status': 'too-few-pairs'};
  final r = _pearson(x, y);
  if (r == null) return {...base, 'status': 'no-variation'};
  final rho = _pearson(_ranks(x), _ranks(y));
  final out = <String, Object?>{
    ...base,
    'status': 'computed',
    'pearson': _r(r),
    'spearman': _r(rho),
  };
  if (x.length > 3 && r.abs() < 1) {
    final z = _atanh(r), se = 1 / math.sqrt(x.length - 3);
    out['pearsonLow'] = _r(_tanh(z - 1.96 * se));
    out['pearsonHigh'] = _r(_tanh(z + 1.96 * se));
  }
  return out;
}

/// [a] split by whether [b] (shifted by [lag] like [statsCorrelate]) meets
/// [condition]: each group's summary and the difference of means
/// (met − not met). Days where [b] is unknown are counted, not grouped.
Map<String, Object?> statsSplit(
  List<DayValue> a,
  List<DayValue> b,
  ValueCondition condition, {
  int lag = 0,
}) {
  if (a.length != b.length) invalid('Split series have equal lengths.');
  final met = <DayValue>[], notMet = <DayValue>[];
  var unknownGroup = 0;
  for (var i = 0; i < a.length; i++) {
    final g = b[i].value;
    if (g == null) {
      unknownGroup++;
    } else if (condition.meets(g)) {
      met.add(a[i]);
    } else {
      notMet.add(a[i]);
    }
  }
  final x = _known(met), y = _known(notMet);
  return {
    'condition': condition.toJson(),
    'lag': lag,
    'met': statsSummary(met),
    'notMet': statsSummary(notMet),
    'groupUnknown': unknownGroup,
    'meanDifference': x.isEmpty || y.isEmpty ? null : _r(_mean(x) - _mean(y)),
  };
}

/// Histogram of the known values: [buckets] equal-width bins from the
/// minimum to the maximum, or bins of [width] starting at a multiple of
/// it. Bins are [low, high); the last bin includes the maximum.
Map<String, Object?> statsDistribution(
  List<DayValue> days, {
  int? buckets,
  double? width,
}) {
  if ((buckets == null) == (width == null))
    invalid('distribution takes buckets or width.');
  if (buckets != null && (buckets < 1 || buckets > 100))
    invalid('buckets is 1–100.');
  if (width != null && width <= 0) invalid('width is positive.');
  final v = _known(days)..sort();
  if (v.isEmpty) return {'known': 0, 'bins': const <Object?>[]};
  final double lo, w;
  final int count;
  if (width != null) {
    lo = (v.first / width).floorToDouble() * width;
    w = width;
    count = math.max(1, ((v.last - lo) / w).floor() + 1);
    if (count > 1000) invalid('width gives more than 1000 bins.');
  } else {
    lo = v.first;
    count = buckets!;
    w = v.last == v.first ? 1 : (v.last - v.first) / count;
  }
  final counts = List<int>.filled(count, 0);
  for (final x in v) {
    counts[math.min(count - 1, ((x - lo) / w).floor())]++;
  }
  return {
    'known': v.length,
    'bins': [
      for (var i = 0; i < count; i++)
        {
          'low': _r(lo + i * w),
          'high': _r(lo + (i + 1) * w),
          'count': counts[i],
        },
    ],
  };
}

/// The local dates [from, until) shifted by [days].
(String, String) shiftRange(String from, String until, int days) =>
    (addDays(from, days), addDays(until, days));

/// Days in [from, until), for range checks.
int rangeDays(String from, String until) => daysBetween(from, until);

/// The comma-separated arguments of a derived series, split only at the
/// top level (nested parentheses keep their commas).
List<String> splitSeriesArguments(String text) {
  final out = <String>[];
  var depth = 0, start = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '(') depth++;
    if (c == ')') {
      depth--;
      if (depth < 0) invalid('Unbalanced parentheses in a series name.');
    }
    if (c == ',' && depth == 0) {
      out.add(text.substring(start, i));
      start = i + 1;
    }
  }
  if (depth != 0) invalid('Unbalanced parentheses in a series name.');
  out.add(text.substring(start));
  if (out.any((a) => a.isEmpty)) invalid('A series argument is empty.');
  return out;
}

/// Each day's most recent known value from that day or up to [days] − 1
/// days before; older values are not carried.
List<DayValue> carryLatest(List<DayValue> values, int days) {
  final out = <DayValue>[];
  int? lastIndex;
  for (var i = 0; i < values.length; i++) {
    if (values[i].value != null) lastIndex = i;
    final v = lastIndex != null && i - lastIndex < days
        ? values[lastIndex].value
        : null;
    out.add((
      date: values[i].date,
      status: v == null ? 'unknown' : 'value',
      value: v,
    ));
  }
  return out;
}

/// [a] and [b] combined day by day by ratio, difference or sum; a day is
/// known only when both are (and, for a ratio, [b] is not zero).
List<DayValue> combineSeries(String op, List<DayValue> a, List<DayValue> b) {
  if (a.length != b.length) invalid('Combined series have equal lengths.');
  return [
    for (var i = 0; i < a.length; i++)
      () {
        final x = a[i].value, y = b[i].value;
        final double? v = x == null || y == null
            ? null
            : switch (op) {
                'ratio' => y == 0 ? null : x / y,
                'difference' => x - y,
                'sum' => x + y,
                _ => invalid('Unknown combination $op.'),
              };
        return (
          date: a[i].date,
          status: v == null ? 'unknown' : 'value',
          value: v,
        );
      }(),
  ];
}
