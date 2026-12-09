import 'package:bodytmi_application/bodytmi_application.dart';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_storage/bodytmi_storage.dart';

/// Source-specific statistics helpers (read-only).
const statsCommandNames = [
  'food contributors',
  'food timing',
  'sleep regularity',
  'progression states',
];

Future<Map<String, Object?>> executeStats(
  String command,
  Map<String, Object?> request,
) async {
  final fields = switch (command) {
    'food contributors' => {
      'from',
      'until',
      'nutrient',
      'limit',
      'onlyComplete',
    },
    'food timing' => {'from', 'until', 'onlyComplete'},
    'sleep regularity' => {'from', 'until'},
    'progression states' => {'runId'},
    _ => invalid('Unknown command.'),
  };
  checkKeys(request, {'schemaVersion', 'database', ...fields});
  bool flag(String key, bool fallback) {
    final v = request[key] ?? fallback;
    if (v is! bool) invalid('$key is true or false.');
    return v;
  }

  String date(String key) => checkDate(request[key], key);
  final store = await TrainingStore.open(requiredString(request, 'database'));
  try {
    final stats = DomainStats(store);
    final Map<String, Object?> data;
    switch (command) {
      case 'food contributors':
        final limit = request['limit'] ?? 10;
        if (limit is! int) invalid('limit is an integer.');
        data = await stats.foodContributors(
          from: date('from'),
          until: date('until'),
          nutrientId: requiredString(request, 'nutrient'),
          limit: limit,
          onlyComplete: flag('onlyComplete', true),
        );
      case 'food timing':
        data = await stats.mealTiming(
          from: date('from'),
          until: date('until'),
          onlyComplete: flag('onlyComplete', true),
        );
      case 'sleep regularity':
        data = await stats.sleepRegularity(
          from: date('from'),
          until: date('until'),
        );
      default:
        data = await stats.progressionStates(
          runId: request['runId'] == null ? null : identifier(request, 'runId'),
        );
    }
    return {'schemaVersion': 1, 'data': data};
  } finally {
    await store.close();
  }
}
