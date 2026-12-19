import 'diary.dart' show checkDate;
import 'errors.dart';
import 'fraction.dart';
import 'quantity.dart';

/// The built-in measure that water drinks are recorded under.
const waterIntakeMeasure = 'water-intake';

/// One of the user's own cup sizes, e.g. glass 250 ml.
final class WaterCup {
  WaterCup._(this.name, this.volume);
  factory WaterCup.fromJson(Object? input) {
    final j = jsonObject(input, 'cup');
    checkKeys(j, {'name', 'volume'});
    final name = j['name'];
    if (name is! String || name.trim().isEmpty || name.length > 60)
      invalid('A cup name is nonempty text of at most 60 characters.');
    final volume = Quantity.fromJson(j['volume']);
    checkDrinkVolume(volume);
    return WaterCup._(name.trim(), volume);
  }
  final String name;
  final Quantity volume;
  Map<String, Object?> toJson() => {'name': name, 'volume': volume.toJson()};
}

/// A drink is a positive volume of at most five litres.
void checkDrinkVolume(Quantity volume) {
  if (volume.dimension != Dimension.volume)
    invalid('Water is recorded as a volume.');
  if (volume.compareTo(Quantity('0', 'ml')) <= 0 ||
      volume.compareTo(Quantity('5', 'l')) > 0)
    invalid('A drink is more than 0 ml and at most 5 l.');
}

/// The cup buttons offered when the user has not chosen their own.
final defaultWaterCups = List<WaterCup>.unmodifiable([
  WaterCup._('Glass', Quantity('250', 'ml')),
  WaterCup._('Bottle', Quantity('500', 'ml')),
]);

/// A numbered revision of the user's cup sizes: 1–12 cups with distinct
/// names (case ignored), in the order the buttons appear.
final class WaterCupsRevision {
  WaterCupsRevision._(this.number, this.cups);
  factory WaterCupsRevision.publish(
    List<WaterCup> cups, {
    WaterCupsRevision? previous,
  }) => WaterCupsRevision._((previous?.number ?? 0) + 1, _checked(cups));
  factory WaterCupsRevision.fromJson(Object? input) {
    final j = jsonObject(input, 'water cups');
    checkKeys(j, {'schemaVersion', 'revision', 'cups'});
    final n = j['revision'];
    if (j['schemaVersion'] != 1 || n is! int || n < 1)
      invalid('Invalid water cups revision.');
    return WaterCupsRevision._(n, _checked(parseWaterCups(j['cups'])));
  }
  final int number;
  final List<WaterCup> cups;
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'cups': [for (final c in cups) c.toJson()],
  };
}

List<WaterCup> parseWaterCups(Object? input) {
  if (input is! List) invalid('cups is a list.');
  return [for (final c in input) WaterCup.fromJson(c)];
}

List<WaterCup> _checked(List<WaterCup> cups) {
  if (cups.isEmpty || cups.length > 12) invalid('Keep 1 to 12 cups.');
  final names = <String>{};
  for (final c in cups) {
    if (!names.add(c.name.toLowerCase()))
      invalid('Cup names must differ: ${c.name}.');
  }
  return List.unmodifiable(cups);
}

const waterReferencePolicy = 'bodytmi-water-reference/1';
const waterReferenceSource =
    'NNR 2023, fluid and water balance (adequate intake from EFSA 2010)';
const _waterReferenceBasis =
    'Total water from drinks and food moisture, at moderate ambient '
    'temperature and physical activity (PAL 1.6); 14 years or older. '
    'Hot weather and exercise raise the need.';
const _waterAi = {'female': 2000, 'male': 2500};

/// The adequate intake of total water (drinks plus water in food) for
/// [sex] (`female`/`male`) at [age] in whole years. Without a sex both
/// values are given as options; without a birth date the adult value is
/// given and `ageAssumed` says so; children are not modelled.
Map<String, Object?> waterReference(String? sex, int? age) {
  final base = {
    'policy': waterReferencePolicy,
    'source': waterReferenceSource,
    'basis': _waterReferenceBasis,
  };
  if (age != null && age < 14)
    return {
      ...base,
      'milliliters': null,
      'reason': 'Children have other values in NNR 2023; not modelled.',
    };
  final ml = _waterAi[sex];
  if (ml == null)
    return {
      ...base,
      'milliliters': null,
      'options': [
        for (final e in _waterAi.entries)
          {'sex': e.key, 'milliliters': e.value},
      ],
      'reason': 'Sex is not set in the profile.',
    };
  return {
    ...base,
    'sex': sex,
    'milliliters': ml,
    'ageAssumed': ?(age == null ? true : null),
  };
}

