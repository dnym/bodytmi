import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

/// Archive (hide, keep history), unarchive, usage and delete for catalog
/// records: `<kind> archive|unarchive|usage|delete` for gyms, equipment,
/// instances, exercises, implementations, measures, presets and families.
final removalCommandNames = [
  for (final kind in removableCatalogKinds)
    for (final action in const [
      'archive',
      'unarchive',
      'archived',
      'usage',
      'delete',
    ])
      '$kind $action',
];

Future<Map<String, Object?>> executeRemoval(
  String command,
  Map<String, Object?> request,
) async {
  final [kind, action] = command.split(' ');
  checkKeys(request, {
    'schemaVersion',
    'database',
    if (action != 'archived') 'id',
    if (action == 'archive') 'at',
    if (action == 'delete') ...{'confirm', 'withHistory'},
  });
  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final service = CatalogRemovalService(store);
    final Object? data = switch (action) {
      'archive' => await service.archive(
        kind,
        identifier(request, 'id'),
        parseInstant(request['at'], 'at'),
      ),
      'unarchive' => await service.unarchive(kind, identifier(request, 'id')),
      'archived' => await service.archivedIds(kind),
      'usage' => await service.usage(kind, identifier(request, 'id')),
      _ => await service.delete(
        kind,
        identifier(request, 'id'),
        confirm: request['confirm'] == true,
        withHistory: switch (request['withHistory']) {
          null => false,
          final bool b => b,
          _ => invalid('withHistory is a boolean.'),
        },
      ),
    };
    return {'schemaVersion': 1, 'data': data};
  } finally {
    await store.close();
  }
}
