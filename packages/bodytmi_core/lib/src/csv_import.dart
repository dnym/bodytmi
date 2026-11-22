import 'errors.dart';
import 'measure.dart';
import 'observation_import.dart';
import 'quantity.dart';
import 'solar.dart';

const csvMappingFormat = 'bodytmi-csv-mapping/1';
const csvImportPolicy = 'bodytmi-csv-import/1';
const _maxRows = 100000;
const _maxColumns = 64;

/// The delimiters a CSV file may use.
const csvDelimiters = {',', ';', '\t'};

/// Day formats a date column may use.
const csvDateFormats = [
  'YYYY-MM-DD',
  'YYYY/MM/DD',
  'DD.MM.YYYY',
  'DD/MM/YYYY',
  'DD-MM-YYYY',
  'MM/DD/YYYY',
];

/// Parses CSV text (RFC 4180: quoted fields, doubled quotes, line breaks
/// inside quotes, LF, CRLF or CR line ends, a leading byte order mark).
/// Every row keeps its fields as written; rows may differ in length.
List<List<String>> parseCsv(String text, String delimiter) {
  if (!csvDelimiters.contains(delimiter))
    invalid('The delimiter is a comma, semicolon or tab.');
  if (text.startsWith('﻿')) text = text.substring(1);
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false, wasQuoted = false;
  void endField() {
    row.add(field.toString());
    field.clear();
    wasQuoted = false;
  }

  void endRow() {
    endField();
    rows.add(row);
    if (rows.length > _maxRows)
      invalid('A CSV import holds at most $_maxRows rows.');
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && field.isEmpty && !wasQuoted) {
      quoted = wasQuoted = true;
    } else if (c == delimiter) {
      endField();
    } else if (c == '\r' || c == '\n') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(c);
    }
  }
  if (quoted) invalid('The CSV text ends inside a quoted field.');
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// The delimiter that splits the first line into the most fields outside
/// quotes (comma on a tie or a single column).
String guessCsvDelimiter(String text) {
  var best = ',', most = 0;
  for (final d in const [',', ';', '\t']) {
    var count = 0, quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (c == '"') quoted = !quoted;
      if (!quoted && (c == '\n' || c == '\r')) break;
      if (!quoted && c == d) count++;
    }
    if (count > most) {
      best = d;
      most = count;
    }
  }
  return best;
}

/// A column reference: a header name (string) or a 1-based column number.
final class CsvColumn {
  CsvColumn._(this.name, this.number);
  factory CsvColumn.fromJson(Object? input, String label) {
    if (input is String && input.trim().isNotEmpty && input.length <= 200)
      return CsvColumn._(input, null);
    if (input is int && input >= 1 && input <= _maxColumns)
      return CsvColumn._(null, input);
    invalid(
      '$label column is a header name or a column number 1–$_maxColumns.',
    );
  }
  final String? name;
  final int? number;
  Object toJson() => name ?? number!;
  @override
  String toString() => name ?? 'column $number';

  int index(List<String>? header) {
    if (number != null) return number! - 1;
    if (header == null)
      invalid('Column "$name" needs header:true; use a column number.');
    final matches = [
      for (var i = 0; i < header.length; i++)
        if (header[i].trim() == name!.trim()) i,
    ];
    if (matches.isEmpty) invalid('No column named "$name" in the header.');
    if (matches.length > 1) invalid('Several columns are named "$name".');
    return matches.single;
  }
}

/// One value column: which measure it records, in which unit, with which
/// attributes (the series it belongs to).
final class CsvValueColumn {
  CsvValueColumn._(this.column, this.measure, this.unit, this.attributes);
  factory CsvValueColumn.fromJson(Object? input) {
    final j = jsonObject(input, 'CSV column');
    checkKeys(j, {'column', 'measure', 'unit', 'attributes'});
    final unit = j['unit'] == null
        ? null
        : Unit.parse(requiredString(j, 'unit'));
    final attributes = <String, String>{};
    final a = jsonObject(j['attributes'] ?? <String, Object?>{}, 'attributes');
    for (final key in (a.keys.toList()..sort())) {
      final v = a[key];
      if (v is! String || v.isEmpty || v.length > 200)
        invalid('An attribute value is nonempty text of at most 200.');
      attributes[identifier({'attribute': key}, 'attribute')] = v;
    }
    return CsvValueColumn._(
      CsvColumn.fromJson(j['column'], 'A value'),
      identifier(j, 'measure'),
      unit,
      Map.unmodifiable(attributes),
    );
  }
  final CsvColumn column;
  final String measure;
  final Unit? unit;
  final Map<String, String> attributes;