const sweatRatePolicy = 'bodytmi-sweat-rate/1';

/// ACSM: "The goal of drinking during exercise is to prevent excessive
/// (>2% body weight loss from water deficit) dehydration" (abstract,
/// checked 2026-12-09 via Europe PMC).
const fluidLossLimitPercent = 2;
const fluidLossGuidance = {
  'limitPercent': '$fluidLossLimitPercent',
  'source':
      'American College of Sports Medicine position stand: Exercise and '
      'fluid replacement (Sawka et al., Med Sci Sports Exerc 2007;'
      '39(2):377-390, doi:10.1249/mss.0b013e31802ca597)',
};

/// Sweat loss between two weigh-ins: the drop in body mass plus fluid drunk
/// minus urine passed, 1 kg counted as 1 l, per hour of the time between
/// the weigh-ins. Respiratory and metabolic mass losses are ignored, so it
/// is an estimate. The body-mass change is also given as a percentage of
/// the first weigh-in (negative is a loss), and compared with the ACSM
/// position stand's aim for drinking during exercise: to prevent a body
/// mass loss from water deficit of more than 2 % ([fluidLossGuidance]).
Map<String, Object?> estimateSweatRate({
  required Quantity before,
  required Quantity after,
  required DateTime beforeAt,
  required DateTime afterAt,
  required Quantity fluid,
  Quantity? urine,
}) {
  if (before.dimension != Dimension.mass || after.dimension != Dimension.mass)
    invalid('Weigh-ins are masses.');
  if (fluid.dimension != Dimension.volume ||
      (urine != null && urine.dimension != Dimension.volume))
    invalid('Fluid and urine are volumes.');
  final seconds = afterAt.difference(beforeAt).inSeconds;
  if (seconds <= 0) invalid('The second weigh-in must be after the first.');
  if (seconds > 12 * 3600)
    invalid('Weigh-ins more than 12 hours apart do not give a sweat rate.');
  // Canonical kg and l; 1 kg = 1 l = 1000 ml.
  final b = Fraction.decimal(before.value), a = Fraction.decimal(after.value);
  final drop = b - a;
  final litres =
      drop +
      Fraction.decimal(fluid.value) -
      (urine == null ? Fraction.zero : Fraction.decimal(urine.value));
  final ml = litres * Fraction.integer(1000);
  final perHour = ml * Fraction.integer(3600) / Fraction.integer(seconds);
  String r(Fraction f, int digits) =>
      f.round(fractionDigits: digits).toString();
  return {
    'policy': sweatRatePolicy,
    'minutes': r(Fraction.integer(seconds) / Fraction.integer(60), 1),
    'massChangeKilograms': r(a - b, 3),
    'massChangePercent': r((a - b) * Fraction.integer(100) / b, 2),
    'fluidMilliliters': r(
      Fraction.decimal(fluid.value) * Fraction.integer(1000),
      0,
    ),
    'urineMilliliters': urine == null
        ? null
        : r(Fraction.decimal(urine.value) * Fraction.integer(1000), 0),
    'sweatLossMilliliters': r(ml, 0),
    'sweatRateMillilitersPerHour': r(perHour, 0),
    // More drunk than lost plus a mass gain gives a negative "loss": the
    // inputs do not add up (a missed drink, or urine not entered).
    'consistent': litres.compareTo(Fraction.zero) >= 0,
    'guidance': {
      ...fluidLossGuidance,
      'exceeded':
          (drop * Fraction.integer(100) / b).compareTo(
            Fraction.integer(fluidLossLimitPercent),
          ) >
          0,
    },
    'assumptions': [
      '1 kg of body-mass change counts as 1 l of sweat.',
      'Respiratory and metabolic mass losses are ignored.',
      'Food eaten between the weigh-ins is not counted.',
    ],
  };
}

