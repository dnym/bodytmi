import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'cli_test.dart';

import 'support.dart';

void waterTests() {
  test('water cups validate', () {
    final r = WaterCupsRevision.publish(
      parseWaterCups([
        {
          'name': 'Mug',
          'volume': {'value': '3', 'unit': 'dl'},
        },
      ]),
    );
    equal(r.number, 1);
    rejects(() => WaterCupsRevision.publish(const []));
    rejects(
      () => parseWaterCups([
        {
          'name': 'Bucket',
          'volume': {'value': '6', 'unit': 'l'},
        },
      ]),
    );
    rejects(
      () => parseWaterCups([
        {
          'name': 'Glass',
          'volume': {'value': '200', 'unit': 'g'},
        },
      ]),
    );
    rejects(
      () => WaterCupsRevision.publish(
        parseWaterCups([
          for (final n in ['Glass', 'glass'])
            {
              'name': n,
              'volume': {'value': '250', 'unit': 'ml'},
            },
        ]),
      ),
    );
  });

  test('water drinks, day totals and cups (CLI)', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-water-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<({int code, Object? data})> run(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await invoke(
          name.split(' '),
          jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
        );
        return (
          code: r.code,
          data: r.code == 0 ? (jsonDecode(r.output) as Map)['data'] : null,
        );
      }

      Future<Map<String, Object?>> ok(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await run(name, fields);
        check(r.code == 0, '$name failed (${r.code})');
        return r.data! as Map<String, Object?>;
      }

      final cups = await ok('water cups', {});
      equal(cups['revision'], 0);
      equal((cups['cups']! as List).length, 2);

      // A day with nothing recorded is unknown, not zero.
      var day = await ok('water day', {'date': '2026-12-09'});
      equal(day['totalMilliliters'], null);

      final drink = {
        'id': 'w1',
        'at': '2026-12-09T08:00:00+01:00',
        'volume': {'value': '250', 'unit': 'ml'},
      };
      await ok('water drink', drink);
      await ok('water drink', drink); // identical retry
      await ok('water drink', {
        'id': 'w2',
        'at': '2026-12-09T12:30:00+01:00',
        'volume': {'value': '0.5', 'unit': 'l'},
      });
      await ok('water drink', {
        'id': 'w3',
        'at': '2026-12-10T07:00:00+01:00',
        'volume': {'value': '3', 'unit': 'dl'},
      });
      day = await ok('water day', {'date': '2026-12-09'});
      equal(day['totalMilliliters'], '750');
      final drinks = day['drinks']! as List;
      equal(drinks.length, 2);
      equal((drinks.last as Map)['id'], 'w2');

      // Undo the last drink through the ordinary observation delete.
      await ok('observation delete', {
        'id': 'w2',
        'expectedVersion': 1,
        'confirm': true,
      });
      day = await ok('water day', {'date': '2026-12-09'});
      equal(day['totalMilliliters'], '250');

      equal(
        (await run('water drink', {
          'id': 'w4',
          'at': '2026-12-09T13:00:00+01:00',
          'volume': {'value': '0', 'unit': 'ml'},
        })).code,
        2,
      );

      final mine = [
        {
          'name': 'Mug',
          'volume': {'value': '300', 'unit': 'ml'},
        },
      ];
      await ok('water set-cups', {'cups': mine, 'expectedRevision': 0});
      equal(
        (await run('water set-cups', {
          'cups': mine,
          'expectedRevision': 0,
        })).code,
        5,
      );
      final saved = await ok('water cups', {});
      equal(saved['revision'], 1);
      equal(((saved['cups']! as List).single as Map)['name'], 'Mug');

      // Daily sums come from the ordinary series machinery too.
      final series = await ok('series query', {
        'measure': 'water-intake',
        'from': '2026-12-09',
        'until': '2026-12-11',
        'summary': 'sum',
      });
      check(series.isNotEmpty);

      // Cups and drinks survive a logical export.
      final export = '${dir.path}/export.json';
      await ok('archive export', {'destination': export});
      final v = await invoke([
        'archive',
        'validate',
      ], jsonEncode({'schemaVersion': 1, 'source': export}));
      check(v.code == 0, 'archive validate: ${v.error}');
      check(v.output.contains('"diet'), 'cups travel with the archive');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
