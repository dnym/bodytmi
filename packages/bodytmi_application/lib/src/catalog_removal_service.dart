import 'package:bodytmi_core/bodytmi_core.dart';

import 'dart:convert';

import 'session_codec.dart';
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
  'deload',
];

/// Kinds stored as diet records (numbered revisions per id) rather than in
/// their own tables.
const _dietRecordKinds = {
  'daytype': 'day-type',
  'cycle': 'diet-cycle',
  'deload': 'deload',
};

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
/// reference counts without being listed here; workout slots, family
/// memberships and records naming a measure, which validation does not
/// tie to published identifiers, are checked explicitly.
///
/// With history (archived records only) deletion also takes what exists
/// because of the record: a measure's observations and series policies,
/// an exercise's implementations, the instances of an equipment or placed
/// at a gym; sessions and runs at a gym lose the gym (their workouts
/// stay). Separately made records that name it (workouts, families,
/// goals, plans, mappings, instances used in logged workouts) still
/// refuse.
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
    if (kind == 'measure') {
      bool names(Object? v) => switch (v) {
        {'measure': final m} when m == id => true,
        Map<Object?, Object?> m => m.values.any(names),
        List<Object?> l => l.any(names),
        _ => false,
      };
      for (final r in await repository.dietRecords())
        if (names(r.snapshot)) by.add('${r.kind} ${r.id}');
    }
    return by.toList()..sort();
  }

  /// Takes along what exists because of [id] (see the class comment) and
  /// returns how much of each.
  Future<Map<String, int>> _cascade(String kind, String id) async {
    final counts = <String, int>{};
    switch (kind) {
      case 'measure':
        counts['observations'] = (await repository.observationRecords(
          measureId: id,
        )).length;
        await repository.deleteMeasureHistory(id);
      case 'exercise':
        final owned = {
          for (final i in await repository.implementationRevisions())
            if (i.implementation.exerciseId == id) i.implementation.id,
        };
        for (final i in owned) {
          await repository.deleteCatalogRecord('implementation', i);
          await repository.deleteDietRecord(
            catalogArchiveKind('implementation'),
            i,
          );
        }
        counts['implementations'] = owned.length;
      case 'equipment' || 'gym':
        final latest = <String, EquipmentInstance>{};
        for (final r in await repository.equipmentInstanceRevisions()) {
          latest[r.instance.id] = r.instance;
        }
        final instances = {
          for (final i in latest.values)
            if (kind == 'equipment' ? i.equipmentId == id : i.gymId == id) i.id,
        };
        for (final i in instances) {
          await repository.deleteCatalogRecord('instance', i);
          await repository.deleteDietRecord(catalogArchiveKind('instance'), i);
        }
        counts['instances'] = instances.length;
        if (kind == 'gym') {
          var sessions = 0, runs = 0;
          for (final session in await repository.sessions()) {
            if (session.gymId != id) continue;
            final json = jsonObject(
              jsonDecode(jsonEncode(session.toJson())),
              'session',
            )..remove('gym');
            json['contentVersion'] = session.contentVersion + 1;
            await repository.updateSession(sessionFromJson(json));
            sessions++;
          }
          for (final run in await repository.programRuns()) {
            if (run.gymId != id) continue;
            await repository.saveProgramRun(run.withGym(null));
            runs++;
          }
          counts['sessions'] = sessions;
          counts['runs'] = runs;
        }
    }
    return counts;
  }

  Future<Map<String, int>> _delete(
    String kind,
    String id, {
    bool withHistory = false,
  }) async {
    await _exists(kind, id);
    final cascade = withHistory
        ? await _cascade(kind, id)
        : const <String, int>{};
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
    return cascade;
  }

  /// Whether [id] is archived and whether deleting it would succeed now,
  /// plain or with its history (with the reason when not, and what the
  /// history delete would take along). Writes nothing.
  Future<Map<String, Object?>> usage(String kind, String id) async {
    await _exists(_kind(kind), id);
    final archived = (await archivedIds(kind)).contains(id);
    Future<(String?, Map<String, int>)> trial(bool withHistory) async {
      Map<String, int> cascade = const {};
      try {
        await repository.transaction(() async {
          cascade = await _delete(kind, id, withHistory: withHistory);
          throw const _Rollback();
        });
      } on _Rollback {
        return (null, cascade);
      } on BodyTmiException catch (e) {
        return (e.message, const <String, int>{});
      }
    }

    final (reason, _) = await trial(false);
    final (historyReason, cascade) = reason == null
        ? (null, const <String, int>{})
        : await trial(true);
    return {
      'kind': kind,
      'id': id,
      'archived': archived,
      'canDelete': reason == null,
      'reason': ?reason,
      'canDeleteWithHistory': reason == null || historyReason == null,
      if (reason != null && historyReason != null)
        'historyReason': historyReason,
      if (reason != null && historyReason == null)
        'withHistory': {
          for (final e in cascade.entries)
            if (e.value > 0) e.key: e.value,
        },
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
  /// naming what uses it. [withHistory] (archived records only) also takes
  /// along what exists because of it (see the class comment).
  Future<Map<String, Object?>> delete(
    String kind,
    String id, {
    required bool confirm,
    bool withHistory = false,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting requires confirm:true.');
    await _exists(_kind(kind), id);
    if (withHistory && !(await archivedIds(kind)).contains(id))
      throw BodyTmiException(
        'conflict',
        'Archive $kind $id before deleting it with its history.',
      );
    final cascade = await _delete(kind, id, withHistory: withHistory);
    return {
      'kind': kind,
      'deleted': id,
      if (withHistory)
        'withHistory': {
          for (final e in cascade.entries)
            if (e.value > 0) e.key: e.value,
        },
    };
  });
}
