import 'dart:convert';
import 'dart:typed_data';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'profile.dart';
import 'widgets.dart';

/// Picks a CSV file; null when cancelled. Tests replace it.
Future<({String name, Uint8List bytes})?> Function() pickCsvFile = () async {
  final file = await FilePicker.pickFile(dialogTitle: 'Choose a CSV file');
  if (file == null) return null;
  return (name: file.xFile.name, bytes: await file.xFile.readAsBytes());
};

Future<void> openCsvImport(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const CsvImportScreen()));

/// What one CSV column becomes.
final class _Choice {
  String role = 'ignore'; // ignore, date, time or measure
  String? measure;
  String? unit;
  final attributes = <String, String>{};
}

/// Spreadsheet import (policy bodytmi-csv-import/1): choose a CSV file,
/// say what each column is, preview what would be recorded and import.
/// Mappings can be saved and reused for newer downloads of the same sheet;
/// rows already imported stay unchanged.
final class CsvImportScreen extends StatefulWidget {
  const CsvImportScreen({super.key});

  @override
  State<CsvImportScreen> createState() => _CsvImportScreenState();
}

final class _CsvImportScreenState extends State<CsvImportScreen> {
  String? fileName, text;
  List<List<String>> rows = const [];
  int rowCount = 0;
  String delimiter = ',', decimal = '.', dateFormat = 'YYYY-MM-DD';
  bool header = true;
  List<_Choice> choices = [];
  final name = TextEditingController();
  final fixedTime = TextEditingController(text: '07:00');
  final zone = TextEditingController();
  List<Map<String, Object?>> measures = const [];
  List<Map<String, Object?>> saved = const [];
  String? savedId;
  int savedVersion = 0;
  Map<String, Object?>? preview;
  String? error;
  bool busy = false, skipInvalid = false, updateChanged = false;

  ProfileClient get _profile => ProfileScope.of(context);

