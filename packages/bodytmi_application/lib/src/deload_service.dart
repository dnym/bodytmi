import 'package:bodytmi_core/bodytmi_core.dart';

import 'canonical_json.dart';
import 'training_repository.dart';

const deloadKind = 'deload';

(String, int) decodeDeload(Map<String, Object?> s) =>
    (DeloadRule.fromJson(s).id, 1);

/// Named deloads, each saved once and never changed: exercises name one by
/// id, so a different deload is a new record.
final class DeloadService {
  const DeloadService(this.repository);
  final TrainingRepository repository;

  Future<List<DeloadRule>> deloads() async => [
    for (final r in await repository.dietRecords(kind: deloadKind))
      DeloadRule.fromJson(r.snapshot),
  ]..sort((a, b) => a.id.compareTo(b.id));

  Future<DeloadRule> deload(String id) async =>
      (await deloads()).where((d) => d.id == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'No deload $id.'));

  /// Saves a new deload. Saving the same one again returns it; another
  /// under a taken id conflicts.
  Future<DeloadRule> save(DeloadRule deload) =>
      repository.transaction(() async {
        final before = (await deloads())
            .where((d) => d.id == deload.id)
            .firstOrNull;
        if (before != null) {
          if (canonicalJson(before.toJson()) != canonicalJson(deload.toJson()))
            throw BodyTmiException(
              'conflict',
              'Deload ${deload.id} exists and is never changed; save '
                  'another one.',
            );
          return before;
        }
        await repository.saveDietRecord(
          DietRecord(deloadKind, deload.id, 1, deload.toJson()),
        );
        return deload;
      });
}
