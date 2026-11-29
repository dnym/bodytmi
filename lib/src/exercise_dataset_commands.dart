import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

/// Exercise reference dataset commands. `dataset` names a packaged
/// `bodytmi-exercise-dataset/1` file (optionally gzip-compressed), read
/// only; `exercise adopt` copies one exercise into a profile catalog.
const exerciseDatasetCommandNames = [
  'exercise dataset-info',
  'exercise dataset-search',
  'exercise dataset-show',
  'exercise adopt',
];

const _maxBytes = 64 * 1024 * 1024;
final _cache = <String, (DateTime, int, ExerciseDataset)>{};

/// Reads a dataset file; parsed once per file version in this process.
Future<ExerciseDataset> readExerciseDataset(String path) async {
  final file = File(path);
  final stat = await file.stat();
  if (stat.type == FileSystemEntityType.notFound)
    throw BodyTmiException('not_found', 'Exercise dataset not found: $path.');
  final cached = _cache[path];
  if (cached != null && cached.$1 == stat.modified && cached.$2 == stat.size)
    return cached.$3;
  if (stat.size > _maxBytes)
    invalid('Exercise dataset exceeds the 64 MiB resource limit.');
  List<int> bytes = await file.readAsBytes();
  if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    bytes = gzip.decode(bytes);
    if (bytes.length > 4 * _maxBytes)
      invalid('Exercise dataset exceeds the resource limit.');
  }
  final dataset = ExerciseDataset.fromJson(jsonDecode(utf8.decode(bytes)));
  _cache[path] = (stat.modified, stat.size, dataset);
  return dataset;
}

/// A list entry: name, main equipment, primary muscle groups.
Map<String, Object?> _summary(ExerciseDataset d, DatasetExercise e) => {
  'id': e.id,
  'name': e.name,
  'primaryEquipment': ?e.primaryEquipment,
  'groups': {for (final m in e.primary) d.groupOf(m)}.toList(),
};

Future<Map<String, Object?>> executeExerciseDataset(
  String command,
  Map<String, Object?> request,
) async {
  final pure = command != 'exercise adopt';
  final fields = switch (command) {
    'exercise dataset-info' => {'dataset'},
    'exercise dataset-search' => {
      'dataset',
      'query',
      'group',
      'equipment',
      'limit',
    },
    'exercise dataset-show' => {'dataset', 'id'},
    'exercise adopt' => {'dataset', 'id', 'exerciseId'},
    _ => invalid('Unknown exercise dataset command.'),
  };
  checkKeys(request, {'schemaVersion', if (!pure) 'database', ...fields});
  Map<String, Object?> ok(Object? data) => {'schemaVersion': 1, 'data': data};
  final dataset = await readExerciseDataset(requiredString(request, 'dataset'));
  switch (command) {
    case 'exercise dataset-info':
      return ok(dataset.describe());
    case 'exercise dataset-search':
      final limit = request['limit'] ?? 50;
      if (limit is! int || limit < 1 || limit > 1000)
        invalid('limit is 1 to 1000.');
      final group = request['group'] as String?;
      if (group != null && dataset.muscles[group]?.level != 'group')
        invalid('group names a muscle group of the dataset.');
      final hits = dataset.search(
        (request['query'] as String?) ?? '',
        group: group,
        equipmentId: request['equipment'] as String?,
        limit: limit,
      );
      return ok({
        'dataset': dataset.id,
        'version': dataset.version,
        'results': [
          for (final h in hits)
            {..._summary(dataset, h.exercise), 'match': h.match},
        ],
      });
    case 'exercise dataset-show':
      final id = requiredString(request, 'id');
      final e =
          dataset.exercise(id) ??
          (throw BodyTmiException('not_found', 'No exercise $id.'));
      String name(String muscle) => dataset.muscles[muscle]?.name ?? muscle;
      return ok({
        ...e.toJson(),
        if (e.id != id) 'mergedFrom': id,
        'primaryNames': [for (final m in e.primary) name(m)],
        'secondaryNames': [for (final m in e.secondary) name(m)],
        'groups': {for (final m in e.primary) dataset.groupOf(m)}.toList(),
        'equipmentNames': [
          for (final q in [...e.equipment, ...e.setup])
            dataset.equipment[q]?.name ?? q,
        ],
        'aiWritten': e.aiWritten,
        'dataset': {
          'id': dataset.id,
          'name': dataset.source['name'],
          'version': dataset.version,
          'license': dataset.source['license'],
          'url': dataset.source['url'],
        },
      });
  }
  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final result = await CatalogService(store).adoptFromDataset(
      dataset,
      requiredString(request, 'id'),
      exerciseId: request['exerciseId'] == null
          ? null
          : identifier(request, 'exerciseId'),
    );
    final e = dataset.exercise(requiredString(request, 'id'))!;
    return ok({
      'published': result.published,
      ...result.revision.toJson(),
      // A slot implementation for it: the main equipment.
      'implementation': e.primaryEquipment ?? 'standard',
    });
  } finally {
    await store.close();
  }
}
