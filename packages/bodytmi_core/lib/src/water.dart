import 'errors.dart';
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
