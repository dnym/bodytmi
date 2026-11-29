// Packages an OpenExerciseDB release as the shipped
// `bodytmi-exercise-dataset/1` file (gzip-compressed JSON), English text only.
//
// Usage: dart run tool/package_oedb.dart DB MANIFEST OUT.json.gz
//
// DB and MANIFEST are the release assets `openexercisedb.db` and
// `catalog_manifest.json` from
// https://github.com/rfivesix/OpenExerciseDB/releases (channel
// catalog-stable). The database must match the manifest's SHA-256. Only
// active exercises are kept; merged and retired IDs become aliases. Facts are
// copied as published; nothing is invented or corrected.
import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln('Usage: package_oedb.dart DB MANIFEST OUT.json.gz');
    exit(64);
  }
  final manifest =
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, Object?>;
  final digest = sha256.convert(File(args[0]).readAsBytesSync()).toString();
  if (digest != manifest['db_sha256']) {
    stderr.writeln('Database checksum $digest does not match the manifest.');
    exit(1);
  }
  final db = sqlite3.open(args[0], mode: OpenMode.readOnly);
  try {
    final meta = {
      for (final r in db.select('SELECT key, value FROM metadata'))
        r['key'] as String: r['value'] as String,
    };
    List<String> strings(Object? json) => json == null || json == ''
        ? const []
        : [for (final x in jsonDecode(json as String) as List) '$x'];

    final muscles = [
      for (final r in db.select('''
        SELECT m.id, m.level, m.group_id, m.parent_id, m.body_slugs, t.name
        FROM muscles m JOIN muscle_translations t
          ON t.muscle_id = m.id AND t.language_code = 'en'
        ORDER BY m.rowid'''))
        {
          'id': r['id'],
          'name': r['name'],
          'level': r['level'],
          'group': r['group_id'],
          'parent': ?r['parent_id'],
          if (strings(r['body_slugs']).isNotEmpty)
            'regions': strings(r['body_slugs']),
        },
    ];
    final equipment = [
      for (final r in db.select('''
        SELECT e.id, e.kind, t.name FROM equipment e
        JOIN equipment_translations t
          ON t.equipment_id = e.id AND t.language_code = 'en'
        ORDER BY e.rowid'''))
        {'id': r['id'], 'kind': r['kind'], 'name': r['name']},
    ];
    Map<String, List<String>> grouped(String sql) {
      final out = <String, List<String>>{};
      for (final r in db.select(sql)) {
        out.putIfAbsent(r['a'] as String, () => []).add(r['b'] as String);
      }
      return out;
    }

    final primary = grouped(
      "SELECT exercise_id a, muscle_id b FROM exercise_muscles "
      "WHERE role = 'primary' ORDER BY exercise_id, muscle_id",
    );
    final secondary = grouped(
      "SELECT exercise_id a, muscle_id b FROM exercise_muscles "
      "WHERE role = 'secondary' ORDER BY exercise_id, muscle_id",
    );
    final mainEquipment = grouped(
      "SELECT exercise_id a, equipment_id b FROM exercise_equipment "
      "WHERE kind = 'primary' ORDER BY exercise_id, equipment_id",
    );
    final setup = grouped(
      "SELECT exercise_id a, equipment_id b FROM exercise_equipment "
      "WHERE kind = 'setup' ORDER BY exercise_id, equipment_id",
    );
    final tags = grouped(
      'SELECT exercise_id a, tag b FROM exercise_tags ORDER BY exercise_id, tag',
    );
    final exercises = <Map<String, Object?>>[];
    for (final r in db.select('''
        SELECT e.*, t.name AS en_name, t.description, t.search_terms,
               t.status AS text_status, t.license AS text_license,
               t.license_author AS text_author
        FROM exercises e JOIN exercise_translations t
          ON t.exercise_id = e.id AND t.language_code = 'en'
        WHERE e.status = 'active' ORDER BY t.name COLLATE NOCASE''')) {
      final id = r['id'] as String;
      String? text(String key) {
        final v = r[key];
        return v is String && v.trim().isNotEmpty ? v : null;
      }

      exercises.add({
        'id': id,
        'slug': r['slug'],
        'name': (r['en_name'] as String).trim(),
        if (strings(r['search_terms']).isNotEmpty)
          'searchTerms': strings(r['search_terms']),
        'description': ?text('description'),
        'textStatus': r['text_status'] ?? 'upstream_unreviewed',
        'modality': ?text('modality'),
        'mechanic': ?text('mechanic'),
        'movementPattern': ?text('movement_pattern'),
        'laterality': ?text('laterality'),
        'difficulty': ?text('difficulty'),
        'trackingType': ?text('tracking_type'),
        'loadMode': ?text('load_mode'),
        'supportsAddedWeight': r['supports_added_weight'] == 1,
        'bodyRegion': ?text('body_region'),
        'primaryEquipment': ?text('primary_equipment'),
        if (mainEquipment[id] != null) 'equipment': mainEquipment[id],
        if (setup[id] != null) 'setup': setup[id],
        'primary': primary[id] ?? const <String>[],
        if (secondary[id] != null) 'secondary': secondary[id],
        if (tags[id] != null) 'tags': tags[id],
        'license': r['upstream_license'] ?? meta['license'],
        'licenseAuthor': ?text('upstream_license_author'),
        'textLicense': ?text('text_license'),
        'textLicenseAuthor': ?text('text_author'),
      });
    }
    final active = {for (final e in exercises) e['id']};
    final aliases = <String, String>{};
    for (final r in db.select(
      "SELECT id, merged_into FROM exercises WHERE status = 'merged' "
      'AND merged_into IS NOT NULL',
    )) {
      if (active.contains(r['merged_into'])) {
        aliases[r['id'] as String] = r['merged_into'] as String;
      }
    }
    for (final r in db.select('SELECT old_id, new_id FROM exercise_aliases')) {
      if (active.contains(r['new_id'])) {
        aliases[r['old_id'] as String] = r['new_id'] as String;
      }
    }
    final dataset = {
      'format': ExerciseDataset.format,
      'id': 'openexercisedb',
      'source': {
        'name': 'OpenExerciseDB',
        'url': meta['source_repo'] ?? manifest['source_repo'],
        'version': meta['version'] ?? manifest['version'],
        'commit': meta['source_commit'],
        'generated': meta['generated_at'],
        'license': 'CC-BY-SA-4.0',
        'attribution': meta['attribution_url'],
        'derivedFrom':
            'wger (https://wger.de), per-exercise authors and '
            'licences in each entry',
        'sha256': digest,
      },
      'muscles': muscles,
      'equipment': equipment,
      'exercises': exercises,
      'aliases': aliases,
    };
    // Validates before writing.
    final parsed = ExerciseDataset.fromJson(jsonDecode(jsonEncode(dataset)));
    File(
      args[2],
    ).writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode(dataset))));
    stdout.writeln(
      '${parsed.exercises.length} exercises, ${parsed.muscles.length} '
      'muscles, ${parsed.aliases.length} aliases -> ${args[2]}',
    );
  } finally {
    db.close();
  }
}
