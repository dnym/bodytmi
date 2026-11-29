import 'errors.dart';

/// Policy bodytmi-nutrition-label/1: reads the nutrition table of an EU
/// food label from OCR text into a draft base food, and checks the
/// numbers against each other. Nothing is guessed: a nutrient the text
/// does not show is left out, and every value is meant to be reviewed
/// against the label before saving.
///
/// * Input is OCR lines, optionally with boxes (left, top, right, bottom).
///   With boxes, lines whose vertical centres line up are joined left to
///   right into one table row, so a label column and a value column read
///   by OCR as separate blocks come back together.
/// * Rows are recognised by nutrient names in Swedish, English, Norwegian,
///   Danish, Finnish and German (multi-language labels match any). "Of
///   which" rows are told apart by their own names; unsaturated fatty
///   acids are not saturated fat.
/// * The first number of a row is taken: on EU labels the per-100 g (or
///   100 ml) column comes first. A `<` or `>` before it is kept as a value
///   type. Decimal commas and points are both read.
/// * Energy takes the kJ and kcal values of its row (or of a following row
///   with only a kcal value), as `1550 kJ / 370 kcal` or `(kJ/kcal)
///   1550/370`.
/// * Checks: kJ ≈ 4.184 × kcal (within 3 %, at least 5 kJ); energy from
///   the macronutrients with the EU factors (fat 9, carbohydrate 4, protein
///   4, fibre 2 kcal/g) within 15 % or 15 kcal; saturated fat ≤ fat; sugars
///   ≤ carbohydrate; fat + carbohydrate + protein + fibre + salt ≤ 101 g
///   per 100 g. A mismatch points at a misread digit (or at alcohol or
///   polyols, which labels may not list); it is reported, never corrected.
const nutritionLabelPolicy = 'bodytmi-nutrition-label/2';

typedef OcrLine = ({String text, List<double>? box});

/// One nutrient value as read: [explicit] when a unit was printed beside
/// it, and [alt] the value without a trailing 9 when there was none (OCR
/// often reads "12g" as "129").
typedef _Value = ({
  String value,
  String unit,
  String? type,
  bool explicit,
  String? alt,
});

/// Reads OCR lines (each `{text, box?: [left, top, right, bottom]}`).
Map<String, Object?> readNutritionLabel(List<OcrLine> lines) {
  if (lines.length > 2000) invalid('At most 2000 OCR lines.');
  final rows = _rows(lines);
  final found = <String, _Value>{};
  final evidence = <String, String>{};
  String? kj, kcal;
  String? basis;
  var energyRead = false;

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final lower = row.toLowerCase();
    basis ??= _basis(lower);
    final id = _nutrientOf(lower);
    if (id == null || found.containsKey(id) || (id == 'energy' && energyRead))
      continue;
    if (id == 'energy') {
      final e = _energy(row);
      if (e.kj == null && e.kcal == null) continue;
      energyRead = true;
      kj = e.kj;
      kcal = e.kcal;
      if (kcal == null && i + 1 < rows.length) {
        final next = _energy(rows[i + 1]);
        if (_nutrientOf(rows[i + 1].toLowerCase()) == null) kcal = next.kcal;
      }
      if (kj != null || kcal != null) evidence['energy'] = row;
      continue;
    }
    final v = _firstValue(row, _keywordEnd(lower, id));
    if (v == null) continue;
    found[id] = v;
    evidence[id] = row;
  }

  final misreads = _resolveMisreads(found, kj, kcal, basis);

  final nutrients = <String, Object?>{};
  final types = <String, Object?>{};
  if (kcal != null) {
    nutrients['energy'] = {'value': kcal, 'unit': 'kcal'};
  } else if (kj != null) {
    nutrients['energy'] = {'value': kj, 'unit': 'kJ'};
  }
  for (final id in _order.skip(1)) {
    final v = found[id];
    if (v == null) continue;
    nutrients[id] = {'value': v.value, 'unit': v.unit};
    if (v.type != null) types[id] = v.type;
  }
  final checks = [...misreads, ..._checks(kj, kcal, found)];
  return {
    'policy': nutritionLabelPolicy,
    'basis': basis,
    'nutrients': nutrients,
    'valueTypes': types,
    'energy': {'kJ': kj, 'kcal': kcal},
    'missing': [
      for (final id in _order)
        if (!nutrients.containsKey(id)) id,
    ],
    'checks': checks,
    'evidence': evidence,
    'rows': rows,
  };
}