/// The user's water settings, a numbered revision. `exerciseRule` is `none`
/// (default) or `galpin`: an opt-in rule of thumb, never a default.
final class WaterSettingsRevision {
  WaterSettingsRevision._(this.number, this.exerciseRule);
  factory WaterSettingsRevision.publish(
    String exerciseRule, {
    WaterSettingsRevision? previous,
  }) =>
      WaterSettingsRevision._((previous?.number ?? 0) + 1, _rule(exerciseRule));
  factory WaterSettingsRevision.fromJson(Object? input) {
    final j = jsonObject(input, 'water settings');
    checkKeys(j, {'schemaVersion', 'revision', 'exerciseRule'});
    final n = j['revision'];
    if (j['schemaVersion'] != 1 || n is! int || n < 1)
      invalid('Invalid water settings revision.');
    return WaterSettingsRevision._(n, _rule(j['exerciseRule']));
  }
  static String _rule(Object? v) => v == 'none' || v == 'galpin'
      ? v! as String
      : invalid('exerciseRule is none or galpin.');
  final int number;
  final String exerciseRule;
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'exerciseRule': exerciseRule,
  };
}

/// What the user adds to one day's water target: for a hot day and for
/// sauna, each their own amount in whole millilitres (1–5000). The amounts
/// are the user's; no guideline gives a fixed figure.
final class WaterDayExtra {
  WaterDayExtra._(this.number, this.date, this.hot, this.sauna);
  factory WaterDayExtra.publish(
    String date, {
    int? hot,
    int? sauna,
    WaterDayExtra? previous,
  }) => WaterDayExtra._(
    (previous?.number ?? 0) + 1,
    checkDate(date, 'date'),
    _amount(hot, 'hot'),
    _amount(sauna, 'sauna'),
  );
  factory WaterDayExtra.fromJson(Object? input) {
    final j = jsonObject(input, 'water day extra');
    checkKeys(j, {'schemaVersion', 'revision', 'date', 'hot', 'sauna'});
    final n = j['revision'];
    if (j['schemaVersion'] != 1 || n is! int || n < 1)
      invalid('Invalid water day extra revision.');
    return WaterDayExtra._(
      n,
      checkDate(j['date'], 'date'),
      _amount(j['hot'], 'hot'),
      _amount(j['sauna'], 'sauna'),
    );
  }
  static int? _amount(Object? v, String name) {
    if (v == null) return null;
    if (v is! int || v < 1 || v > 5000)
      invalid('$name is 1–5000 whole millilitres, or absent.');
    return v;
  }

  final int number;
  final String date;

  /// Millilitres added for a hot day, and for sauna; null when not tagged.
  final int? hot, sauna;
  int get milliliters => (hot ?? 0) + (sauna ?? 0);
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'revision': number,
    'date': date,
    'hot': ?hot,
    'sauna': ?sauna,
  };
}

const exerciseRulePolicy = 'bodytmi-water-exercise-rule/1';
const galpinRuleSource = 'Galpin rule of thumb (Huberman Lab newsletter, 2023)';

/// The opt-in Galpin rule of thumb for fluid during exercise: body mass in
/// kg × 2 ml every 15–20 minutes, so a range for [minutes] of exercise
/// (the low end drinks every 20 minutes, the high end every 15); in heat
/// 50–100 % more. Rounded to 10 ml. A podcast heuristic, not a tested
/// guideline: shown beside the day's target and never added to it.
Map<String, Object?> galpinRule({
  required double? massKilograms,
  required double minutes,
  required bool hot,
}) {
  final base = <String, Object?>{
    'policy': exerciseRulePolicy,
    'rule': 'galpin',
    'source': galpinRuleSource,
    'note': 'A rule of thumb, not a tested guideline; not added to the target.',
    'exerciseMinutes': minutes.round(),
    'hot': hot,
  };
  if (massKilograms == null)
    return {
      ...base,
      'lowMilliliters': null,
      'highMilliliters': null,
      'reason': 'No body mass is recorded.',
    };
  int ml(double every, double factor) =>
      (massKilograms * 2 * minutes / every * factor / 10).round() * 10;
  return {
    ...base,
    'massKilograms': massKilograms.toStringAsFixed(1),
    'lowMilliliters': ml(20, hot ? 1.5 : 1),
    'highMilliliters': ml(15, hot ? 2 : 1),
  };
}
