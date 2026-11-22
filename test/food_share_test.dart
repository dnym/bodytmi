import 'dart:convert';
import 'dart:io';
import 'cli_test.dart';
import 'support.dart';

const _dataset = 'data/food/slv.json.gz';

Map<String, Object?> _q(String value, String unit) => {
  'value': value,
  'unit': unit,
};

void foodShareTests() {
  test('share a recipe of recipes; import it elsewhere once', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-share-');
    var db = '${dir.path}/a.sqlite';
    Future<({int code, Object? data, String error})> call(
      String name,
      Map<String, Object?> fields,
    ) async {
      final r = await invoke(
        name.split(' '),
        jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
      );
      return (
        code: r.code,
        data: r.code == 0 ? jsonDecode(r.output)['data'] : null,
        error: r.error,
      );
    }

    Future<Map<String, Object?>> ok(
      String name,
      Map<String, Object?> fields,
    ) async {
      final r = await call(name, fields);
      check(r.code == 0, '$name: ${r.error}');
      return r.data is Map<String, Object?>
          ? r.data! as Map<String, Object?>
          : {'list': r.data};
    }

    try {
      // Sender: a dataset butter, an own bread with a slice portion, a
      // slice recipe (39 g of bread) and a breakfast of two slices.
      await ok('food adopt', {'dataset': _dataset, 'number': 29});
      await ok('food publish', {
        'food': {
          'id': 'bread',
          'name': 'White bread',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {'energy': _q('260', 'kcal')},
        },
        'expectedRevision': 0,
      });
      await ok('food publish', {
        'food': {
          'id': 'bread-slice',
          'name': 'Bread slice',
          'kind': 'composite',
          'components': [
            {
              'food': {'id': 'bread', 'revision': 1},
              'amount': _q('39', 'g'),
            },
          ],
        },
        'expectedRevision': 0,
      });
      await ok('food publish', {
        'food': {
          'id': 'breakfast',
          'name': 'Breakfast bread',
          'kind': 'composite',
          'components': [
            {
              'food': {'id': 'bread-slice', 'revision': 1},
              'amount': {'portion': 'whole', 'count': '2'},
            },
            {
              'food': {'id': 'slv-29', 'revision': 1},
              'amount': _q('10', 'g'),
            },
          ],
        },
        'expectedRevision': 0,
      });
      final shared = await ok('food share', {'foodId': 'breakfast'});
      equal(shared['format'], 'bodytmi-food-import/1');
      final foods = (shared['foods']! as List).cast<Map<String, Object?>>();
      // Components come first; every food is complete; only the dataset
      // copy keeps an id.
      jsonEqual(
        [for (final f in foods) '${f['sourceId']}'.split('@').first],
        ['bread', 'bread-slice', 'slv-29', 'breakfast'],
      );
      jsonEqual([for (final f in foods) f['id']], [null, null, 'slv-29', null]);
      equal(
        at(foods[1], ['components', 0, 'food', 'sourceId']),
        foods[0]['sourceId'],
      );
      equal(at(foods[0], ['nutrients', 'energy', 'entered', 'value']), '260');
      // Deterministic: sharing again gives the same document.
      jsonEqual(await ok('food share', {'foodId': 'breakfast'}), shared);

      // Receiver 1: an empty profile gets all four foods.
      db = '${dir.path}/b.sqlite';
      final applied = await ok('food import-apply', {
        'document': shared,
        'confirm': true,
      });
      jsonEqual((applied['counts']! as Map)['new'], 4);
      final breakfast = (await ok('food list', {}))['list']! as List;
      final mine = breakfast.cast<Map<String, Object?>>().singleWhere(
        (f) => f['name'] == 'Breakfast bread',
      );
      final n = await ok('food nutrition', {
        'food': {'id': mine['id']},
        'amount': {'portion': 'whole', 'count': '1'},
      });
      // 2 × 39 g × 2.6 kcal/g + 10 g butter.
      check(
        double.parse('${at(n, ['nutrients', 'energy', 'value'])}') > 202,
        'energy $n',
      );
      final again = await ok('food import-preview', {'document': shared});
      jsonEqual((again['counts']! as Map)['unchanged'], 4);

      // Receiver 2 already has the dataset butter with a portion of its
      // own: the share uses that copy instead of conflicting.
      db = '${dir.path}/c.sqlite';
      await ok('food adopt', {'dataset': _dataset, 'number': 29});
      final butter = await ok('food show', {'foodId': 'slv-29'});
      await ok('food publish', {
        'food': {
          ...(butter['food']! as Map<String, Object?>),
          'portions': [
            {'id': 'knob', 'name': 'Knob', 'amount': _q('10', 'g')},
          ],
        },
        'expectedRevision': 1,
      });
      final third = await ok('food import-apply', {
        'document': shared,
        'confirm': true,
      });
      jsonEqual(third['counts'], {
        'new': 3,
        'unchanged': 1,
        'changed': 0,
        'conflict': 0,
      });
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('paste a meal into another meal and day', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-paste-');
    final db = '${dir.path}/a.sqlite';
    Future<Object?> ok(String name, Map<String, Object?> fields) async {
      final r = await invoke(
        name.split(' '),
        jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
      );
      check(r.code == 0, '$name: ${r.error}');
      return jsonDecode(r.output)['data'];
    }

    try {
      for (final (id, at) in [
        ('a', '2026-11-18T07:30:00+01:00'),
        ('b', '2026-11-18T07:35:00+01:00'),
      ]) {
        await ok('diary add', {
          'entry': {
            'id': id,
            'at': at,
            'meal': 'breakfast',
            'quick': {'energy': _q('100', 'kcal')},
          },
        });
      }
      // Same day, another meal.
      final copies =
          (await ok('diary repeat', {
                'from': '2026-11-18',
                'to': '2026-11-18',
                'meal': 'breakfast',
                'toMeal': 'snack',
                'idPrefix': 'p1',
              }))!
              as List;
      jsonEqual(
        [for (final c in copies) (c as Map)['meal']],
        ['snack', 'snack'],
      );
      // Another day.
      final later =
          (await ok('diary repeat', {
                'from': '2026-11-18',
                'to': '2026-11-22',
                'meal': 'breakfast',
                'toMeal': 'lunch',
                'idPrefix': 'p2',
              }))!
              as List;
      jsonEqual(
        [
          for (final c in later)
            DateTime.parse('${(c as Map)['at']}').toUtc().toIso8601String(),
        ],
        ['2026-11-22T06:30:00.000Z', '2026-11-22T06:35:00.000Z'],
      );
      jsonEqual(
        [for (final c in later) (c as Map)['date']],
        ['2026-11-22', '2026-11-22'],
      );
      final r = await invoke(
        ['diary', 'repeat'],
        jsonEncode({
          'schemaVersion': 1,
          'database': db,
          'from': '2026-11-18',
          'to': '2026-11-18',
          'meal': 'breakfast',
          'idPrefix': 'p3',
        }),
      );
      equal(r.code, 2);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}

Object? at(Object? value, List<Object> path) {
  var v = value;
  for (final p in path) {
    if (v is Map && p is String) {
      v = v[p];
    } else if (v is List && p is int) {
      v = v[p];
    } else {
      return null;
    }
  }
  return v;
}
