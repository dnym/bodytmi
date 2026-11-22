import 'dart:convert';
import 'dart:io';
import 'package:bodytmi_core/bodytmi_core.dart';
import 'cli_test.dart';
import 'support.dart';

/// A Google Sheets download in a Swedish locale: decimal commas quoted,
/// a percent column, one row without body fat, a duplicate date, a bad
/// value and a trailing empty row.
const _sheet =
    'Datum,Vikt,Fett\r\n'
    '2026-11-15,"84,6","22,4 %"\r\n'
    '2026-11-16,"84,3",\r\n'
    '2026-11-17,"84,1","22,1%"\r\n'
    '2026-11-17,"84,0","22,0 %"\r\n'
    '2026-11-18,abc,"21,9 %"\r\n'
    ',,\r\n';

Map<String, Object?> _mapping({String decimal = ','}) => {
  'format': 'bodytmi-csv-mapping/1',
  'id': 'weight-sheet',
  'name': 'Weight sheet',
  'namespace': 'weight-sheet',
  'decimal': decimal,
  'date': {'column': 'Datum', 'format': 'YYYY-MM-DD'},
  'time': {'at': '07:00', 'timeZone': 'Europe/Stockholm'},
  'source': 'Google Sheets',
  'columns': [
    {
      'column': 'Vikt',
      'measure': 'body-mass',
      'unit': 'kg',
      'attributes': {'context': 'health'},
    },
    {
      'column': 3,
      'measure': 'body-fat',
      'attributes': {'method': 'bio-impedance'},
    },
  ],
};

final _builtIns = {for (final m in builtInMeasures) m.id: m};

