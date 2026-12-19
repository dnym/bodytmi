import 'dart:convert';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';

import 'cli_test.dart';

import 'support.dart';

void waterTests() {
  test('water reference values (NNR 2023)', () {
    equal(waterReference('female', 30)['milliliters'], 2000);
    equal(waterReference('male', 14)['milliliters'], 2500);
    equal(waterReference('male', 13)['milliliters'], null);
    equal(waterReference('female', null)['ageAssumed'], true);
    equal(waterReference(null, 40)['milliliters'], null);
  });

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

      // Without a profile sex both adequate intakes are offered; nothing in
      // the diary leaves food water (and the total with food) unknown.
      var reference = day['reference']! as Map;
      equal(reference['milliliters'], null);
      equal((reference['options']! as List).length, 2);
      equal((day['food']! as Map)['status'], 'unavailable');
      equal(day['totalWithFoodMilliliters'], null);

      // A food with declared water adds to the total.
      await ok('food publish', {
        'food': {
          'id': 'cucumber',
          'name': 'Cucumber',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {
            'energy': {'value': '12', 'unit': 'kcal'},
            'water': {'value': '96', 'unit': 'g'},
          },
        },
        'expectedRevision': 0,
      });
      await ok('diary add', {
        'entry': {
          'id': 'snack',
          'at': '2026-12-09T15:00:00+01:00',
          'food': {'id': 'cucumber'},
          'amount': {'value': '200', 'unit': 'g'},
        },
      });
      await ok('profile set', {
        'profile': {'sex': 'male', 'birthDate': '1980-01-01'},
        'expectedRevision': 0,
      });
      // Food water counts on a day without any drink.
      await ok('diary add', {
        'entry': {
          'id': 'snack-2',
          'at': '2026-12-11T15:00:00+01:00',
          'food': {'id': 'cucumber'},
          'amount': {'value': '100', 'unit': 'g'},
        },
      });
      day = await ok('water day', {'date': '2026-12-11'});
      equal(day['totalMilliliters'], null);
      equal(day['totalWithFoodMilliliters'], '96');
      equal(day['totalIsLowerBound'], true);
      equal((day['food']! as Map)['estimatedItems'], 0);
      // A label food without a water value: water estimated by difference.
      await ok('food publish', {
        'food': {
          'id': 'bread',
          'name': 'Bread',
          'kind': 'base',
          'basis': '100g',
          'nutrients': {
            'energy': {'value': '250', 'unit': 'kcal'},
            'fat': {'value': '3', 'unit': 'g'},
            'carbohydrate': {'value': '45', 'unit': 'g'},
            'fibre': {'value': '5', 'unit': 'g'},
            'protein': {'value': '9', 'unit': 'g'},
            'salt': {'value': '1', 'unit': 'g'},
          },
        },
        'expectedRevision': 0,
      });
      await ok('diary add', {
        'entry': {
          'id': 'toast',
          'at': '2026-12-12T08:00:00+01:00',
          'food': {'id': 'bread'},
          'amount': {'value': '200', 'unit': 'g'},
        },
      });
      day = await ok('water day', {'date': '2026-12-12'});
      equal((day['food']! as Map)['milliliters'], '74');
      equal((day['food']! as Map)['estimatedItems'], 1);
      equal(day['totalWithFoodMilliliters'], '74');
      day = await ok('water day', {'date': '2026-12-09'});
      equal((day['food']! as Map)['milliliters'], '192');
      equal(day['totalWithFoodMilliliters'], '442');
      // The day is not marked complete, so more may have been eaten.
      equal(day['totalIsLowerBound'], true);
      reference = day['reference']! as Map;
      equal(reference['milliliters'], 2500);
      equal(reference['sex'], 'male');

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

  test('sweat rate arithmetic', () {
    final r = estimateSweatRate(
      before: Quantity('80', 'kg'),
      after: Quantity('79.2', 'kg'),
      beforeAt: DateTime.utc(2026, 12, 9, 16, 50),
      afterAt: DateTime.utc(2026, 12, 9, 18, 20),
      fluid: Quantity('500', 'ml'),
      urine: Quantity('100', 'ml'),
    );
    // 0.8 kg + 0.5 l - 0.1 l = 1.2 l over 1.5 h.
    equal(r['sweatLossMilliliters'], '1200');
    equal(r['sweatRateMillilitersPerHour'], '800');
    equal(r['massChangePercent'], '-1');
    equal(r['minutes'], '90');
    equal(r['consistent'], true);
    equal((r['guidance']! as Map)['exceeded'], false);
    equal((r['guidance']! as Map)['limitPercent'], '2');
    // 2.5 % lost exceeds the 2 % aim; exactly 2 % does not.
    Map<String, Object?> lost(String after) =>
        estimateSweatRate(
              before: Quantity('80', 'kg'),
              after: Quantity(after, 'kg'),
              beforeAt: DateTime.utc(2026, 12, 9, 16),
              afterAt: DateTime.utc(2026, 12, 9, 18),
              fluid: Quantity('0', 'ml'),
            )['guidance']!
            as Map<String, Object?>;
    equal(lost('78')['exceeded'], true);
    equal(lost('78.4')['exceeded'], false);
    final odd = estimateSweatRate(
      before: Quantity('80', 'kg'),
      after: Quantity('81', 'kg'),
      beforeAt: DateTime.utc(2026, 12, 9, 16),
      afterAt: DateTime.utc(2026, 12, 9, 17),
      fluid: Quantity('200', 'ml'),
    );
    equal(odd['consistent'], false);
    rejects(
      () => estimateSweatRate(
        before: Quantity('80', 'kg'),
        after: Quantity('79', 'kg'),
        beforeAt: DateTime.utc(2026, 12, 9, 18),
        afterAt: DateTime.utc(2026, 12, 9, 17),
        fluid: Quantity('0', 'ml'),
      ),
    );
  });

  test('sweat rate from a workout and training weigh-ins (CLI)', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-sweat-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<Map<String, Object?>> ok(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await invoke(
          name.split(' '),
          jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
        );
        check(r.code == 0, '$name: ${r.error}');
        return (jsonDecode(r.output) as Map)['data'] as Map<String, Object?>;
      }

      final definition =
          (jsonDecode(await File('examples/upper-a.json').readAsString())
                  as Map)['definition']!
              as Map<String, Object?>;
      await ok('store publish', {
        'definition': definition,
        'expectedRevision': 0,
      });
      var session = await ok('store start', {
        'id': 's1',
        'templateId': definition['id'],
        'revision': 1,
        'startedAt': '2026-12-09T17:00:00+01:00',
      });
      var rate = await ok('water sweat-rate', {'sessionId': 's1'});
      equal(rate['status'], 'insufficient');
      session = await ok('store skip-remaining', {
        'id': 's1',
        'expectedVersion': session['contentVersion'],
        'confirm': true,
      });
      await ok('store finish', {
        'id': 's1',
        'expectedVersion': session['contentVersion'],
        'finishedAt': '2026-12-09T18:15:00+01:00',
      });
      Future<void> weigh(String id, String at, String kg, String context) =>
          ok('observation record', {
            'observation': {
              'id': id,
              'measure': 'body-mass',
              'observedAt': at,
              'attributes': {'context': context},
              'value': {'value': kg, 'unit': 'kg'},
            },
          });
      // Health weigh-ins never count; the nearest training ones do.
      await weigh('h1', '2026-12-09T16:55:00+01:00', '79', 'health');
      await weigh('t0', '2026-12-09T13:00:00+01:00', '81', 'training');
      await weigh('t1', '2026-12-09T16:45:00+01:00', '80.4', 'training');
      rate = await ok('water sweat-rate', {'sessionId': 's1'});
      equal(rate['status'], 'insufficient');
      equal((rate['reasons']! as List).length, 1);
      // Just before finishing counts as after.
      await weigh('t2', '2026-12-09T18:05:00+01:00', '79.6', 'training');
      await ok('water drink', {
        'id': 'd1',
        'at': '2026-12-09T17:30:00+01:00',
        'volume': {'value': '400', 'unit': 'ml'},
      });
      await ok('water drink', {
        'id': 'd0',
        'at': '2026-12-09T12:00:00+01:00',
        'volume': {'value': '300', 'unit': 'ml'},
      });
      rate = await ok('water sweat-rate', {'sessionId': 's1'});
      equal(rate['status'], 'estimated');
      equal((rate['before']! as Map)['id'], 't1');
      equal((rate['after']! as Map)['id'], 't2');
      jsonEqual(rate['drinkIds'], ['d1']);
      // 0.8 kg + 0.4 l over 1 h 20 min.
      equal(rate['sweatLossMilliliters'], '1200');
      equal(rate['sweatRateMillilitersPerHour'], '900');
      equal(rate['massChangePercent'], '-1');
      rate = await ok('water sweat-rate', {
        'sessionId': 's1',
        'fluid': {'value': '1', 'unit': 'l'},
      });
      equal(rate['fluidSource'], 'request');
      equal(rate['sweatLossMilliliters'], '1800');
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('Galpin rule of thumb arithmetic', () {
    final r = galpinRule(massKilograms: 80, minutes: 60, hot: false);
    equal(r['lowMilliliters'], 480); // 160 ml every 20 minutes
    equal(r['highMilliliters'], 640); // 160 ml every 15 minutes
    final hot = galpinRule(massKilograms: 80, minutes: 60, hot: true);
    equal(hot['lowMilliliters'], 720);
    equal(hot['highMilliliters'], 1280);
    equal(
      galpinRule(massKilograms: null, minutes: 60, hot: false)['reason'],
      'No body mass is recorded.',
    );
    rejects(() => WaterDayExtra.publish('2026-12-09', hot: 0));
    rejects(() => WaterDayExtra.publish('2026-12-09', sauna: 5001));
    rejects(() => WaterSettingsRevision.publish('huberman'));
  });

  test('hot day, sauna and the opt-in exercise rule (CLI)', () async {
    final dir = await Directory.systemTemp.createTemp('bodytmi-heat-');
    final db = '${dir.path}/db.sqlite';
    try {
      Future<({int code, Map<String, Object?>? data})> run(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await invoke(
          name.split(' '),
          jsonEncode({'schemaVersion': 1, 'database': db, ...fields}),
        );
        return (
          code: r.code,
          data: r.code == 0
              ? (jsonDecode(r.output) as Map)['data'] as Map<String, Object?>
              : null,
        );
      }

      Future<Map<String, Object?>> ok(
        String name,
        Map<String, Object?> fields,
      ) async {
        final r = await run(name, fields);
        check(r.code == 0, '$name failed (${r.code})');
        return r.data!;
      }

      const date = '2026-12-09';
      // Without a sex there is no reference, so no target either.
      var day = await ok('water day', {'date': date});
      equal(day['targetMilliliters'], null);
      equal(day['exerciseRule'], null);
      equal((day['extra']! as Map)['milliliters'], 0);
      await ok('profile set', {
        'profile': {'sex': 'male'},
        'expectedRevision': 0,
      });
      equal((await ok('water day', {'date': date}))['targetMilliliters'], 2500);

      // The user's own amounts raise that day's target only.
      await ok('water set-extra', {
        'date': date,
        'hot': 500,
        'expectedRevision': 0,
      });
      equal(
        (await run('water set-extra', {
          'date': date,
          'sauna': 400,
          'expectedRevision': 0,
        })).code,
        5,
      );
      await ok('water set-extra', {
        'date': date,
        'hot': 500,
        'sauna': 400,
        'expectedRevision': 1,
      });
      day = await ok('water day', {'date': date});
      equal(day['targetMilliliters'], 3400);
      equal((day['extra']! as Map)['hotMilliliters'], 500);
      equal((day['extra']! as Map)['saunaMilliliters'], 400);
      equal(
        (await ok('water day', {'date': '2026-12-10'}))['targetMilliliters'],
        2500,
      );
      equal(
        (await run('water set-extra', {
          'date': date,
          'hot': 6000,
          'expectedRevision': 2,
        })).code,
        2,
      );

      // The exercise rule is off until chosen.
      equal((await ok('water settings', {}))['exerciseRule'], 'none');
      equal(
        (await run('water set-settings', {
          'exerciseRule': 'other',
          'expectedRevision': 0,
        })).code,
        2,
      );
      await ok('water set-settings', {
        'exerciseRule': 'galpin',
        'expectedRevision': 0,
      });
      var rule =
          (await ok('water day', {'date': date}))['exerciseRule']! as Map;
      equal(rule['exerciseMinutes'], 0);
      equal(rule['lowMilliliters'], null);

      final definition =
          (jsonDecode(await File('examples/upper-a.json').readAsString())
                  as Map)['definition']!
              as Map<String, Object?>;
      await ok('store publish', {
        'definition': definition,
        'expectedRevision': 0,
      });
      var session = await ok('store start', {
        'id': 's1',
        'templateId': definition['id'],
        'revision': 1,
        'startedAt': '${date}T17:00:00+01:00',
      });
      session = await ok('store skip-remaining', {
        'id': 's1',
        'expectedVersion': session['contentVersion'],
        'confirm': true,
      });
      await ok('store finish', {
        'id': 's1',
        'expectedVersion': session['contentVersion'],
        'finishedAt': '${date}T18:00:00+01:00',
      });
      await ok('observation record', {
        'observation': {
          'id': 'm1',
          'measure': 'body-mass',
          'observedAt': '${date}T07:00:00+01:00',
          'attributes': {'context': 'health'},
          'value': {'value': '80', 'unit': 'kg'},
        },
      });
      day = await ok('water day', {'date': date});
      rule = day['exerciseRule']! as Map;
      equal(rule['exerciseMinutes'], 60);
      equal(rule['hot'], true);
      equal(rule['lowMilliliters'], 720);
      equal(rule['highMilliliters'], 1280);
      // Shown beside the target, never added to it.
      equal(day['targetMilliliters'], 3400);

      // Removing the hot tag keeps the sauna amount.
      await ok('water set-extra', {
        'date': date,
        'sauna': 400,
        'expectedRevision': 2,
      });
      day = await ok('water day', {'date': date});
      equal(day['targetMilliliters'], 2900);
      equal((day['exerciseRule']! as Map)['highMilliliters'], 640);

      // The archive carries both records, and clearing water removes the
      // day's additions with the drinks.
      await ok('archive export', {'destination': '${dir.path}/a.json'});
      final cleared = await ok('clear apply', {
        'areas': ['water'],
        'confirm': true,
      });
      check('$cleared'.contains('dayExtras: 1'), 'day extras cleared');
      equal((await ok('water day', {'date': date}))['targetMilliliters'], 2500);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
