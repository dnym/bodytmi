import 'package:bodytmi_core/bodytmi_core.dart';
import 'observation_import_service.dart';
import 'observation_service.dart';
import 'training_repository.dart';

/// Saved CSV mappings live as generic records of this kind.
const csvMappingKind = 'csv-mapping';

/// Decodes a saved mapping snapshot to its (id, number).
(String, int) decodeCsvMapping(Map<String, Object?> snapshot) {
  final m = CsvMapping.fromJson(snapshot);
  if (m.id == null || snapshot['version'] == null)
    invalid('A saved CSV mapping has an id and a version.');
  return (m.id!, 1);
}

/// Policy bodytmi-csv-import/1: a CSV file and a mapping become an
/// observation import (bodytmi-observation-import/1), previewed and
/// applied with its new/unchanged/changed/conflict plan.
final class CsvImportService {
  const CsvImportService(this.repository);
  final TrainingRepository repository;

  Future<CsvConversion> _convert(String csv, CsvMapping mapping) async =>
      mapping.convert(csv, {
        for (final m in await ObservationService(repository).measures())
          m.id: m,
      });

  Future<Map<String, Object?>> preview(String csv, CsvMapping mapping) =>
      repository.transaction(() async {
        final c = await _convert(csv, mapping);
        final document = c.document;
        return {
          ...c.report(),
          'import': document == null
              ? null
              : await ObservationImportService(
                  repository,
                ).preview(ObservationImportDocument.fromJson(document)),
        };
      });

  /// Imports every ok row in one transaction. Rows with errors block the
  /// import unless [skipInvalidRows].
  Future<Map<String, Object?>> apply(
    String csv,
    CsvMapping mapping, {
    required bool confirm,
    required String onChanged,
    required bool skipInvalidRows,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Applying a CSV import requires confirm:true.');
    final c = await _convert(csv, mapping);
    final errors = c.rows.where((r) => r.status == 'error').toList();
    if (errors.isNotEmpty && !skipInvalidRows)
      invalid(
        '${errors.length} rows have errors (first: row ${errors.first.row}: '
        '${errors.first.reason}); fix them or pass skipInvalidRows:true.',
      );
    final document = c.document;
    if (document == null) invalid('The CSV file records no observations.');
    return {
      ...c.report(),
      'import': await ObservationImportService(repository).apply(
        ObservationImportDocument.fromJson(document),
        onChanged: onChanged,
        confirm: true,
      ),
    };
  });

  /// Saves a mapping: expectedVersion 0 creates it, later saves replace
  /// the version they read.
  Future<CsvMapping> save(Map<String, Object?> input, int expectedVersion) =>
      repository.transaction(() async {
        if (input.containsKey('version'))
          invalid('The service assigns the version.');
        final id = CsvMapping.fromJson(input).id;
        if (id == null) invalid('A saved CSV mapping needs an id.');
        final before = (await mappings()).where((m) => m.id == id).firstOrNull;
        if (((before?.json['version'] as int?) ?? 0) != expectedVersion)
          throw BodyTmiException(
            'conflict',
            'The CSV mapping $id changed or exists.',
          );
        final next = CsvMapping.fromJson({
          ...input,
          'version': expectedVersion + 1,
        });
        await repository.saveDietRecord(
          DietRecord(csvMappingKind, id, 1, next.toJson()),
        );
        return next;
      });

  /// Deletes a saved mapping. Observations it imported stay; importing
  /// with the same namespace again still recognises them.
  Future<void> delete(
    String id,
    int expectedVersion, {
    required bool confirm,
  }) => repository.transaction(() async {
    if (!confirm) invalid('Deleting a CSV mapping requires confirm:true.');
    final current = await mapping(id);
    if (current.json['version'] != expectedVersion)
      throw BodyTmiException(
        'conflict',
        'The CSV mapping $id changed; read it again.',
      );
    await repository.deleteDietRecord(csvMappingKind, id);
  });

  Future<List<CsvMapping>> mappings() async => [
    for (final r in await repository.dietRecords(kind: csvMappingKind))
      CsvMapping.fromJson(r.snapshot),
  ]..sort((a, b) => a.id!.compareTo(b.id!));

  Future<CsvMapping> mapping(String id) async =>
      (await mappings()).where((m) => m.id == id).firstOrNull ??
      (throw BodyTmiException('not_found', 'No CSV mapping $id.'));
}