void csvImportTests() {
  test('CSV parsing: quotes, doubled quotes, line breaks, BOM, CR', () {
    jsonEqual(parseCsv('﻿a,"b ""c""",d\r\n"x\ny",,z\rlast', ','), [
      ['a', 'b "c"', 'd'],
      ['x\ny', '', 'z'],
      ['last'],
    ]);
    jsonEqual(parseCsv('a;b\tc\n', ';'), [
      ['a', 'b\tc'],
    ]);
    equal(guessCsvDelimiter('a;b;c\n1,2;3;4'), ';');
    equal(guessCsvDelimiter('"a,b"\tc\n'), '\t');
    rejects(() => parseCsv('"open', ','));
    rejects(() => parseCsv('a', '|'));
  });

  test('CSV values and dates are read exactly, never guessed', () {
    equal(csvDecimal('84,6', ',', Unit.kg), '84.6');
    equal(csvDecimal('22,4 %', ',', Unit.percent), '22.4');
    equal(csvDecimal('9 412', '.', Unit.step), '9412');
    equal(csvDecimal('84.6 kg', '.', Unit.kg), '84.6');
    rejects(() => csvDecimal('1.234,5', ',', Unit.kg));
    rejects(() => csvDecimal('84,6', '.', Unit.kg));
    rejects(() => csvDecimal('84 lb', '.', Unit.kg));
    equal(parseCsvDate('15.11.2026', 'DD.MM.YYYY'), '2026-11-15');
    equal(parseCsvDate('3/1/2026', 'MM/DD/YYYY'), '2026-03-01');
    rejects(() => parseCsvDate('2026-02-30', 'YYYY-MM-DD'));
    rejects(() => parseCsvDate('26-11-15', 'YYYY-MM-DD'));
  });

  test('CSV mapping validation', () {
    final m = CsvMapping.fromJson(_mapping());
    jsonEqual(CsvMapping.fromJson(m.toJson()).toJson(), m.toJson());
    rejects(
      () => CsvMapping.fromJson({
        ..._mapping(),
        'time': {'at': '07:00', 'column': 2, 'timeZone': 'Europe/Stockholm'},
      }),
    );
    rejects(
      () => CsvMapping.fromJson({
        ..._mapping(),
        'time': {'at': '07:00', 'timeZone': 'Mars/Olympus'},
      }),
    );
    rejects(
      () => CsvMapping.fromJson({
        ..._mapping(),
        'columns': [
          {'column': 2, 'measure': 'steps'},
          {'column': 3, 'measure': 'steps'},
        ],
      }),
    );
    // Body mass needs a time of day; an unknown attribute value is named.
    rejects(
      () => CsvMapping.fromJson({
        ..._mapping(),
        'time': null,
      }).convert(_sheet, _builtIns),
    );
    rejects(
      () => CsvMapping.fromJson({
        ..._mapping(),
        'columns': [
          {
            'column': 3,
            'measure': 'body-fat',
            'attributes': {'method': 'guess'},
          },
        ],
      }).convert(_sheet, _builtIns),
    );
  });

  test('CSV conversion reports each row', () {
    final c = CsvMapping.fromJson(_mapping()).convert(_sheet, _builtIns);
    jsonEqual(c.report()['counts'], {
      'rows': 6,
      'ok': 3,
      'blank': 1,
      'error': 2,
      'observations': 5,
    });
    final errors = c.report()['errors']! as List;
    check(
      '${(errors[0] as Map)['reason']}'.contains('same date 2026-11-17'),
      'duplicate',
    );
    equal((errors[1] as Map)['reason'], 'Vikt: "abc" is not a number.');
    final first = c.observations.first;
    jsonEqual(first, {
      'sourceId': '2026-11-15/body-mass;context=health',
      'measure': 'body-mass',
      'value': {'value': '84.6', 'unit': 'kg'},
      'observedAt': '2026-11-15T07:00:00+01:00',
      'attributes': {'context': 'health'},
      'source': 'Google Sheets',
    });
    // The 16th has no body fat: nothing is recorded for that cell.
    equal(
      c.observations
          .where((o) => '${o['sourceId']}'.startsWith('2026-11-16'))
          .length,
      1,
    );
    // A time column keys rows by date and time, so two weigh-ins a day
    // are separate observations.
    final timed =
        CsvMapping.fromJson({
          ..._mapping(),
          'time': {'column': 'Tid', 'timeZone': 'Europe/Stockholm'},
          'columns': [
            {'column': 'Vikt', 'measure': 'body-mass'},
          ],
        }).convert(
          'Datum,Tid,Vikt\n2026-06-01,7:05,"80,1"\n2026-06-01,21:30,"81,0"\n',
          _builtIns,
        );
    jsonEqual(
      [for (final o in timed.observations) o['observedAt']],
      ['2026-06-01T07:05:00+02:00', '2026-06-01T21:30:00+02:00'],
    );
  });

  test(
    'CLI CSV inspect, preview, apply, re-import and saved mappings',
    () async {
      final dir = await Directory.systemTemp.createTemp('bodytmi-csv-');
      final db = '${dir.path}/db.sqlite';
      Future<({int code, Map<String, Object?>? data, String error})> cli(
        String name,
        Map<String, Object?> fields, {
        bool pure = false,
      }) async {
        final r = await invoke(
          name.split(' '),
          jsonEncode({
            'schemaVersion': 1,
            if (!pure) 'database': db,
            ...fields,
          }),
        );
        final data = r.code == 0 ? jsonDecode(r.output)['data'] : null;
        return (
          code: r.code,
          data: data is Map<String, Object?> ? data : {'list': data},
          error: r.error,
        );
      }

      Object? counts(Map<String, Object?>? d) =>
          (d!['import']! as Map)['counts'];

      try {
        final inspect = await cli('csv inspect', {'csv': _sheet}, pure: true);
        check(inspect.code == 0, inspect.error);
        equal(inspect.data!['delimiter'], ',');
        equal(inspect.data!['decimal'], ',');
        equal(inspect.data!['columnCount'], 3);

        final preview = await cli('csv preview', {
          'csv': _sheet,
          'mapping': _mapping(),
        });
        check(preview.code == 0, preview.error);
        jsonEqual((counts(preview.data)! as Map)['new'], 5);

        final blocked = await cli('csv apply', {
          'csv': _sheet,
          'mapping': _mapping(),
          'confirm': true,
        });
        equal(blocked.code, 2);
        final applied = await cli('csv apply', {
          'csv': _sheet,
          'mapping': _mapping(),
          'confirm': true,
          'skipInvalidRows': true,
        });
        check(applied.code == 0, applied.error);
        equal((counts(applied.data)! as Map)['new'], 5);

        // Saving the mapping and importing a newer download: one row added,
        // one edited, everything else unchanged.
        final saved = await cli('csv mapping-save', {
          'mapping': _mapping(),
          'expectedVersion': 0,
        });
        check(saved.code == 0, saved.error);
        equal(saved.data!['version'], 1);
        equal(
          (await cli('csv mapping-save', {
            'mapping': _mapping(),
            'expectedVersion': 0,
          })).code,
          5,
        );
        final newer = _sheet
            .replaceFirst('"84,3",', '"84,2",')
            .replaceFirst(',,\r\n', '2026-11-19,"83,9","21,8 %"\r\n');
        final edited = await cli('csv apply', {
          'csv': newer,
          'mappingId': 'weight-sheet',
          'confirm': true,
          'skipInvalidRows': true,
        });
        equal(edited.code, 5); // a changed row needs onChanged:update
        final updated = await cli('csv apply', {
          'csv': newer,
          'mappingId': 'weight-sheet',
          'confirm': true,
          'skipInvalidRows': true,
          'onChanged': 'update',
        });
        check(updated.code == 0, updated.error);
        jsonEqual(counts(updated.data), {
          'new': 2,
          'unchanged': 4,
          'changed': 1,
          'deleted': 0,
          'conflict': 0,
        });
        final trend = await cli('mass trend', {
          'context': 'health',
          'asOf': '2026-11-20T12:00:00+01:00',
        });
        check(trend.code == 0, trend.error);
        equal((trend.data!['days']! as List).length, 4);
        final mappings = await cli('csv mappings', {});
        equal(
          ((mappings.data!['list']! as List).single as Map)['id'],
          'weight-sheet',
        );
        equal((await cli('csv mapping-show', {'id': 'nope'})).code, 3);

        // Deleting a mapping needs confirmation and the current version; the
        // observations it imported stay and are still recognised.
        equal(
          (await cli('csv mapping-delete', {
            'id': 'weight-sheet',
            'expectedVersion': 1,
          })).code,
          2,
        );
        equal(
          (await cli('csv mapping-delete', {
            'id': 'weight-sheet',
            'expectedVersion': 2,
            'confirm': true,
          })).code,
          5,
        );
        equal(
          (await cli('csv mapping-delete', {
            'id': 'nope',
            'expectedVersion': 1,
            'confirm': true,
          })).code,
          3,
        );
        final deleted = await cli('csv mapping-delete', {
          'id': 'weight-sheet',
          'expectedVersion': 1,
          'confirm': true,
        });
        check(deleted.code == 0, deleted.error);
        equal(
          ((await cli('csv mappings', {})).data!['list']! as List).length,
          0,
        );
        final again = await cli('csv preview', {
          'csv': newer,
          'mapping': _mapping(),
        });
        jsonEqual((counts(again.data)! as Map)['unchanged'], 7);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );
}