  /// The series key within a row: measure and attribute values.
  String get seriesKey => [
    measure,
    for (final e in attributes.entries) '${e.key}=${e.value}',
  ].join(';');

  Map<String, Object?> toJson() => {
    'column': column.toJson(),
    'measure': measure,
    if (unit != null) 'unit': unit!.name,
    if (attributes.isNotEmpty) 'attributes': attributes,
  };
}

/// A `bodytmi-csv-mapping/1`: how the columns of a spreadsheet export turn
/// into observations. One row is one day (or one instant with a time
/// column); each value column is one observation of its measure. Blank
/// cells record nothing. Identities are `<date>[T<time>]/<series>`, so
/// importing a newer export of the same sheet only adds and updates.
final class CsvMapping {
  CsvMapping._(
    this.json,
    this.id,
    this.name,
    this.namespace,
    this.delimiter,
    this.decimal,
    this.header,
    this.dateColumn,
    this.dateFormat,
    this.timeColumn,
    this.fixedTime,
    this.timeZone,
    this.source,
    this.columns,
  );

  factory CsvMapping.fromJson(Object? input) {
    final j = jsonObject(input, 'CSV mapping');
    checkKeys(j, {
      'format',
      'id',
      'name',
      'version',
      'namespace',
      'delimiter',
      'decimal',
      'header',
      'date',
      'time',
      'source',
      'columns',
    });
    if (j['format'] != csvMappingFormat)
      invalid('Unsupported CSV mapping format; expected $csvMappingFormat.');
    final id = j['id'] == null ? null : identifier(j, 'id');
    final name = j['name'];
    if (name != null &&
        (name is! String || name.trim().isEmpty || name.length > 200))
      invalid('A mapping name is nonempty text of at most 200.');
    final version = j['version'];
    if (version != null && (version is! int || version < 1))
      invalid('A mapping version is a positive integer.');
    final namespace = identifier(j, 'namespace');
    if (namespace.length > 64)
      invalid('The namespace is at most 64 characters.');
    final delimiter = j['delimiter'] ?? ',';
    if (delimiter is! String || !csvDelimiters.contains(delimiter))
      invalid('delimiter is ",", ";" or a tab.');
    final decimal = j['decimal'] ?? '.';
    if (decimal != '.' && decimal != ',') invalid('decimal is "." or ",".');
    final header = j['header'] ?? true;
    if (header is! bool) invalid('header is true or false.');
    final date = jsonObject(j['date'], 'date');
    checkKeys(date, {'column', 'format'});
    final dateFormat = date['format'] ?? 'YYYY-MM-DD';
    if (!csvDateFormats.contains(dateFormat))
      invalid('date format is one of ${csvDateFormats.join(', ')}.');
    CsvColumn? timeColumn;
    String? zone, fixedTime;
    if (j['time'] != null) {
      final t = jsonObject(j['time'], 'time');
      checkKeys(t, {'column', 'at', 'timeZone'});
      if (t.containsKey('column') == t.containsKey('at'))
        invalid('time takes a column or a fixed at (HH:MM), not both.');
      if (t.containsKey('column')) {
        timeColumn = CsvColumn.fromJson(t['column'], 'The time');
      } else {
        fixedTime = requiredString(t, 'at');
        _minutes(fixedTime);
      }
      zone = requiredString(t, 'timeZone');
      _zoneNamed(zone); // validates the IANA name
    }
    final source = j['source'];
    if (source != null &&
        (source is! String || source.trim().isEmpty || source.length > 256))
      invalid('source is nonempty text of at most 256.');
    final list = jsonList(j, 'columns');
    if (list.isEmpty || list.length > _maxColumns)
      invalid('A mapping has 1 to $_maxColumns value columns.');
    final columns = [for (final c in list) CsvValueColumn.fromJson(c)];
    final series = <String>{};
    for (final c in columns) {
      if (!series.add(c.seriesKey))
        invalid('Two columns record the same series (${c.seriesKey}).');
    }
    return CsvMapping._(
      Map.unmodifiable(j),
      id,
      name as String?,
      namespace,
      delimiter,
      decimal as String,
      header,
      CsvColumn.fromJson(date['column'], 'The date'),
      dateFormat as String,
      timeColumn,
      fixedTime,
      zone,
      source as String?,
      List.unmodifiable(columns),
    );
  }

