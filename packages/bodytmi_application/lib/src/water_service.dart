import 'package:bodytmi_core/bodytmi_core.dart';

import 'body_service.dart';
import 'daily_metrics.dart';
import 'diary_service.dart';
import 'observation_service.dart';
import 'training_repository.dart';

const waterCupsKind = 'water-cups';
const waterSettingsKind = 'water-settings';
const waterExtraKind = 'water-extra';

/// Minutes after the start (and before the end) a weigh-in still counts as
/// before (after) the workout.
const sweatGraceMinutes = 15;

(String, int) decodeWaterCups(Map<String, Object?> s) =>
    ('cups', WaterCupsRevision.fromJson(s).number);

(String, int) decodeWaterSettings(Map<String, Object?> s) =>
    ('settings', WaterSettingsRevision.fromJson(s).number);

(String, int) decodeWaterExtra(Map<String, Object?> s) {
  final e = WaterDayExtra.fromJson(s);
  return (e.date, e.number);
}

/// Water drinks are ordinary `water-intake` observations; the user's cup
/// sizes are a numbered diet record.
final class WaterService {
  const WaterService(this.repository);
  final TrainingRepository repository;

  Future<WaterCupsRevision?> cupsRevision() async {
    final rows = await repository.dietRecords(kind: waterCupsKind);
    return rows.isEmpty ? null : WaterCupsRevision.fromJson(rows.last.snapshot);
  }

  /// The user's cups (revision 0 = the defaults, not yet saved).
  Future<Map<String, Object?>> cups() async {
    final r = await cupsRevision();
    return {
      'revision': r?.number ?? 0,
      'cups': [for (final c in r?.cups ?? defaultWaterCups) c.toJson()],
    };
  }

  Future<WaterCupsRevision> setCups(
    List<WaterCup> cups,
    int expectedRevision,
  ) => repository.transaction(() async {
    final before = await cupsRevision();
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Cups changed.');
    final next = WaterCupsRevision.publish(cups, previous: before);
    await repository.saveDietRecord(
      DietRecord(waterCupsKind, 'cups', next.number, next.toJson()),
    );
    return next;
  });

  Future<WaterSettingsRevision?> settingsRevision() async {
    final rows = await repository.dietRecords(kind: waterSettingsKind);
    return rows.isEmpty
        ? null
        : WaterSettingsRevision.fromJson(rows.last.snapshot);
  }

  /// The water settings (revision 0 = nothing chosen: no exercise rule).
  Future<Map<String, Object?>> settings() async {
    final r = await settingsRevision();
    // The amounts last used for a hot day and for sauna, to offer again:
    // from the latest day that ever had one, even if the tag was removed.
    final all =
        [
          for (final x in await repository.dietRecords(kind: waterExtraKind))
            WaterDayExtra.fromJson(x.snapshot),
        ]..sort((a, b) {
          final d = a.date.compareTo(b.date);
          return d != 0 ? d : a.number.compareTo(b.number);
        });
    int? hot, sauna;
    for (final e in all) {
      hot = e.hot ?? hot;
      sauna = e.sauna ?? sauna;
    }
    return {
      'revision': r?.number ?? 0,
      'exerciseRule': r?.exerciseRule ?? 'none',
      'lastExtra': {'hotMilliliters': hot, 'saunaMilliliters': sauna},
    };
  }