/// Reads `{lines: [{text, box?}]}` or `{text}` request fields.
List<OcrLine> ocrLinesFromJson(Object? lines, Object? text) {
  if ((lines == null) == (text == null)) invalid('Give lines or text.');
  if (text != null) {
    if (text is! String || text.length > 100000)
      invalid('text is a string of at most 100000 characters.');
    return [for (final t in text.split('\n')) (text: t, box: null)];
  }
  if (lines is! List) invalid('lines is a list.');
  return [
    for (final l in lines)
      () {
        final j = jsonObject(l, 'OCR line');
        checkKeys(j, {'text', 'box'});
        final t = requiredString(j, 'text');
        final b = j['box'];
        List<double>? box;
        if (b != null) {
          if (b is! List || b.length != 4 || b.any((v) => v is! num))
            invalid('box is [left, top, right, bottom].');
          box = [for (final v in b) (v as num).toDouble()];
          if (box[2] < box[0] || box[3] < box[1])
            invalid('box is [left, top, right, bottom].');
        }
        return (text: t, box: box);
      }(),
  ];
}

const _order = [
  'energy',
  'fat',
  'saturated-fat',
  'carbohydrate',
  'sugars',
  'fibre',
  'protein',
  'salt',
];

/// Name fragments per nutrient, lower case, most specific first.
const _names = <String, List<String>>{
  'saturated-fat': [
    'mättat',
    'mättade',
    'saturate',
    'mettet',
    'mættede',
    'mættet',
    'tyydytty',
    'gesättigt',
  ],
  'sugars': ['socker', 'sugar', 'sukker', 'sokeri', 'zucker'],
  'energy': ['energi', 'energy', 'energia', 'energie', 'brennwert'],
  'fat': ['fett', 'fat', 'rasva', 'fedt'],
  'carbohydrate': [
    'kolhydrat',
    'carbohydrate',
    'karbohydrat',
    'kulhydrat',
    'hiilihydraat',
    'kohlenhydrat',
  ],
  'fibre': ['fiber', 'fibre', 'kuitu', 'ballaststoff'],
  'protein': ['protein', 'eiweiß', 'eiweiss'],
  'salt': ['salt', 'suola', 'salz'],
};

/// Unsaturated fatty acids (mono/poly), polyols and the like: not one of
/// the nutrients read here even though their names contain one.
const _skip = [
  'omättat',
  'omättade',
  'unsaturat',
  'umettet',
  'umættede',
  'tyydyttymät',
  'ungesättigt',
  'polyol',
  'stärkelse',
  'starch',
];

String? _nutrientOf(String lower) {
  if (_skip.any(lower.contains)) return null;
  for (final MapEntry(key: id, value: names) in _names.entries) {
    if (names.any(lower.contains)) return id;
  }
  return null;
}

/// Where the nutrient's name ends in the row, so numbers in the name
/// ("omega-3") are not read as its value.
int _keywordEnd(String lower, String id) {
  var end = 0;
  for (final n in _names[id]!) {
    final i = lower.indexOf(n);
    if (i >= 0 && i + n.length > end) end = i + n.length;
  }
  return end;
}

String? _basis(String lower) {
  final compact = lower.replaceAll(' ', '');
  if (compact.contains('100ml')) return '100ml';
  if (compact.contains('100g')) return '100g';
  return null;
}

final _number = RegExp(
  r'([<>≤≥])?\s*(\d+(?:[.,]\d+)?)\s*(mg|µg|ug|g|kj|kcal)?',
);

_Value? _firstValue(String row, int from) {
  final text = _fixDigits(row.substring(from)).toLowerCase();
  for (final m in _number.allMatches(text)) {
    final unit = m[3];
    if (unit == 'kj' || unit == 'kcal') continue;
    var value = m[2]!.replaceAll(',', '.');
    var outUnit = 'g';
    if (unit == 'mg') {
      outUnit = 'mg';
    } else if (unit == 'µg' || unit == 'ug') {
      outUnit = 'mcg';
    }
    final digits = m[2]!;
    final alt =
        unit == null &&
            digits.endsWith('9') &&
            RegExp(r'\d').hasMatch(digits.substring(0, digits.length - 1)) &&
            !RegExp(r'[.,]$').hasMatch(digits.substring(0, digits.length - 1))
        ? _plain(digits.substring(0, digits.length - 1))
        : null;
    value = _plain(value);
    final mod = m[1];
    return (
      explicit: unit != null,
      alt: alt,
      value: value,
      unit: outUnit,
      type: mod == null
          ? null
          : mod == '≤'
          ? '<'
          : mod == '≥'
          ? '>'
          : mod,
    );
  }
  return null;
}