  final Map<String, Object?> json;
  final String? id, name;
  final String namespace, delimiter, decimal, dateFormat;
  final bool header;
  final CsvColumn dateColumn;
  final CsvColumn? timeColumn;

  /// The time of day given to every row when the file has no time column.
  final String? fixedTime;
  final String? timeZone, source;
  final List<CsvValueColumn> columns;

  Map<String, Object?> toJson() => {
    'format': csvMappingFormat,
    if (id != null) 'id': id,
    if (name != null) 'name': name,
    if (json['version'] != null) 'version': json['version'],
    'namespace': namespace,
    'delimiter': delimiter,
    'decimal': decimal,
    'header': header,
    'date': {'column': dateColumn.toJson(), 'format': dateFormat},
    if (timeZone != null)
      'time': {
        if (timeColumn != null) 'column': timeColumn!.toJson(),
        if (fixedTime != null) 'at': fixedTime,
        'timeZone': timeZone,
      },
    if (source != null) 'source': source,
    'columns': [for (final c in columns) c.toJson()],
  };

  /// Converts [text] with the measures that may be recorded. Each row is
  /// ok, blank (nothing to record) or an error with a reason; values of
  /// error rows are not imported.
  CsvConversion convert(String text, Map<String, MeasureDefinition> measures) {
    final rows = parseCsv(text, delimiter);
    final headerRow = header && rows.isNotEmpty ? rows.first : null;
    final dateIndex = dateColumn.index(headerRow);
    final timeIndex = timeColumn?.index(headerRow);
    final zone = timeZone == null ? null : _zoneNamed(timeZone!);
    final resolved = <(CsvValueColumn, int, MeasureDefinition, Unit?)>[];
    for (final c in columns) {
      final m =
          measures[c.measure] ??
          (throw BodyTmiException(
            'not_found',
            'Measure not found: ${c.measure} (${c.column}).',
          ));
      if (!{
        'quantity',
        'rating',
        'boolean',
        'category',
        'text',
      }.contains(m.kind))
        invalid('A CSV column cannot record ${m.kind} measure ${m.id}.');
      final unit = m.kind == 'quantity' ? (c.unit ?? m.unit) : null;
      if (m.id == 'body-mass' && timeZone == null)
        invalid(
          'Body mass needs a time of day: add time {column or at (HH:MM), '
          'timeZone} to the mapping.',
        );
      if (m.kind != 'quantity' && c.unit != null)
        invalid('Only a quantity column has a unit (${c.column}).');
      if (unit != null && unit.dimension != m.dimension)
        invalid('${c.column}: ${unit.name} is not a ${m.dimension!.name}.');
      for (final e in c.attributes.entries) {
        if (!m.attributes.containsKey(e.key))
          invalid('${m.id} has no attribute ${e.key} (${c.column}).');
        final allowed = m.attributes[e.key];
        if (allowed != null && !allowed.contains(e.value))
          invalid(
            '${m.id} ${e.key} is one of ${allowed.join(', ')} (${c.column}).',
          );
      }
      resolved.add((c, c.column.index(headerRow), m, unit));
    }
    final reports = <CsvRowReport>[];
    final observations = <Map<String, Object?>>[];
    final seen = <String, int>{};
    for (var r = headerRow == null ? 0 : 1; r < rows.length; r++) {
      final row = rows[r];
      final line = r + 1;
      String cell(int i) => i < row.length ? row[i].trim() : '';
      final values = [for (final (_, i, _, _) in resolved) cell(i)];
      final dateText = cell(dateIndex);
      final timeText = timeIndex == null ? '' : cell(timeIndex);
      if (values.every((v) => v.isEmpty)) {
        reports.add(CsvRowReport(line, 'blank', dateText, 0));
        continue;
      }
      try {
        if (dateText.isEmpty) invalid('The date is empty.');
        final date = parseCsvDate(dateText, dateFormat);
        String? at;
        var key = date;
        if (zone != null) {
          final clock = fixedTime ?? timeText;
          if (clock.isEmpty) invalid('The time is empty.');
          final minutes = _minutes(clock);
          at = zonedText(zone, zonedInstant(zone, date, minutes));
          if (timeIndex != null)
            key =
                '${date}T${(minutes ~/ 60).toString().padLeft(2, '0')}:'
                '${(minutes % 60).toString().padLeft(2, '0')}';
        }
        final earlier = seen[key];
        if (earlier != null)
          invalid(
            'Row $earlier has the same '
            '${timeIndex == null ? 'date' : 'date and time'} $key'
            '${timeIndex == null ? '; add a time column' : ''}.',
          );
        final made = <Map<String, Object?>>[];
        for (var k = 0; k < resolved.length; k++) {
          final (c, _, m, unit) = resolved[k];
          final text = values[k];
          if (text.isEmpty) continue;
          final o = <String, Object?>{
            'sourceId': '$key/${c.seriesKey}',
            'measure': m.id,
            'value': _value(text, m, unit, c),
            if (at != null) 'observedAt': at else 'date': date,
            if (c.attributes.isNotEmpty) 'attributes': c.attributes,
            if (source != null) 'source': source,
          };
          // Shape and value checks per cell, so errors name their row.
          ImportedObservation.fromJson(
            o,
            namespace,
          ).observation(namespace, 1).validateAgainst(m);
          made.add(o);
        }
        seen[key] = line;
        observations.addAll(made);
        reports.add(CsvRowReport(line, 'ok', key, made.length));
      } on BodyTmiException catch (e) {
        if (e.code != 'validation') rethrow;
        reports.add(CsvRowReport(line, 'error', dateText, 0, e.message));
      }
    }
    return CsvConversion(this, reports, observations);
  }

