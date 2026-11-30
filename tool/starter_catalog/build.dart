// Writes the generated programme blueprints (and the few exercises the
// exercise library lacks) into data/starter-catalog.json and its app copy.
// Hand-written entries already in the file (equipment, the equipment
// blueprints and GZCLP) are kept as they are.
//
//   dart run tool/starter_catalog/build.dart
import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'basic_beginner.dart';
import 'bwf_recommended.dart';
import 'couch_to_5k.dart';
import 'dsl.dart';
import 'five_three_one.dart';
import 'nsuns.dart';
import 'minimalist.dart';
import 'phat.dart';
import 'phul.dart';
import 'starting_to_stretch.dart';
import 'tabata.dart';

const _path = 'data/starter-catalog.json';
const _appCopy = 'app/assets/starter-catalog.json';

final List<Json> _blueprints = [
  basicBeginner(),
  couchTo5k(),
  startingToStretch(),
  tabata(),
  phul(),
  minimalist(),
  phat(),
  bwfRecommended(),
  fiveThreeOne(),
  nsuns(),
];

final List<Json> _exercises = [
  ...stretchExercises,
  ...minimalistExercises,
  ...phatExercises,
];

void main() {
  final catalog = jsonDecode(File(_path).readAsStringSync()) as Json;
  final generated = {for (final b in _blueprints) b['id']};
  for (final b in _blueprints) Blueprint.fromJson(b);
  catalog['source'] = {
    ...catalog['source']! as Json,
    'version': '3',
    'notes':
        'Basic gym equipment with Swedish labels, equipment blueprints for a '
        'plate-loaded barbell and a selectorized weight stack, and programme '
        'blueprints transcribed from their authors\' published descriptions '
        '(each blueprint cites its source). Exercises come from the exercise '
        'library (OpenExerciseDB), copied into your exercises when a '
        'blueprint is filled in; the few movements the library lacks are '
        'included here. Free weights and stations are marked '
        'interchangeable; machines are not, because one machine\'s numbers '
        'do not carry over to another.',
  };
  catalog['exercises'] = _exercises;
  catalog['blueprints'] = [
    for (final b in catalog['blueprints']! as List<Object?>)
      if (!generated.contains((b! as Json)['id'])) b,
    ..._blueprints,
  ];
  // Keep a stable key order: format, source, exercises, equipment,
  // blueprints.
  final ordered = {
    'format': catalog['format'],
    'source': catalog['source'],
    'exercises': catalog['exercises'],
    'equipment': catalog['equipment'],
    'blueprints': catalog['blueprints'],
  };
  CatalogImportDocument.fromJson(ordered);
  final text = '${const JsonEncoder.withIndent('  ').convert(ordered)}\n';
  File(_path).writeAsStringSync(text);
  File(_appCopy).writeAsStringSync(text);
  stdout.writeln('Wrote $_path and $_appCopy.');
}