final _energyUnit = RegExp(
  r'(\d{1,3}(?:[  ]\d{3})+|\d+(?:[.,]\d+)?)\s*(kj|kcal)',
);
final _unitFirst = RegExp(r'(kj|kcal)\s*[:=]?\s*(\d+(?:[.,]\d+)?)');
final _pair = RegExp(r'(\d+(?:[.,]\d+)?)\s*/\s*(\d+(?:[.,]\d+)?)');

({String? kj, String? kcal}) _energy(String row) {
  final text = _fixDigits(row).toLowerCase();
  String clean(String v) => _plain(v.replaceAll(RegExp(r'[  ]'), ''));
  // Several readings of the row; the one whose kJ/kcal ratio fits wins,
  // so "kJ 1550 kcal 370" is not read as 1550 kcal.
  final readings = <({String? kj, String? kcal})>[];
  String? kj, kcal;
  for (final m in _energyUnit.allMatches(text)) {
    if (m[2] == 'kj') {
      kj ??= clean(m[1]!);
    } else {
      kcal ??= clean(m[1]!);
    }
  }
  readings.add((kj: kj, kcal: kcal));
  kj = kcal = null;
  for (final m in _unitFirst.allMatches(text)) {
    if (m[1] == 'kj') {
      kj ??= clean(m[2]!);
    } else {
      kcal ??= clean(m[2]!);
    }
  }
  readings.add((kj: kj, kcal: kcal));
  // "Energi (kJ/kcal) 1550/370": the order of the units names the pair.
  final pair = _pair.firstMatch(text);
  final kjAt = text.indexOf('kj'), kcalAt = text.indexOf('kcal');
  if (pair != null && kjAt >= 0 && kcalAt >= 0) {
    final (a, b) = (clean(pair[1]!), clean(pair[2]!));
    readings.add(kjAt < kcalAt ? (kj: a, kcal: b) : (kj: b, kcal: a));
  }
  bool fits(({String? kj, String? kcal}) r) {
    if (r.kj == null || r.kcal == null) return false;
    final ratio = double.parse(r.kj!) / double.parse(r.kcal!);
    return ratio > 3.9 && ratio < 4.5;
  }

  return readings.where(fits).firstOrNull ??
      readings.where((r) => r.kj != null || r.kcal != null).firstOrNull ??
      (kj: null, kcal: null);
}

/// Common OCR confusions inside numbers: O for 0, l or I for 1.
String _fixDigits(String s) => s
    .replaceAllMapped(RegExp(r'(?<=[\d.,])[Oo](?=[\d\s,.]|g\b|$)'), (_) => '0')
    .replaceAllMapped(RegExp(r'(?<=^|\s)[Oo](?=[.,]\d)'), (_) => '0')
    .replaceAllMapped(RegExp(r'(?<=[.,])[lI](?=[\d\s]|g\b|$)'), (_) => '1');

/// A canonical decimal string ("07.50" → "7.5").
String _plain(String v) {
  var s = v.replaceAll(',', '.');
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  s = s.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return s.isEmpty ? '0' : s;
}

double? _g(Map<String, _Value> found, String id) {
  final v = found[id];
  if (v == null) return null;
  final x = double.parse(v.value);
  return switch (v.unit) {
    'mg' => x / 1000,
    'mcg' => x / 1000000,
    _ => x,
  };
}

/// Values that may be a "g" read as "9": only on labels that print units
/// beside their values (at least two others did), and only a unitless
/// value ending in 9. The shorter value is used when the read one is
/// impossible (over 100 g per 100) or when it alone makes the energy
/// check pass; every suspect is reported either way.
List<Map<String, Object?>> _resolveMisreads(
  Map<String, _Value> found,
  String? kj,
  String? kcal,
  String? basis,
) {
  final out = <Map<String, Object?>>[];
  String name(String id) => id.replaceAll('-', ' ');
  for (final id in [...found.keys]) {
    final v = found[id]!;
    if (v.alt == null || v.unit != 'g') continue;
    final others = found.entries.where((e) => e.key != id && e.value.explicit);
    if (others.length < 2) continue;
    final read = double.parse(v.value);
    var use = false;
    var why = '';
    if (basis != null && read > 100) {
      use = true;
      why = 'over 100 g per 100';
    } else {
      bool energyOk(Map<String, _Value> values) => _checks(kj, kcal, values)
          .where((c) => c['check'] == 'energy-macros')
          .any((c) => c['status'] == 'ok');
      final corrected = {...found, id: _with(v, v.alt!)};
      final hasEnergyCheck = _checks(
        kj,
        kcal,
        found,
      ).any((c) => c['check'] == 'energy-macros');
      if (hasEnergyCheck && !energyOk(found) && energyOk(corrected)) {
        use = true;
        why = 'only then do the macronutrients match the energy';
      }
    }
    if (use) {
      found[id] = _with(v, v.alt!);
      out.add({
        'check': 'unit-misread',
        'status': 'corrected',
        'nutrient': id,
        'detail':
            '${name(id)} read as ${v.value} without a unit; used ${v.alt} g '
            '($why). OCR often reads "g" as "9": check against the label.',
      });
    } else {
      out.add({
        'check': 'unit-misread',
        'status': 'review',
        'nutrient': id,
        'detail':
            '${name(id)} read as ${v.value} without a unit; if the label '
            'says ${v.alt} g, correct it. OCR often reads "g" as "9".',
      });
    }
  }
  return out;
}