  Future<WaterSettingsRevision> setSettings(
    String exerciseRule,
    int expectedRevision,
  ) => repository.transaction(() async {
    final before = await settingsRevision();
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'Water settings changed.');
    final next = WaterSettingsRevision.publish(exerciseRule, previous: before);
    await repository.saveDietRecord(
      DietRecord(waterSettingsKind, 'settings', next.number, next.toJson()),
    );
    return next;
  });

  Future<WaterDayExtra?> extra(String date) async {
    WaterDayExtra? latest;
    for (final r in await repository.dietRecords(kind: waterExtraKind)) {
      if (r.id == date && r.number > (latest?.number ?? 0))
        latest = WaterDayExtra.fromJson(r.snapshot);
    }
    return latest;
  }

  /// Sets what [date]'s target is raised by for a hot day and for sauna;
  /// null removes that tag.
  Future<WaterDayExtra> setExtra(
    String date, {
    int? hot,
    int? sauna,
    required int expectedRevision,
  }) => repository.transaction(() async {
    final before = await extra(date);
    if ((before?.number ?? 0) != expectedRevision)
      throw const BodyTmiException('conflict', 'The day changed.');
    final next = WaterDayExtra.publish(
      date,
      hot: hot,
      sauna: sauna,
      previous: before,
    );
    await repository.saveDietRecord(
      DietRecord(waterExtraKind, date, next.number, next.toJson()),
    );
    return next;
  });

  /// The latest health-context weigh-in on or before [date], in kg.
  Future<double?> _mass(String date) async {
    final rows = [
      for (final r in await ObservationService(repository).list(
        measureId: 'body-mass',
        attributes: {'context': 'health'},
        untilDate: addDays(date, 1),
      ))
        if (!r.deleted && r.observation.observedAt != null) r.observation,
    ]..sort((a, b) => a.observedAt!.compareTo(b.observedAt!));
    return rows.isEmpty
        ? null
        : double.parse('${Quantity.fromJson(rows.last.value).value}');
  }

  /// Records one drink; an identical retry returns the stored record.
  Future<ObservationRecord> drink({
    required String id,
    required String at,
    required Quantity volume,
  }) {
    checkDrinkVolume(volume);
    return ObservationService(repository).save({
      'id': id,
      'measure': waterIntakeMeasure,
      'value': volume.toJson(),
      'observedAt': at,
    }, 0);
  }

  /// One local date's drinks, oldest first, and their total in ml (null
  /// when nothing was recorded: unknown, not zero).
  Future<Map<String, Object?>> day(String date) async {
    final next = addDays(date, 1);
    final drinks = [
      for (final r in await ObservationService(
        repository,
      ).list(measureId: waterIntakeMeasure, fromDate: date, untilDate: next))
        if (!r.deleted && r.observation.observedAt != null) r.observation,
    ]..sort((a, b) => a.observedAt!.compareTo(b.observedAt!));
    var total = Decimal.zero;
    for (final o in drinks) {
      total += Quantity.fromJson(o.value).value;
    }
    final drinksMl = drinks.isEmpty ? null : total * Decimal.parse('1000');
    final diary = await DiaryService(
      repository,
    ).day(date, nutrients: ['water']);
    final water =
        ((diary['totals']! as Map)['nutrients']! as Map)['water']! as Map;
    final diaryStatus = diary['status']! as String;
    // Food water is a mass; 1 g counts as 1 ml.
    final foodMl = diaryStatus == 'unlogged' || water['value'] == null
        ? null
        : Decimal.parse(water['value']! as String);
    final profile = (await BodyService(repository).profile())?.profile;
    final reference = waterReference(profile?.sex, profile?.ageOn(date));
    final added = await extra(date);
    final rule = (await settingsRevision())?.exerciseRule ?? 'none';
    Map<String, Object?>? thumb;
    if (rule == 'galpin') {
      final minutes = (await DailyMetricService(repository).evaluate(
        DailyMetric.fromJson({'source': 'training', 'field': 'minutes'}),
        date,
        next,
      )).single.value;
      thumb = galpinRule(
        massKilograms: await _mass(date),
        minutes: minutes ?? 0,
        hot: added?.hot != null,
      );
    }
    final referenceMl = reference['milliliters'] as int?;
    return {
      'date': date,
      // What the user added for this day (hot day, sauna), their amounts.
      'extra': {
        'revision': added?.number ?? 0,
        'hotMilliliters': added?.hot,
        'saunaMilliliters': added?.sauna,
        'milliliters': added?.milliliters ?? 0,
      },
      // The reference plus the day's own additions.
      'targetMilliliters': referenceMl == null
          ? null
          : referenceMl + (added?.milliliters ?? 0),
      'exerciseRule': thumb,
      'food': {
        'diaryStatus': diaryStatus,
        'status': diaryStatus == 'unlogged' ? 'unavailable' : water['status'],
        'milliliters': foodMl?.toString(),
        'knownItems': water['knownItems'],
        // Items whose water was estimated by difference from the label.
        'estimatedItems': water['derivedItems'] ?? 0,
        'items': (diary['totals']! as Map)['items'],
        'note': 'Water in diary foods; 1 g counts as 1 ml.',
      },
      // Water logged only as food (tap water from the food database) counts
      // without any drink.
      'totalWithFoodMilliliters': foodMl == null
          ? null
          : ((drinksMl ?? Decimal.zero) + foodMl).toString(),
      // No recorded drinks, partly known food water, or a diary day not
      // marked complete, can only make the total higher.
      'totalIsLowerBound':
          foodMl != null &&
          (drinksMl == null ||
              water['status'] != 'known' ||
              diaryStatus != 'complete'),
      'reference': reference,
      'totalMilliliters': drinks.isEmpty
          ? null
          : (total * Decimal.parse('1000')).toString(),
      'drinks': [
        for (final o in drinks)
          {
            'id': o.id,
            'observedAt': o.observedAtText,
            'volume': Quantity.fromJson(o.value).toJson(),
            'contentVersion': o.contentVersion,
          },
      ],
    };
  }

  /// A sweat-rate estimate for a finished (or ended) training session from
  /// the last [context] weigh-in at most [windowMinutes] before it starts and
  /// the first at most [windowMinutes] after it ends ([sweatGraceMinutes]
  /// into the workout and before its end also count). Fluid is [fluid] when
  /// given, else the water drinks recorded between the two weigh-ins.
  /// Writes nothing; missing weigh-ins give status insufficient.
  Future<Map<String, Object?>> sweatRate(
    String sessionId, {
    String context = 'training',
    int windowMinutes = 120,
    Quantity? fluid,
    Quantity? urine,
  }) => repository.transaction(() async {
    if (windowMinutes < 1 || windowMinutes > 720)
      invalid('windowMinutes is 1–720.');
    final session =
        await repository.session(sessionId) ??
        (throw BodyTmiException('not_found', 'Session not found: $sessionId.'));
    final start = session.startedAt;
    final end = session.trainingEndedAt;
    final base = <String, Object?>{
      'policy': sweatRatePolicy,
      'sessionId': sessionId,
      'context': context,
      'windowMinutes': windowMinutes,
    };
    if (end == null)
      return {
        ...base,
        'status': 'insufficient',
        'reasons': ['The workout has not ended.'],
      };
    final window = Duration(minutes: windowMinutes);
    final weighIns = [
      for (final r in await ObservationService(
        repository,
      ).list(measureId: 'body-mass', attributes: {'context': context}))
        if (!r.deleted && r.observation.observedAt != null) r.observation,
    ]..sort((a, b) => a.observedAt!.compareTo(b.observedAt!));
    Observation? before, after;
    // A weigh-in just after pressing start (or just before finishing)
    // still counts: the rate uses the weigh-in times, not the workout's.
    const grace = Duration(minutes: sweatGraceMinutes);
    for (final o in weighIns) {
      final t = o.observedAt!;
      if (!t.isAfter(start.add(grace)) && !t.isBefore(start.subtract(window)))
        before = o;
    }
    for (final o in weighIns) {
      final t = o.observedAt!;
      if (!t.isBefore(end.subtract(grace)) &&
          !t.isAfter(end.add(window)) &&
          (before == null || t.isAfter(before.observedAt!))) {
        after = o;
        break;
      }
    }
    final reasons = [
      if (before == null)
        'No $context weigh-in from $windowMinutes minutes before the start '
            'to $sweatGraceMinutes minutes after it.',
      if (after == null)
        'No later $context weigh-in from $sweatGraceMinutes minutes before '
            'the end to $windowMinutes minutes after it.',
    ];
    if (reasons.isNotEmpty)
      return {...base, 'status': 'insufficient', 'reasons': reasons};
    final drinks = [
      for (final r in await ObservationService(
        repository,
      ).list(measureId: waterIntakeMeasure))
        if (!r.deleted &&
            r.observation.observedAt != null &&
            !r.observation.observedAt!.isBefore(before!.observedAt!) &&
            !r.observation.observedAt!.isAfter(after!.observedAt!))
          r.observation,
    ];
    var drunk = Decimal.zero;
    for (final d in drinks) {
      drunk += Quantity.fromJson(d.value).value;
    }
    Map<String, Object?> weighIn(Observation o) => {
      'id': o.id,
      'observedAt': o.observedAtText,
      'mass': Quantity.fromJson(o.value).toJson(),
    };
    return {
      ...base,
      'status': 'estimated',
      'before': weighIn(before!),
      'after': weighIn(after!),
      'fluidSource': fluid == null ? 'drinks' : 'request',
      if (fluid == null) 'drinkIds': [for (final d in drinks) d.id],
      ...estimateSweatRate(
        before: Quantity.fromJson(before.value),
        after: Quantity.fromJson(after.value),
        beforeAt: before.observedAt!,
        afterAt: after.observedAt!,
        fluid: fluid ?? Quantity(drunk.toString(), 'l'),
        urine: urine,
      ),
    };
  });
}
