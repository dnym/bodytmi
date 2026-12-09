import 'dart:math' as math;

import 'package:bodytmi_core/bodytmi_core.dart';

import 'daily_metrics.dart';
import 'diary_service.dart' show diaryDayKind;
import 'food_service.dart';
import 'progression_decision.dart';
import 'training_repository.dart';

const foodContributorsPolicy = 'bodytmi-food-contributors/1';
const mealTimingPolicy = 'bodytmi-meal-timing/1';
const sleepRegularityPolicy = 'bodytmi-sleep-regularity/1';
const progressionStatesPolicy = 'bodytmi-progression-states/1';

double _r(double v) => round3(v);

Map<String, Object?> _describe(List<double> v) {
  if (v.isEmpty) return {'known': 0};
  final mean = v.reduce((a, b) => a + b) / v.length;
  final sd = v.length < 2
      ? null
      : math.sqrt(
          v.fold<double>(0, (s, x) => s + (x - mean) * (x - mean)) /
              (v.length - 1),
        );
  return {
    'known': v.length,
    'mean': _r(mean),
    'sd': ?(sd == null ? null : _r(sd)),
  };
}

void _checkRange(String from, String until) {
  checkDate(from, 'from');
  checkDate(until, 'until');
  final days = daysBetween(from, until);
  if (days < 1 || days > 3660) invalid('A range spans 1–3660 days.');
}

/// Read-only helpers specific to one data source, for questions the
/// generic daily series do not answer.
final class DomainStats {
  const DomainStats(this.repository);
  final TrainingRepository repository;

  Future<Set<String>> _completeDays() async => {
    for (final r in await repository.dietRecords(kind: diaryDayKind))
      if (r.snapshot['status'] == 'complete') r.snapshot['date']! as String,
  };

  Future<List<DiaryEntry>> _entries(
    String from,
    String until,
    bool onlyComplete,
  ) async {
    final complete = onlyComplete ? await _completeDays() : null;
    return [
      for (final e in await repository.diaryEntries(
        fromDate: from,
        untilDate: until,
      ))
        if (complete == null || complete.contains(e.date)) e,
    ];
  }