  Object _value(
    String text,
    MeasureDefinition m,
    Unit? unit,
    CsvValueColumn c,
  ) {
    switch (m.kind) {
      case 'quantity':
        try {
          return {'value': csvDecimal(text, decimal, unit!), 'unit': unit.name};
        } on BodyTmiException catch (e) {
          invalid('${c.column}: ${e.message}');
        }
      case 'rating':
        final n = int.tryParse(text);
        if (n == null) invalid('${c.column}: "$text" is not a whole number.');
        return n;
      case 'boolean':
        final t = text.toLowerCase();
        if (const {'true', 'yes', '1'}.contains(t)) return true;
        if (const {'false', 'no', '0'}.contains(t)) return false;
        invalid('${c.column}: "$text" is not true/false, yes/no or 1/0.');
      default:
        return text;
    }
  }
}

/// The IANA zone of a time column (the class field shadows timeZone).
final _zoneNamed = timeZone;

/// A decimal string from a cell: spaces and no-break spaces (thousands
/// grouping) are removed, a trailing unit symbol (or % for percent) is
/// allowed, and [decimal] is the decimal mark. A cell with both marks, or
/// with the other mark, is ambiguous and rejected.
String csvDecimal(String text, String decimal, Unit unit) {
  var t = text.replaceAll(RegExp('[   ]'), '');
  if (unit.name == 'percent' && t.endsWith('%'))
    t = t.substring(0, t.length - 1);
  else if (t.toLowerCase().endsWith(unit.name.toLowerCase()))
    t = t.substring(0, t.length - unit.name.length);
  final other = decimal == '.' ? ',' : '.';
  if (t.contains(other))
    invalid(
      '"$text" uses "$other"; this mapping uses "$decimal" as decimal mark.',
    );
  if (decimal == ',') t = t.replaceAll(',', '.');
  if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t))
    invalid('"$text" is not a number.');
  return t;
}

