import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

import 'canonical_json.dart';
import 'food_service.dart';
import 'training_repository.dart';

/// Policy bodytmi-food-share/1: a food revision and everything it is made
/// of, as a `bodytmi-food-import/1` document someone else can import.
///
/// * Every food is complete in the document: your own foods and recipes
///   with all their fields, components referring to each other by
///   `sourceId`.
/// * A food copied from a dataset keeps its dataset source and its usual
///   id (`slv-<number>`), so it matches the receiver's copy of the same
///   dataset food.
/// * A source id is `<food id>@<first 16 hex of SHA-256 of the food's
///   canonical JSON in the document>`, so sharing the same food twice
///   imports it once, and different foods never collide.
/// * Nothing about the profile is included beyond the foods themselves.
Future<Map<String, Object?>> exportFoodShare(
  TrainingRepository repository,
  String foodId, {
  int? revision,
}) async {
  final service = FoodService(repository);
  final find = await service.lookup();
  final root = await service.revision(foodId, revision);
  final sourceIds = <String, String>{}; // ref key → source id
  final foods = <Map<String, Object?>>[];
  final datasetIds = <String>{};

  String visit(FoodRevision r) {
    final key = foodRefKey(r.ref);
    final known = sourceIds[key];
    if (known != null) return known;
    final json = Map<String, Object?>.of(r.food.toJson())..remove('import');
    if (json['components'] case final List<Object?> components) {
      json['components'] = [
        for (final c in components.cast<Map<String, Object?>>())
          {
            ...c,
            'food': {
              'sourceId': visit(
                find(foodRefFromJson(c['food'], 'component food')),
              ),
            },
          },
      ];
    }
    final dataset = _at(json, ['source', 'kind']) == 'dataset';
    final id = json.remove('id')! as String;
    if (dataset && datasetIds.add(id)) json['id'] = id;
    final digest = sha256
        .convert(utf8.encode(canonicalJson(json)))
        .toString()
        .substring(0, 16);
    final sourceId = '$id@$digest';
    sourceIds[key] = sourceId;
    foods.add({'sourceId': sourceId, ...json});
    return sourceId;
  }

  visit(root);
  return {
    'format': foodImportFormat,
    'source': {'namespace': 'shared', 'app': 'bodytmi'},
    'foods': foods,
  };
}

Object? _at(Object? value, List<Object> path) {
  var v = value;
  for (final p in path) {
    if (v is Map && p is String) {
      v = v[p];
    } else {
      return null;
    }
  }
  return v;
}