  /// Which foods supplied most of [nutrientId] in the diary days of
  /// [from, until) (policy bodytmi-food-contributors/1): per food (quick
  /// entries by their name, else as one "quick entries" group) the
  /// entries, the amount in the nutrient's display unit and the share of
  /// the total. Entries without a value for the nutrient are counted, not
  /// guessed. [onlyComplete] keeps diary days marked complete.
  Future<Map<String, Object?>> foodContributors({
    required String from,
    required String until,
    required String nutrientId,
    int limit = 10,
    bool onlyComplete = true,
  }) async {
    _checkRange(from, until);
    final def = nutrient(nutrientId);
    if (limit < 1 || limit > 100) invalid('limit is 1–100.');
    final entries = await _entries(from, until, onlyComplete);
    final lookup = await FoodService(repository).lookup();
    final math_ = FoodMath(lookup);
    final totals = <String, ({String name, String kind, int n, Fraction v})>{};
    var unknown = 0;
    var total = Fraction.zero;
    for (final e in entries) {
      final n = e.nutrition(math_);
      final value = n.display(nutrientId);
      if (value == null || n.status(nutrientId) != 'known') {
        unknown++;
        continue;
      }
      final String key, name, kind;
      if (e.food case final ref?) {
        key = 'food:${ref.id}';
        name = lookup(ref).food.name;
        kind = 'food';
      } else {
        name = e.name ?? 'Quick entries';
        key = 'quick:$name';
        kind = 'quick';
      }
      final prev = totals[key];
      totals[key] = (
        name: name,
        kind: kind,
        n: (prev?.n ?? 0) + 1,
        v: (prev?.v ?? Fraction.zero) + value,
      );
      total += value;
    }
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.v.compareTo(a.value.v));
    String fixed(Fraction f) => f.round(fractionDigits: 3).toString();
    return {
      'policy': foodContributorsPolicy,
      'from': from,
      'until': until,
      'nutrient': nutrientId,
      'unit': def.unit.name,
      'onlyComplete': onlyComplete,
      'days': {for (final e in entries) e.date}.length,
      'entries': entries.length,
      'entriesWithoutValue': unknown,
      'total': fixed(total),
      'foods': ranked.length,
      'contributors': [
        for (final e in ranked.take(limit))
          {
            if (e.value.kind == 'food')
              'foodId': e.key.substring('food:'.length),
            'name': e.value.name,
            'kind': e.value.kind,
            'entries': e.value.n,
            'amount': fixed(e.value.v),
            'share': total.isZero
                ? null
                : _r(double.parse(fixed(e.value.v / total))),
          },
      ],
    };
  }

  /// Eating times per diary day in [from, until) (policy
  /// bodytmi-meal-timing/1): the first and last entry with energy, in
  /// minutes after local midnight of the diary date (after-midnight
  /// entries of a late day exceed 1440), the window between them, and the
  /// energy per meal label. Summaries are over days with timed energy.
  Future<Map<String, Object?>> mealTiming({
    required String from,
    required String until,
    bool onlyComplete = true,
  }) async {
    _checkRange(from, until);
    final entries = await _entries(from, until, onlyComplete);
    final math_ = FoodMath(await FoodService(repository).lookup());
    final byDate = <String, List<(int, String, double)>>{};
    for (final e in entries) {
      final energy = e.nutrition(math_).display('energy');
      if (energy == null || energy.isZero) continue;
      final clock = DailyMetricService.clockOn(
        e.date,
        e.instant,
        parseOffsetMinutes(e.at, 'at'),
      );
      byDate.putIfAbsent(e.date, () => []).add((
        clock,
        e.meal ?? 'unassigned',
        double.parse(energy.round(fractionDigits: 3).toString()),
      ));
    }
    final dates = byDate.keys.toList()..sort();
    final firsts = <double>[], lasts = <double>[], windows = <double>[];
    final mealEnergy = <String, double>{};
    final mealDays = <String, Set<String>>{};
    var energy = 0.0;
    final days = <Map<String, Object?>>[];
    for (final d in dates) {
      final items = byDate[d]!..sort((a, b) => a.$1.compareTo(b.$1));
      final first = items.first.$1, last = items.last.$1;
      firsts.add(first.toDouble());
      lasts.add(last.toDouble());
      windows.add((last - first).toDouble());
      var dayEnergy = 0.0;
      for (final (_, meal, kcal) in items) {
        mealEnergy[meal] = (mealEnergy[meal] ?? 0) + kcal;
        mealDays.putIfAbsent(meal, () => {}).add(d);
        dayEnergy += kcal;
      }
      energy += dayEnergy;
      days.add({
        'date': d,
        'first': first,
        'last': last,
        'windowMinutes': last - first,
        'entries': items.length,
        'energy': _r(dayEnergy),
      });
    }
    final meals = mealEnergy.keys.toList()
      ..sort((a, b) => mealEnergy[b]!.compareTo(mealEnergy[a]!));
    return {
      'policy': mealTimingPolicy,
      'from': from,
      'until': until,
      'onlyComplete': onlyComplete,
      'days': dates.length,
      'first': _describe(firsts),
      'last': _describe(lasts),
      'windowMinutes': _describe(windows),
      'meals': [
        for (final m in meals)
          {
            'meal': m,
            'days': mealDays[m]!.length,
            'energy': _r(mealEnergy[m]!),
            'share': energy == 0 ? null : _r(mealEnergy[m]! / energy),
          },
      ],
      'byDay': days,
    };
  }

  /// Timing and spread of main sleeps whose wake date is in [from, until)
  /// (policy bodytmi-sleep-regularity/1): duration (asleep minutes, else
  /// the sleep period), onset, wake and midpoint in minutes after local
  /// midnight of the wake date (before midnight negative), each with mean
  /// and SD; the mean absolute midpoint change between consecutive nights;
  /// and midpoints on Monday–Friday wake dates against Saturday–Sunday.
  Future<Map<String, Object?>> sleepRegularity({
    required String from,
    required String until,
  }) async {
    _checkRange(from, until);
    final nights = [
      for (final r in await repository.sleepRecords(
        fromDate: from,
        untilDate: until,
      ))
        if (r.isMain) r,
    ];
    final byDate = <String, SleepRecord>{};
    for (final r in nights) {
      byDate.putIfAbsent(r.date, () => r);
    }
    final dates = byDate.keys.toList()..sort();
    final duration = <double>[], onset = <double>[], wake = <double>[];
    final midpoint = <String, double>{};
    for (final d in dates) {
      final r = byDate[d]!;
      duration.add((r.asleepMinutes ?? r.sleepPeriodMinutes).toDouble());
      onset.add(DailyMetricService.clockOn(d, r.onset, r.onsetOffset) * 1.0);
      wake.add(DailyMetricService.clockOn(d, r.wakeAt, r.wakeOffset) * 1.0);
      midpoint[d] =
          DailyMetricService.clockOn(
            d,
            r.onset.add(Duration(minutes: r.sleepPeriodMinutes ~/ 2)),
            r.wakeOffset,
          ) *
          1.0;
    }
    final changes = <double>[];
    for (var i = 1; i < dates.length; i++) {
      if (daysBetween(dates[i - 1], dates[i]) == 1)
        changes.add((midpoint[dates[i]]! - midpoint[dates[i - 1]]!).abs());
    }
    final weekday = <double>[], weekend = <double>[];
    for (final d in dates) {
      (DateTime.parse(d).weekday >= 6 ? weekend : weekday).add(midpoint[d]!);
    }
    final wd = _describe(weekday), we = _describe(weekend);
    return {
      'policy': sleepRegularityPolicy,
      'from': from,
      'until': until,
      'nights': dates.length,
      'durationMinutes': _describe(duration),
      'onset': _describe(onset),
      'wake': _describe(wake),
      'midpoint': _describe(midpoint.values.toList()),
      'midpointNightToNight': {
        'pairs': changes.length,
        if (changes.isNotEmpty)
          'meanAbsoluteChange': _r(
            changes.reduce((a, b) => a + b) / changes.length,
          ),
      },
      'midpointMondayToFriday': wd,
      'midpointSaturdayAndSunday': we,
      if (wd['mean'] != null && we['mean'] != null)
        'weekendMidpointLater': _r(
          (we['mean']! as double) - (wd['mean']! as double),
        ),
    };
  }

  /// The state of every progression track from its decisions (policy
  /// bodytmi-progression-states/1), one entry per run (or ad hoc),
  /// workout, slot and role: the rule type, the latest decision's status,
  /// outcome and session, the next targets and failure counter it leaves,
  /// and the last resolved decision when the latest is still pending.
  /// Reconciliation receipts, link chains and retirements can re-anchor a
  /// track; `progression track` gives that exact anchor.
  Future<Map<String, Object?>> progressionStates({String? runId}) async {
    final byTrack = <String, List<ProgressionDecision>>{};
    for (final d in await repository.progressionDecisions()) {
      if (runId != null && d.runId != runId) continue;
      final key = [d.runId ?? '', d.templateId, d.slotId, d.role].join('|');
      byTrack.putIfAbsent(key, () => []).add(d);
    }
    Map<String, Object?> view(ProgressionDecision d) => {
      'decisionId': d.id,
      'status': d.status,
      'outcome': d.proposal.outcome,
      'sessionId': d.session.id,
      'sessionStartedAt': d.session.startedAtText,
      'resolvedAt': ?d.resolvedAt?.toUtc().toIso8601String(),
      'failedSessions': d.failedSessions,
      'nextTargets': [
        for (final set in d.nextSets)
          {for (final e in set.entries) e.key: e.value.toJson()},
      ],
    };
    final tracks = <Map<String, Object?>>[];
    final keys = byTrack.keys.toList()..sort();
    var pending = 0;
    for (final k in keys) {
      final list = byTrack[k]!
        ..sort((a, b) {
          final s = a.session.startedAt.compareTo(b.session.startedAt);
          return s != 0 ? s : a.sequence.compareTo(b.sequence);
        });
      final latest = list.last;
      final resolved = list.lastWhere(
        (d) => d.resolvedAt != null,
        orElse: () => latest,
      );
      if (latest.resolvedAt == null) pending++;
      tracks.add({
        'runId': latest.runId,
        'templateId': latest.templateId,
        'slotId': latest.slotId,
        'role': latest.role,
        'ruleType': latest.ruleType,
        if (latest.preset case final p?)
          'preset': {'id': p.id, 'revision': p.revision},
        'decisions': list.length,
        'latest': view(latest),
        if (latest.resolvedAt == null && resolved.resolvedAt != null)
          'lastResolved': view(resolved),
      });
    }
    return {
      'policy': progressionStatesPolicy,
      'runId': ?runId,
      'tracks': tracks,
      'pending': pending,
    };
  }
}
