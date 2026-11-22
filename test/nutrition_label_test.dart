import 'dart:convert';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'cli_test.dart';
import 'support.dart';

Map<String, Object?> _read(String text) =>
    readNutritionLabel(ocrLinesFromJson(null, text));

Object? _n(Map<String, Object?> r, String id) =>
    ((r['nutrients']! as Map)[id] as Map?)?['value'];

Map<String, Object?> _statuses(Map<String, Object?> r) => {
  for (final c in (r['checks']! as List).cast<Map<String, Object?>>())
    '${c['check']}': c['status'],
};

void nutritionLabelTests() {
  test('nutrition label: Swedish table, value types, checks', () {
    final r = _read(
      'Näringsvärde per 100 g\n'
      'Energi 1550 kJ / 370 kcal\n'
      'Fett 7,0 g\n'
      'varav mättat fett 1,2 g\n'
      'varav enkelomättat fett 3,1 g\n'
      'Kolhydrat 59 g\n'
      'varav sockerarter 1,0 g\n'
      'Fiber 10 g\n'
      'Protein 13 g\n'
      'Salt <0,01 g',
    );
    equal(r['basis'], '100g');
    jsonEqual(r['nutrients'], {
      'energy': {'value': '370', 'unit': 'kcal'},
      'fat': {'value': '7', 'unit': 'g'},
      'saturated-fat': {'value': '1.2', 'unit': 'g'},
      'carbohydrate': {'value': '59', 'unit': 'g'},
      'sugars': {'value': '1', 'unit': 'g'},
      'fibre': {'value': '10', 'unit': 'g'},
      'protein': {'value': '13', 'unit': 'g'},
      'salt': {'value': '0.01', 'unit': 'g'},
    });
    jsonEqual(r['valueTypes'], {'salt': '<'});
    jsonEqual(r['missing'], []);
    check(
      _statuses(r).values.every((s) => s == 'ok'),
      'all checks ok: ${r['checks']}',
    );
  });

  test('nutrition label: English, Nordic multi-language, two columns', () {
    final en = _read(
      'Nutrition per 100ml\n'
      'Energy kJ/kcal 180/43\n'
      'Fat 1.5g\n'
      'of which saturates 1.0g\n'
      'Carbohydrate 4.8g\n'
      'of which sugars 4.8g\n'
      'Protein 3.4g\n'
      'Salt 0.1g',
    );
    equal(en['basis'], '100ml');
    jsonEqual((en['energy']! as Map), {'kJ': '180', 'kcal': '43'});
    equal(_n(en, 'saturated-fat'), '1');
    jsonEqual(en['missing'], ['fibre']);

    // Per 100 g first, per portion second; Swedish/Finnish names.
    final nordic = _read(
      'Ravintosisältö/Näringsvärde 100 g 40 g\n'
      'Energia/Energi 1550 kJ 620 kJ\n'
      '370 kcal 148 kcal\n'
      'Rasva/Fett 7,0 g 2,8 g\n'
      'josta tyydyttyneitä/varav mättat 1,2 g 0,5 g\n'
      'Hiilihydraatit/Kolhydrater 59 g 24 g\n'
      'Proteiini/Protein 13 g 5,2 g',
    );
    jsonEqual(nordic['energy'], {'kJ': '1550', 'kcal': '370'});
    equal(_n(nordic, 'fat'), '7');
    equal(_n(nordic, 'saturated-fat'), '1.2');
    equal(_n(nordic, 'protein'), '13');

    // Units after the numbers, kJ first: not 1550 kcal.
    jsonEqual(_read('Energi kJ 1550 kcal 370')['energy'], {
      'kJ': '1550',
      'kcal': '370',
    });
    jsonEqual(_read('Energi 1 550 kJ/370 kcal')['energy'], {
      'kJ': '1550',
      'kcal': '370',
    });
  });

  test('nutrition label: OCR columns are joined by their boxes', () {
    // OCR reads the name column and the value column as separate blocks.
    final lines = <Map<String, Object?>>[];
    final rows = [
      ('Energi', '1550 kJ/370 kcal'),
      ('Fett', '7,0 g'),
      ('varav mättat fett', '1,2 g'),
      ('Kolhydrat', '59 g'),
      ('Protein', '13 g'),
      ('Salt', '0,01 g'),
    ];
    for (final (i, (name, _)) in rows.indexed) {
      lines.add({
        'text': name,
        'box': [10, 100 + i * 30, 120, 118 + i * 30],
      });
    }
    for (final (i, (_, value)) in rows.indexed) {
      lines.add({
        'text': value,
        'box': [300, 102 + i * 30, 420, 119 + i * 30],
      });
    }
    final r = readNutritionLabel(ocrLinesFromJson(lines, null));
    jsonEqual((r['rows']! as List).take(2).toList(), [
      'Energi 1550 kJ/370 kcal',
      'Fett 7,0 g',
    ]);
    equal(_n(r, 'carbohydrate'), '59');
    equal(_n(r, 'salt'), '0.01');
  });

  test('nutrition label: misreads are fixed or flagged, never hidden', () {
    // O for 0 is read as zero.
    equal(_n(_read('Fett 7,O g'), 'fat'), '7');
    // A lost decimal comma (7,0 → 70) breaks the energy sum.
    final lost = _read(
      'Energi 1550 kJ/370 kcal\nFett 70 g\nKolhydrat 59 g\nProtein 13 g',
    );
    equal(_statuses(lost)['energy-macros'], 'mismatch');
    equal(_statuses(lost)['total-mass'], 'mismatch');
    // kJ and kcal that disagree, and a part larger than its whole.
    final bad = _read(
      'Energi 1550 kJ/570 kcal\nFett 7 g\nvarav mättat fett 12 g',
    );
    equal(_statuses(bad)['energy-units'], 'mismatch');
    equal(_statuses(bad)['saturated-fat-within-fat'], 'mismatch');
    // Nothing found: nothing invented.
    final none = _read('Ingredienser: vetemjöl, vatten, salt.');
    jsonEqual(none['nutrients'], {});
  });

  test('CLI food label-read', () async {
    final r = await invoke(
      ['food', 'label-read'],
      jsonEncode({
        'schemaVersion': 1,
        'text': 'Energi 1550 kJ/370 kcal\nProtein 13 g',
      }),
    );
    check(r.code == 0, r.error);
    final data = jsonDecode(r.output)['data'] as Map;
    equal(data['policy'], 'bodytmi-nutrition-label/1');
    final both = await invoke([
      'food',
      'label-read',
    ], jsonEncode({'schemaVersion': 1, 'text': 'x', 'lines': <Object?>[]}));
    equal(both.code, 2);
  });
}