  /// Measures, saved mappings and the profile time zone; column guesses
  /// wait for it.
  Future<void>? _ready;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ready ??= _loadProfile();
  }

  @override
  void dispose() {
    name.dispose();
    fixedTime.dispose();
    zone.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final p = _profile;
    final list = await p.call<List<Object?>>('measure list');
    final mappings = await p.call<List<Object?>>('csv mappings');
    final profile = await p.call<Map<String, Object?>?>('profile show');
    if (!mounted) return;
    setState(() {
      measures = [
        for (final r in list.cast<Map<String, Object?>>())
          if (const {
            'quantity',
            'rating',
            'boolean',
            'category',
            'text',
          }.contains(at(r, ['measure', 'kind'])))
            r['measure']! as Map<String, Object?>,
      ];
      saved = mappings.cast<Map<String, Object?>>();
      final tz = at(profile, ['profile', 'location', 'timeZone']);
      if (zone.text.isEmpty && tz is String) zone.text = tz;
    });
  }

  Map<String, Object?>? _measure(String? id) =>
      measures.where((m) => m['id'] == id).firstOrNull;

  String _columnTitle(int i) => header && rows.isNotEmpty && i < rows[0].length
      ? (rows[0][i].trim().isEmpty ? 'Column ${i + 1}' : rows[0][i].trim())
      : 'Column ${i + 1}';

  Future<void> _pick() async {
    final file = await pickCsvFile();
    if (file == null) return;
    await _ready;
    String decoded;
    try {
      decoded = utf8.decode(file.bytes);
    } on FormatException {
      decoded = latin1.decode(file.bytes);
    }
    final base = file.name.replaceAll(
      RegExp(r'\.(csv|txt|tsv)$', caseSensitive: false),
      '',
    );
    setState(() {
      fileName = file.name;
      text = decoded;
      preview = null;
      error = null;
      if (name.text.isEmpty) name.text = base;
    });
    await _inspect(guess: true);
  }

  Future<void> _inspect({bool guess = false}) async {
    try {
      final r = await _profile.pure<Map<String, Object?>>('csv inspect', {
        'csv': text,
        if (!guess) 'delimiter': delimiter,
      });
      setState(() {
        delimiter = r['delimiter']! as String;
        if (guess && r['decimal'] is String) decimal = r['decimal']! as String;
        rows = [
          for (final row in (r['rows']! as List))
            [for (final c in row as List) '$c'],
        ];
        rowCount = r['rowCount']! as int;
        final width = r['columnCount']! as int;
        if (choices.length != width) {
          choices = [for (var i = 0; i < width; i++) _Choice()];
          if (guess) _guessColumns();
        }
        preview = null;
        error = null;
      });
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    }
  }

  /// Suggests the date column and measures whose name or aliases match a
  /// header. Suggestions are only a starting point; nothing is imported
  /// before a preview.
  void _guessColumns() {
    if (!header || rows.isEmpty) return;
    for (var i = 0; i < choices.length; i++) {
      final h = _columnTitle(i).toLowerCase();
      if (const {'date', 'datum', 'day', 'dag'}.contains(h)) {
        choices[i].role = 'date';
        continue;
      }
      if (const {'time', 'tid', 'klockslag'}.contains(h)) {
        choices[i].role = 'time';
        continue;
      }
      for (final m in measures) {
        final labels = (m['labels'] as Map?)?.values ?? const [];
        final names = {
          '${m['id']}',
          '${m['name']}'.toLowerCase(),
          for (final l in labels) ...[
            '${(l as Map)['name']}'.toLowerCase(),
            for (final a in (l['aliases'] as List?) ?? const [])
              '$a'.toLowerCase(),
          ],
        };
        if (names.contains(h)) {
          _setMeasure(choices[i], '${m['id']}');
          break;
        }
      }
    }
  }

  void _setMeasure(_Choice c, String id) {
    final m = _measure(id);
    c
      ..role = 'measure'
      ..measure = id
      ..unit = m?['unit'] as String?
      ..attributes.clear();
    // The app records body mass in the health context.
    if (id == 'body-mass') c.attributes['context'] = 'health';
    if (id == 'body-fat') c.attributes['method'] = 'bio-impedance';
  }

  bool get _hasTimeColumn => choices.any((c) => c.role == 'time');
  bool get _needsTime =>
      !_hasTimeColumn &&
      choices.any((c) => c.role == 'measure' && c.measure == 'body-mass');

  Object _ref(int i) => header ? _columnTitle(i) : i + 1;

  String _namespace() {
    final slug = name.text
        .toLowerCase()
        .replaceAll(RegExp('[åä]'), 'a')
        .replaceAll('ö', 'o')
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final s = slug.isEmpty || !RegExp('^[a-z]').hasMatch(slug)
        ? 'csv-$slug'
        : slug;
    return s.length > 64 ? s.substring(0, 64) : s;
  }

  /// The mapping as the form describes it, or null with a reason.
  Map<String, Object?>? _mapping() {
    final dates = [
      for (var i = 0; i < choices.length; i++)
        if (choices[i].role == 'date') i,
    ];
    final times = [
      for (var i = 0; i < choices.length; i++)
        if (choices[i].role == 'time') i,
    ];
    final values = [
      for (var i = 0; i < choices.length; i++)
        if (choices[i].role == 'measure' && choices[i].measure != null) i,
    ];
    String? problem;
    if (dates.length != 1) problem = 'Choose exactly one date column.';
    if (times.length > 1) problem = 'Choose at most one time column.';
    if (values.isEmpty) problem ??= 'Choose at least one column to import.';
    if ((times.isNotEmpty || _needsTime) && zone.text.trim().isEmpty) {
      problem ??= 'Enter the time zone of the times (e.g. Europe/Stockholm).';
    }
    if (name.text.trim().isEmpty) problem ??= 'Give the import a name.';
    if (problem != null) {
      setState(() => error = problem);
      return null;
    }
    return {
      'format': 'bodytmi-csv-mapping/1',
      'id': savedId ?? _namespace(),
      'name': name.text.trim(),
      'namespace': savedId == null
          ? _namespace()
          : saved.firstWhere((m) => m['id'] == savedId)['namespace'],
      'delimiter': delimiter,
      'decimal': decimal,
      'header': header,
      'date': {'column': _ref(dates.single), 'format': dateFormat},
      if (times.isNotEmpty)
        'time': {'column': _ref(times.single), 'timeZone': zone.text.trim()}
      else if (_needsTime)
        'time': {'at': fixedTime.text.trim(), 'timeZone': zone.text.trim()},
      'source': 'CSV: ${name.text.trim()}',
      'columns': [
        for (final i in values)
          {
            'column': _ref(i),
            'measure': choices[i].measure,
            if (choices[i].unit != null) 'unit': choices[i].unit,
            if (choices[i].attributes.isNotEmpty)
              'attributes': {...choices[i].attributes},
          },
      ],
    };
  }

  void _useSaved(Map<String, Object?> m) {
    setState(() {
      savedId = '${m['id']}';
      savedVersion = (m['version'] as int?) ?? 0;
      name.text = '${m['name'] ?? m['id']}';
      delimiter = '${m['delimiter']}';
      decimal = '${m['decimal']}';
      header = m['header'] != false;
      dateFormat = '${at(m, ['date', 'format'])}';
      if (at(m, ['time', 'at']) case final String t) fixedTime.text = t;
      if (at(m, ['time', 'timeZone']) case final String z) zone.text = z;
    });
    if (text != null) {
      _inspect().then((_) => _applySavedColumns(m));
    }
  }

  void _applySavedColumns(Map<String, Object?> m) {
    int? index(Object? ref) {
      if (ref is int) return ref - 1;
      for (var i = 0; i < choices.length; i++) {
        if (_columnTitle(i) == '$ref') return i;
      }
      return null;
    }

    setState(() {
      for (final c in choices) {
        c
          ..role = 'ignore'
          ..measure = null
          ..attributes.clear();
      }
      final missing = <String>[];
      void place(Object? ref, void Function(_Choice) set) {
        final i = index(ref);
        if (i == null || i >= choices.length) {
          missing.add('$ref');
        } else {
          set(choices[i]);
        }
      }

      place(at(m, ['date', 'column']), (c) => c.role = 'date');
      if (at(m, ['time', 'column']) != null) {
        place(at(m, ['time', 'column']), (c) => c.role = 'time');
      }
      for (final col in (m['columns'] as List).cast<Map<String, Object?>>()) {
        place(col['column'], (c) {
          c
            ..role = 'measure'
            ..measure = '${col['measure']}'
            ..unit =
                col['unit'] as String? ??
                _measure('${col['measure']}')?['unit'] as String?;
          for (final e in ((col['attributes'] as Map?) ?? const {}).entries) {
            c.attributes['${e.key}'] = '${e.value}';
          }
        });
      }
      error = missing.isEmpty
          ? null
          : 'This file has no column ${missing.join(', ')} from the saved mapping.';
    });
  }

  Future<void> _preview() async {
    final mapping = _mapping();
    if (mapping == null) return;
    setState(() => busy = true);
    try {
      final r = await _profile.call<Map<String, Object?>>('csv preview', {
        'csv': text,
        'mapping': mapping,
      });
      setState(() {
        preview = r;
        error = null;
      });
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import() async {
    final mapping = _mapping();
    if (mapping == null) return;
    setState(() => busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await _profile.write<Map<String, Object?>>('csv apply', {
        'csv': text,
        'mapping': mapping,
        'confirm': true,
        'skipInvalidRows': skipInvalid,
        'onChanged': updateChanged ? 'update' : 'reject',
      });
      final c = (at(r, ['import', 'counts']) as Map?) ?? const {};
      setState(() => preview = null);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${c['new']} new and ${c['changed']} updated values; '
            '${c['unchanged']} were already there.',
          ),
        ),
      );
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final mapping = _mapping();
    if (mapping == null) return;
    try {
      final r = await _profile.write<Map<String, Object?>>('csv mapping-save', {
        'mapping': {...mapping}..remove('version'),
        'expectedVersion': savedVersion,
      });
      final mappings = await _profile.call<List<Object?>>('csv mappings');
      setState(() {
        saved = mappings.cast<Map<String, Object?>>();
        savedId = '${r['id']}';
        savedVersion = r['version']! as int;
        error = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved mapping ${r['name'] ?? r['id']}.')),
        );
      }
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    }
  }

  /// Deletes the selected saved mapping after confirmation. Values it
  /// imported stay in the profile.
  Future<void> _delete() async {
    final m = saved.firstWhere((m) => m['id'] == savedId);
    final title = '${m['name'] ?? m['id']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $title?'),
        content: const Text(
          'Only the saved mapping is deleted. Values already imported with '
          'it stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _profile.write<Object?>('csv mapping-delete', {
        'id': savedId,
        'expectedVersion': savedVersion,
        'confirm': true,
      });
      final mappings = await _profile.call<List<Object?>>('csv mappings');
      setState(() {
        saved = mappings.cast<Map<String, Object?>>();
        savedId = null;
        savedVersion = 0;
        error = null;
      });
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted mapping $title.')),
      );
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import CSV')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        SectionCard(
          title: 'File',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Muted(
                'A spreadsheet download (CSV) with one row per day: a date '
                'column and columns of values such as weight or body fat. '
                'Importing a newer download again only adds and updates.',
              ),
              const SizedBox(height: 8),
              if (saved.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('saved/$savedId/${saved.length}'),
                        initialValue: savedId,
                        decoration: const InputDecoration(
                          labelText: 'Saved mapping',
                        ),
                        items: [
                          for (final m in saved)
                            DropdownMenuItem(
                              value: '${m['id']}',
                              child: Text('${m['name'] ?? m['id']}'),
                            ),
                        ],
                        onChanged: (id) =>
                            _useSaved(saved.firstWhere((m) => m['id'] == id)),
                      ),
                    ),
                    if (savedId != null)
                      IconButton(
                        tooltip: 'Delete saved mapping',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy ? null : _delete,
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : _pick,
                icon: const Icon(Icons.upload_file),
                label: Text(fileName ?? 'Choose CSV file'),
              ),
              if (text != null) Muted('$rowCount rows'),
            ],
          ),
        ),
        if (text != null) ...[_formatCard(), _columnsCard(), _importCard()],
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
  );

  Widget _formatCard() => SectionCard(
    title: 'Format',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Separator')),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: ',', label: Text(',')),
                ButtonSegment(value: ';', label: Text(';')),
                ButtonSegment(value: '\t', label: Text('tab')),
              ],
              selected: {delimiter},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                delimiter = s.single;
                choices = [];
                _inspect();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(child: Text('Decimal mark')),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '.', label: Text('84.6')),
                ButtonSegment(value: ',', label: Text('84,6')),
              ],
              selected: {decimal},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                decimal = s.single;
                preview = null;
              }),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('First row is a header'),
          value: header,
          onChanged: (v) => setState(() {
            header = v;
            preview = null;
          }),
        ),
        DropdownButtonFormField<String>(
          initialValue: dateFormat,
          decoration: const InputDecoration(labelText: 'Date format'),
          items: [
            for (final f in csvDateFormats)
              DropdownMenuItem(value: f, child: Text(f)),
          ],
          onChanged: (f) => setState(() {
            dateFormat = f!;
            preview = null;
          }),
        ),
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Name of this import'),
        ),
      ],
    ),
  );

  Widget _columnsCard() {
    final sample = header
        ? rows.skip(1).take(3).toList()
        : rows.take(3).toList();
    return SectionCard(
      title: 'Columns',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < choices.length; i++) ...[
            _ColumnEditor(
              title: _columnTitle(i),
              samples: [
                for (final r in sample)
                  if (i < r.length && r[i].trim().isNotEmpty) r[i].trim(),
              ],
              choice: choices[i],
              measures: measures,
              onChanged: () => setState(() => preview = null),
              onMeasure: (id) => setState(() {
                _setMeasure(choices[i], id);
                preview = null;
              }),
            ),
            const Divider(),
          ],
          if (_needsTime)
            TextField(
              controller: fixedTime,
              decoration: const InputDecoration(
                labelText: 'Time of day for every row (HH:MM)',
                helperText: 'Body mass is recorded at a time of day.',
              ),
            ),
          if (_hasTimeColumn || _needsTime)
            TextField(
              controller: zone,
              decoration: const InputDecoration(
                labelText: 'Time zone',
                hintText: 'Europe/Stockholm',
              ),
            ),
        ],
      ),
    );
  }

  Widget _importCard() {
    final p = preview;
    final counts = (p?['counts'] as Map?) ?? const {};
    final plan = (at(p, ['import', 'counts']) as Map?) ?? const {};
    final errors = ((p?['errors'] as List?) ?? const []).cast<Map>();
    final errorRows = (counts['error'] as int?) ?? 0;
    final changed = (plan['changed'] as int?) ?? 0;
    final conflicts = (plan['conflict'] as int?) ?? 0;
    final nothing = (plan['new'] ?? 0) == 0 && changed == 0;
    return SectionCard(
      title: 'Import',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p != null) ...[
            Text(
              '${counts['ok']} rows to import · ${counts['blank']} empty · '
              '$errorRows with errors',
            ),
            Muted(
              '${plan['new'] ?? 0} new · ${plan['unchanged'] ?? 0} unchanged · '
              '$changed changed · $conflicts conflicts',
            ),
            for (final e in errors.take(5))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Row ${e['row']}: ${e['reason']}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (errorRows > 5) Muted('… and ${errorRows - 5} more rows'),
            if (errorRows > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Skip rows with errors'),
                value: skipInvalid,
                onChanged: (v) => setState(() => skipInvalid = v!),
              ),
            if (changed > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Update $changed values changed in the file'),
                value: updateChanged,
                onChanged: (v) => setState(() => updateChanged = v!),
              ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              OutlinedButton(
                onPressed: busy ? null : _save,
                child: Text(
                  savedId == null ? 'Save mapping' : 'Update mapping',
                ),
              ),
              const Spacer(),
              if (p == null)
                FilledButton(
                  onPressed: busy ? null : _preview,
                  child: const Text('Preview'),
                )
              else
                FilledButton(
                  onPressed:
                      busy ||
                          nothing ||
                          conflicts > 0 ||
                          (errorRows > 0 && !skipInvalid) ||
                          (changed > 0 && !updateChanged)
                      ? null
                      : _import,
                  child: const Text('Import'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One column: ignore it, use it as the date or time, or record a measure
/// with its unit and attributes.
final class _ColumnEditor extends StatelessWidget {
  const _ColumnEditor({
    required this.title,
    required this.samples,
    required this.choice,
    required this.measures,
    required this.onChanged,
    required this.onMeasure,
  });
  final String title;
  final List<String> samples;
  final _Choice choice;
  final List<Map<String, Object?>> measures;
  final VoidCallback onChanged;
  final void Function(String) onMeasure;

  @override
  Widget build(BuildContext context) {
    final m = measures.where((x) => x['id'] == choice.measure).firstOrNull;
    final value = choice.role == 'measure'
        ? 'm:${choice.measure}'
        : choice.role;
    final dimension = m?['dimension'] as String?;
    final units = dimension == null
        ? const <String>[]
        : [
            for (final u in Unit.values)
              if (u.dimension.name == dimension) u.name,
          ];
    final attributes = (m?['attributes'] as Map?) ?? const {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (samples.isNotEmpty) Muted(samples.join(' · ')),
        DropdownButtonFormField<String>(
          key: ValueKey('$title/$value'),
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Import as'),
          items: [
            const DropdownMenuItem(value: 'ignore', child: Text('Ignore')),
            const DropdownMenuItem(value: 'date', child: Text('Date')),
            const DropdownMenuItem(value: 'time', child: Text('Time of day')),
            for (final x in measures)
              DropdownMenuItem(
                value: 'm:${x['id']}',
                child: Text('${x['name']}'),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            if (v.startsWith('m:')) {
              onMeasure(v.substring(2));
            } else {
              choice
                ..role = v
                ..measure = null
                ..attributes.clear();
              onChanged();
            }
          },
        ),
        if (choice.role == 'measure' && units.length > 1)
          DropdownButtonFormField<String>(
            key: ValueKey('$title/unit/${choice.measure}'),
            initialValue: choice.unit,
            decoration: const InputDecoration(labelText: 'Unit'),
            items: [
              for (final u in units) DropdownMenuItem(value: u, child: Text(u)),
            ],
            onChanged: (u) {
              choice.unit = u;
              onChanged();
            },
          ),
        if (choice.role == 'measure')
          for (final e in attributes.entries)
            if ((e.value as Map?)?['values'] case final List values)
              DropdownButtonFormField<String>(
                key: ValueKey('$title/${e.key}/${choice.measure}'),
                initialValue: choice.attributes['${e.key}'] ?? '',
                decoration: InputDecoration(labelText: '${e.key}'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('—')),
                  for (final v in values)
                    DropdownMenuItem(value: '$v', child: Text('$v')),
                ],
                onChanged: (v) {
                  if (v == null || v.isEmpty) {
                    choice.attributes.remove('${e.key}');
                  } else {
                    choice.attributes['${e.key}'] = v;
                  }
                  onChanged();
                },
              )
            else
              TextFormField(
                key: ValueKey('$title/${e.key}/${choice.measure}'),
                initialValue: choice.attributes['${e.key}'] ?? '',
                decoration: InputDecoration(labelText: '${e.key}'),
                onChanged: (v) {
                  if (v.trim().isEmpty) {
                    choice.attributes.remove('${e.key}');
                  } else {
                    choice.attributes['${e.key}'] = v.trim();
                  }
                  onChanged();
                },
              ),
      ],
    );
  }
}
