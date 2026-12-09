import 'package:bodytmi_core/bodytmi_core.dart';

import 'observation_service.dart';
import 'training_repository.dart';

const waterCupsKind = 'water-cups';

(String, int) decodeWaterCups(Map<String, Object?> s) =>
    ('cups', WaterCupsRevision.fromJson(s).number);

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
    return {
      'date': date,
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
}
