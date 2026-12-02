import 'package:bodytmi_core/bodytmi_core.dart';

import 'training_repository.dart';

/// Catalog-like records that can be archived (hidden, history kept) or
/// deleted for good when nothing refers to them.
const removableCatalogKinds = [
  'gym',
  'equipment',
  'instance',
  'exercise',
  'implementation',
  'measure',
  'preset',
  'family',
  'graph',
  'link',
  'blueprint',
  'daytype',
  'cycle',
];

/// Kinds stored as diet records (numbered revisions per id) rather than in
/// their own tables.
const _dietRecordKinds = {'daytype': 'day-type', 'cycle': 'diet-cycle'};

/// Diet-record kind of the archive marker for a catalog [kind].
String catalogArchiveKind(String kind) => '$kind-archive';

(String, int) decodeCatalogArchive(Map<String, Object?> s) {
  checkKeys(s, {'id', 'archivedAt'});
  parseInstant(s['archivedAt'], 'archivedAt');
  return (identifier(s, 'id'), 1);
}

final class _Rollback implements Exception {
  const _Rollback();
}

/// Archive, unarchive, usage and deletion of catalog records. Deletion is
/// tried in a transaction and kept only when the whole profile still
/// validates (nothing else refers to the record), so every kind of
/// reference counts without being listed here; workout slots and family
/// memberships, which may name unpublished identifiers, are checked
/// explicitly.
final class CatalogRemovalService {
  const CatalogRemovalService(this.repository);
  final TrainingRepository repository;

  String _kind(String kind) => removableCatalogKinds.contains(kind)
      ? kind
      : invalid('Unknown catalog kind $kind.');

  Future<int> _count(String kind, String id) async {
    final diet = _dietRecordKinds[_kind(kind)];
    if (diet == null) return repository.catalogRevisionCount(kind, id);
    return (await repository.dietRecords(
      kind: diet,
    )).where((r) => r.id == id).length;
  }

  Future<void> _remove(String kind, String id) async {
    final diet = _dietRecordKinds[kind];
    if (diet == null) return repository.deleteCatalogRecord(kind, id);
    await repository.deleteDietRecord(diet, id);
  }

  Future<void> _exists(String kind, String id) async {
    if (await _count(kind, id) == 0)
      throw BodyTmiException('not_found', 'No $kind $id is published.');
  }

  Future<List<String>> archivedIds(String kind) async => [
    for (final r in await repository.dietRecords(
      kind: catalogArchiveKind(_kind(kind)),
    ))
      r.id,
  ];

  /// What still names [id] although validation alone would allow it.
  Future<List<String>> _namedBy(String kind, String id) async {
    final by = <String>{};
    if (kind == 'exercise' || kind == 'implementation' || kind == 'equipment')
      for (final r in await repository.revisions())
        for (final slot in r.definition.slots)
          if ((kind == 'exercise' && slot.exerciseId == id) ||
              (kind == 'implementation' && slot.implementation == id) ||
              (kind == 'equipment' && slot.equipmentId == id))
            by.add('workout ${r.definition.id}');
    if (kind == 'exercise') {
      for (final f in await repository.familyRevisions())
        if (f.family.exercises.contains(id)) by.add('family ${f.family.id}');
      for (final i in await repository.implementationRevisions())
        if (i.implementation.exerciseId == id)
          by.add('implementation ${i.implementation.id}');
    }
    return by.toList()..sort();
  }

  Future<void> _delete(String kind, String id) async {
    await _exists(kind, id);
    final by = await _namedBy(kind, id);
    if (by.isNotEmpty)
      throw BodyTmiException(
        'conflict',
        '${kind[0].toUpperCase()}${kind.substring(1)} $id is used by '
            '${by.join(', ')}; archive it instead.',
      );
    await _remove(kind, id);
    await repository.deleteDietRecord(catalogArchiveKind(kind), id);
    try {
      await StoredTrainingService(repository).exportArchive();
    } on BodyTmiException catch (e) {
      throw BodyTmiException(
        'conflict',
        '${kind[0].toUpperCase()}${kind.substring(1)} $id is still in use '
            '(${e.message}); archive it instead.',
      );
    }
  }

  /// Whether [id] is archived and whether deleting it would succeed now
  /// (with the reason when not). Writes nothing.
  Future<Map<String, Object?>> usage(String kind, String id) async {
    await _exists(_kind(kind), id);
    final archived = (await archivedIds(kind)).contains(id);
    String? reason;
    try {
      await repository.transaction(() async {
        await _delete(kind, id);
        throw const _Rollback();
      });
    } on _Rollback {
      // Deletion would succeed.
    } on BodyTmiException catch (e) {
      reason = e.message;
    }
    return {
      'kind': kind,
      'id': id,
      'archived': archived,
      'canDelete': reason == null,
      'reason': ?reason,
    };
  }

  Future<Map<String, Object?>> archive(String kind, String id, DateTime at) =>
      repository.transaction(() async {
        await _exists(_kind(kind), id);
        if (!(await archivedIds(kind)).contains(id))
          await repository.saveDietRecord(
            DietRecord(catalogArchiveKind(kind), id, 1, {
              'id': id,
              'archivedAt': formatInstant(at, at.timeZoneOffset.inMinutes),
            }),
          );
        return {'kind': kind, 'id': id, 'archived': true};
      });

  Future<Map<String, Object?>> unarchive(String kind, String id) =>
      repository.transaction(() async {
        await _exists(_kind(kind), id);
        await repository.deleteDietRecord(catalogArchiveKind(kind), id);
        return {'kind': kind, 'id': id, 'archived': false};
      });

  /// Deletes every revision of an unused record; a used one is a conflict
  /// naming what uses it.
  Future<Map<String, Object?>> delete(
    String kind,
    String id, {
    required bool confirm,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting requires confirm:true.');
    await _delete(_kind(kind), id);
    return {'kind': kind, 'deleted': id};
  });
}
