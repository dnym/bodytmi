import 'dart:convert';
import 'dart:typed_data';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog_names.dart';
import 'format.dart';
import 'help.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'widgets.dart';

/// Picks a CSV file; null when cancelled. Tests replace it.
Future<({String name, Uint8List bytes})?> Function() pickCsvFile = () async {
  // No dialog title: Android's picker shows its own.
  final file = await FilePicker.pickFile();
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
      ? (rows[0][i].trim().isEmpty
            ? S.of(context).column(i + 1)
            : rows[0][i].trim())
      : S.of(context).column(i + 1);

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
    if (dates.length != 1) problem = S.of(context).oneDateColumn;
    if (times.length > 1) problem = S.of(context).atMostOneTime;
    if (values.isEmpty) problem ??= S.of(context).oneColumnToImport;
    if ((times.isNotEmpty || _needsTime) && zone.text.trim().isEmpty) {
      problem ??= S.of(context).enterTimeZone;
    }
    if (name.text.trim().isEmpty) problem ??= S.of(context).nameImport;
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
          : S.of(context).missingColumns(missing.join(', '));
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
    final imported = S.of(context).csvImported;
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
            imported(c['new'] ?? 0, c['changed'] ?? 0, c['unchanged'] ?? 0),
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
          SnackBar(
            content: Text(
              S.of(context).savedMappingNamed('${r['name'] ?? r['id']}'),
            ),
          ),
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
        title: Text(S.of(context).deleteNamed(title)),
        content: Text(S.of(context).mappingDeleteNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.of(context).delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final deleted = S.of(context).deletedMapping(title);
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
      messenger.showSnackBar(SnackBar(content: Text(deleted)));
    } on BodyTmiException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(S.of(context).importCsv),
      actions: const [HelpButton(HelpTopic.csvImport)],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        SectionCard(
          title: S.of(context).file,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Muted(S.of(context).csvFileNote),
              const SizedBox(height: 8),
              if (saved.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('saved/$savedId/${saved.length}'),
                        initialValue: savedId,
                        decoration: InputDecoration(
                          labelText: S.of(context).savedMapping,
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
                        tooltip: S.of(context).deleteSavedMapping,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: busy ? null : _delete,
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : _pick,
                icon: const Icon(Icons.upload_file),
                label: Text(fileName ?? S.of(context).chooseCsvFileButton),
              ),
              if (text != null) Muted(S.of(context).rows(rowCount)),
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
    title: S.of(context).format,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(S.of(context).separator)),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: ',', label: Text(',')),
                ButtonSegment(value: ';', label: Text(';')),
                ButtonSegment(value: '\t', label: Text(S.of(context).tab)),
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
            Expanded(child: Text(S.of(context).decimalMark)),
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
          title: Text(S.of(context).headerRow),
          value: header,
          onChanged: (v) => setState(() {
            header = v;
            preview = null;
          }),
        ),
        DropdownButtonFormField<String>(
          initialValue: dateFormat,
          decoration: InputDecoration(labelText: S.of(context).dateFormat),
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
          decoration: InputDecoration(labelText: S.of(context).importName),
        ),
      ],
    ),
  );

  Widget _columnsCard() {
    final sample = header
        ? rows.skip(1).take(3).toList()
        : rows.take(3).toList();
    return SectionCard(
      title: S.of(context).columns,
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
              decoration: InputDecoration(
                labelText: S.of(context).timeForEveryRow,
                helperText: S.of(context).bodyMassNeedsTime,
              ),
            ),
          if (_hasTimeColumn || _needsTime)
            TextField(
              controller: zone,
              decoration: InputDecoration(
                labelText: S.of(context).timeZone,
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
      title: S.of(context).import,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p != null) ...[
            Text(
              S
                  .of(context)
                  .csvCounts(
                    counts['ok'] ?? 0,
                    counts['blank'] ?? 0,
                    errorRows,
                  ),
            ),
            Muted(
              S
                  .of(context)
                  .planCounts(
                    plan['new'] ?? 0,
                    plan['unchanged'] ?? 0,
                    changed,
                    conflicts,
                  ),
            ),
            for (final e in errors.take(5))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  S.of(context).rowError(e['row'] ?? '', e['reason'] ?? ''),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (errorRows > 5) Muted(S.of(context).moreRows(errorRows - 5)),
            if (errorRows > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(S.of(context).skipErrorRows),
                value: skipInvalid,
                onChanged: (v) => setState(() => skipInvalid = v!),
              ),
            if (changed > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(S.of(context).updateChanged(changed)),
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
                  savedId == null
                      ? S.of(context).saveMapping
                      : S.of(context).updateMapping,
                ),
              ),
              const Spacer(),
              if (p == null)
                FilledButton(
                  onPressed: busy ? null : _preview,
                  child: Text(S.of(context).preview),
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
                  child: Text(S.of(context).import),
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
          decoration: InputDecoration(labelText: S.of(context).importAs),
          items: [
            DropdownMenuItem(
              value: 'ignore',
              child: Text(S.of(context).ignore),
            ),
            DropdownMenuItem(value: 'date', child: Text(S.of(context).date)),
            DropdownMenuItem(
              value: 'time',
              child: Text(S.of(context).timeOfDay),
            ),
            for (final x in measures)
              DropdownMenuItem(
                value: 'm:${x['id']}',
                child: Text(localName(context, x)),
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
            decoration: InputDecoration(labelText: S.of(context).unit),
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