/// The ISO date of [text] written in [format].
String parseCsvDate(String text, String format) {
  final sep = format.contains('-')
      ? '-'
      : format.contains('/')
      ? '/'
      : '.';
  final parts = text.split(sep);
  final names = format.split(sep);
  if (parts.length != 3) invalid('"$text" is not a $format date.');
  int? y, m, d;
  for (var i = 0; i < 3; i++) {
    final n = int.tryParse(parts[i]);
    if (n == null || parts[i].length > names[i].length)
      invalid('"$text" is not a $format date.');
    switch (names[i]) {
      case 'YYYY':
        if (parts[i].length != 4) invalid('"$text" is not a $format date.');
        y = n;
      case 'MM':
        m = n;
      default:
        d = n;
    }
  }
  final iso =
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-'
      '${d.toString().padLeft(2, '0')}';
  final check = DateTime.tryParse('${iso}T00:00:00Z');
  if (check == null || check.month != m || check.day != d)
    invalid('"$text" is not a valid date.');
  return iso;
}

int _minutes(String text) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})(:\d{2})?$').firstMatch(text);
  if (m == null) invalid('"$text" is not a time (HH:MM).');
  final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) invalid('"$text" is not a time (HH:MM).');
  return h * 60 + min;
}

final class CsvRowReport {
  CsvRowReport(
    this.row,
    this.status,
    this.key,
    this.observations, [
    this.reason,
  ]);
  final int row; // line number in the file, header included
  final String status; // ok, blank or error
  final String key;
  final int observations;
  final String? reason;

  Map<String, Object?> toJson() => {
    'row': row,
    'status': status,
    if (key.isNotEmpty) 'key': key,
    'observations': observations,
    if (reason != null) 'reason': reason,
  };
}

final class CsvConversion {
  CsvConversion(this.mapping, this.rows, this.observations);
  final CsvMapping mapping;
  final List<CsvRowReport> rows;
  final List<Map<String, Object?>> observations;

  int count(String status) => rows.where((r) => r.status == status).length;

  /// The observation import, or null when nothing is recorded.
  Map<String, Object?>? get document => observations.isEmpty
      ? null
      : {
          'format': observationImportFormat,
          'source': {
            'namespace': mapping.namespace,
            'app':
                'CSV import${mapping.name == null ? '' : ': ${mapping.name}'}',
          },
          'observations': observations,
        };

  /// Policy bodytmi-csv-import/1; [limit] caps the listed problem rows.
  Map<String, Object?> report({int limit = 200}) {
    final problems = rows.where((r) => r.status == 'error').toList();
    return {
      'policy': csvImportPolicy,
      'mapping': mapping.toJson(),
      'counts': {
        'rows': rows.length,
        'ok': count('ok'),
        'blank': count('blank'),
        'error': count('error'),
        'observations': observations.length,
      },
      'errors': [for (final r in problems.take(limit)) r.toJson()],
      'errorsTruncated': problems.length > limit,
    };
  }
}

/// A first look at a CSV file for building a mapping: the delimiter
/// (given, or guessed from the first line), the first [rows] rows, the
/// widest row and a guessed decimal mark (from cells that look like
/// numbers; null when no cell tells).
Map<String, Object?> inspectCsv(
  String text, {
  String? delimiter,
  int rows = 10,
}) {
  final d = delimiter ?? guessCsvDelimiter(text);
  final all = parseCsv(text, d);
  var comma = 0, point = 0;
  final commaNumber = RegExp(r'^-?\d+,\d+\s*%?$');
  final pointNumber = RegExp(r'^-?\d+\.\d+\s*%?$');
  for (final row in all.skip(1).take(1000)) {
    for (final cell in row) {
      final c = cell.trim();
      if (commaNumber.hasMatch(c)) comma++;
      if (pointNumber.hasMatch(c)) point++;
    }
  }
  return {
    'policy': 'bodytmi-csv-inspect/1',
    'delimiter': d,
    'delimiterGuessed': delimiter == null,
    'decimal': comma == point ? null : (comma > point ? ',' : '.'),
    'rowCount': all.length,
    'columnCount': all.fold<int>(0, (m, r) => r.length > m ? r.length : m),
    'rows': all.take(rows).toList(),
  };
}