_Value _with(_Value v, String value) =>
    (value: value, unit: v.unit, type: v.type, explicit: false, alt: null);

List<Map<String, Object?>> _checks(
  String? kj,
  String? kcal,
  Map<String, _Value> found,
) {
  String r(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  final checks = <Map<String, Object?>>[];
  final kjV = kj == null ? null : double.parse(kj);
  final kcalV = kcal == null ? null : double.parse(kcal);
  if (kjV != null && kcalV != null) {
    final expected = kcalV * 4.184;
    final ok = (kjV - expected).abs() <= (0.03 * kjV > 5 ? 0.03 * kjV : 5);
    checks.add({
      'check': 'energy-units',
      'status': ok ? 'ok' : 'mismatch',
      'detail': '${r(kjV)} kJ vs ${r(kcalV)} kcal × 4.184 = ${r(expected)} kJ',
    });
  }
  final energy = kcalV ?? (kjV == null ? null : kjV / 4.184);
  final fat = _g(found, 'fat');
  final carb = _g(found, 'carbohydrate');
  final protein = _g(found, 'protein');
  final fibre = _g(found, 'fibre');
  if (energy != null && fat != null && carb != null && protein != null) {
    final computed = 9 * fat + 4 * carb + 4 * protein + 2 * (fibre ?? 0);
    final diff = (computed - energy).abs();
    final ok = diff <= 15 || diff <= 0.15 * energy;
    checks.add({
      'check': 'energy-macros',
      'status': ok ? 'ok' : 'mismatch',
      'detail':
          '9 × fat + 4 × carbohydrate + 4 × protein'
          '${fibre == null ? '' : ' + 2 × fibre'} = ${r(computed)} kcal; '
          'the label says ${r(energy)} kcal',
    });
  }
  void part(String id, String of, String name, String ofName) {
    final a = _g(found, id), b = _g(found, of);
    if (a == null || b == null) return;
    checks.add({
      'check': '$id-within-$of',
      'status': a <= b ? 'ok' : 'mismatch',
      'detail': '$name ${r(a)} g, $ofName ${r(b)} g',
    });
  }

  part('saturated-fat', 'fat', 'saturated fat', 'fat');
  part('sugars', 'carbohydrate', 'sugars', 'carbohydrate');
  final parts = [fat, carb, protein, fibre, _g(found, 'salt')];
  if (parts.whereType<double>().length >= 3) {
    final total = parts.whereType<double>().fold<double>(0, (a, b) => a + b);
    checks.add({
      'check': 'total-mass',
      'status': total <= 101 ? 'ok' : 'mismatch',
      'detail': 'listed nutrients add up to ${r(total)} g per 100',
    });
  }
  return checks;
}

/// Table rows: with boxes, lines sharing a vertical band are joined left
/// to right; without boxes, lines are rows as given.
List<String> _rows(List<OcrLine> lines) {
  final boxed = lines.where((l) => l.box != null).toList();
  if (boxed.length != lines.length || boxed.isEmpty) {
    return [
      for (final l in lines)
        if (l.text.trim().isNotEmpty) l.text.trim(),
    ];
  }
  double mid(OcrLine l) => (l.box![1] + l.box![3]) / 2;
  double height(OcrLine l) => l.box![3] - l.box![1];
  final sorted = [...boxed]..sort((a, b) => mid(a).compareTo(mid(b)));
  final rows = <List<OcrLine>>[];
  for (final l in sorted) {
    final row = rows.lastOrNull;
    if (row != null) {
      final rowMid = row.map(mid).reduce((a, b) => a + b) / row.length;
      final rowHeight = row.map(height).reduce((a, b) => a > b ? a : b);
      final h = height(l) < rowHeight ? height(l) : rowHeight;
      if ((mid(l) - rowMid).abs() <= h * 0.5) {
        row.add(l);
        continue;
      }
    }
    rows.add([l]);
  }
  return [
    for (final row in rows)
      ([...row]..sort((a, b) => a.box![0].compareTo(b.box![0])))
          .map((l) => l.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' '),
  ];
}
