import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart' show PresentationLocale;
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'journal.dart' show RatingField;
import 'l10n/strings.dart';
import 'measure_reminder.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'removal.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';
import 'workout_model.dart' show freshId;

/// Your own measures (More → Your measures): anything the built-in areas
/// do not cover, such as resting pulse, blood glucose or a daily rating.
Future<void> openMeasures(BuildContext context, {DateTime? clock}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MeasuresScreen(clock: clock)),
    );

/// Units offered for a number measure; `count` is a plain number.
const measureUnits = [
  'count',
  'kg',
  'g',
  'cm',
  'mm',
  'km',
  'percent',
  'degC',
  'mmHg',
  'bpm',
  'min',
  'h',
  'kcal',
  'ml',
  'l',
];

/// A unit as shown after a value.
String unitText(String unit) => switch (unit) {
  'count' => '',
  'percent' => '%',
  'degC' => '°C',
  _ => unit,
};

/// A measure's value for display.
String measureValueText(S s, Fmt f, Map<String, Object?> measure, Object? v) =>
    switch (measure['kind']) {
      'quantity' when v is Map => [
        f.number((v['entered'] as Map?)?['value'] ?? v['value'], digits: 2),
        unitText('${(v['entered'] as Map?)?['unit'] ?? v['unit']}'),
      ].where((x) => x.isNotEmpty).join(' '),
      'boolean' => v == true ? s.yes : s.no,
      _ => '$v',
    };

typedef _MeasureRow = ({
  Map<String, Object?> measure,
  bool archived,
  Map<String, Object?>? latest,
});

final class MeasuresScreen extends StatelessWidget {
  const MeasuresScreen({super.key, this.clock});
  final DateTime? clock;

  static Future<(List<_MeasureRow>, Set<String>)> _load(ProfileClient p) async {
    final archived = {
      for (final id in await p.call<List<Object?>>('measure archived', {}))
        '$id',
    };
    final all = <String>{};
    final rows = <_MeasureRow>[];
    for (final r in await p.call<List<Object?>>('measure list', {})) {
      final m = (r! as Map)['measure']! as Map<String, Object?>;
      all.add('${m['id']}');
      if ((r as Map)['builtIn'] == true) continue;
      final list = [
        for (final o in await p.call<List<Object?>>('observation list', {
          'measure': m['id'],
        }))
          if ((o! as Map)['deleted'] != true)
            (o as Map)['observation']! as Map<String, Object?>,
      ]..sort((a, b) => '${a['observedAt']}'.compareTo('${b['observedAt']}'));
      rows.add((
        measure: m,
        archived: archived.contains(m['id']),
        latest: list.lastOrNull,
      ));
    }
    rows.sort(
      (a, b) => '${a.measure['name']}'.toLowerCase().compareTo(
        '${b.measure['name']}'.toLowerCase(),
      ),
    );
    return (rows, all);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.measuresTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-measure'),
        onPressed: () async {
          final profile = ProfileScope.of(context);
          final ids = {
            for (final r in await profile.call<List<Object?>>(
              'measure list',
              {},
            ))
              '${((r! as Map)['measure']! as Map)['id']}',
          };
          if (!context.mounted) return;
          await showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => NewMeasureSheet(taken: ids),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(s.newMeasure),
      ),
      body: ProfileLoader<(List<_MeasureRow>, Set<String>)>(
        load: _load,
        builder: (context, data) {
          final (rows, _) = data;
          final f = Fmt.of(context);
          Widget tile(_MeasureRow r) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${r.measure['name']}'),
            subtitle: Text(
              r.latest == null
                  ? s.noValuesYet
                  : '${measureValueText(s, f, r.measure, r.latest!['value'])}'
                        ' · ${f.shortDate('${r.latest!['observedAt'] ?? r.latest!['date']}'.substring(0, 10))}',
            ),
            trailing: CatalogRecordMenu(
              kind: 'measure',
              id: '${r.measure['id']}',
              name: '${r.measure['name']}',
              archived: r.archived,
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MeasureScreen(measure: r.measure, clock: clock),
              ),
            ),
          );
          final active = [
            for (final r in rows)
              if (!r.archived) r,
          ];
          final archived = [
            for (final r in rows)
              if (r.archived) r,
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              SectionCard(
                child: active.isEmpty
                    ? EmptyNote(s.noMeasures)
                    : Column(children: [for (final r in active) tile(r)]),
              ),
              Muted(s.measuresHint),
              if (archived.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.archivedItems(archived.length)),
                  children: [for (final r in archived) tile(r)],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Defines a measure: a name and what is recorded.
final class NewMeasureSheet extends StatefulWidget {
  const NewMeasureSheet({super.key, required this.taken});

  /// Identifiers in use (built-in and custom).
  final Set<String> taken;

  @override
  State<NewMeasureSheet> createState() => _NewMeasureSheetState();
}

final class _NewMeasureSheetState extends State<NewMeasureSheet> {
  final name = TextEditingController();
  String kind = 'quantity';
  String unit = 'count';
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final text = name.text.trim();
    if (text.isEmpty) {
      setState(() => problem = s.measureNeedsName);
      return;
    }
    final measure = <String, Object?>{
      'id': freshId(text, widget.taken, fallback: 'measure'),
      'name': text,
      'kind': kind,
      if (kind == 'quantity') ...{
        'dimension': Unit.parse(unit).dimension.name,
        'unit': unit,
        'summaries': ['mean', 'min', 'max', 'last', 'count'],
      },
      if (kind == 'rating') ...{
        'scale': {'minimum': 0, 'maximum': 10},
        'summaries': ['mean', 'min', 'max', 'last', 'count'],
      },
    };
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      await profile.write('measure define', {
        'measure': measure,
        'expectedRevision': 0,
      });
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.measureCreated)));
    } on BodyTmiException catch (e) {
      setState(() {
        busy = false;
        problem = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.newMeasure,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        TextField(
          key: const ValueKey('measure-name'),
          controller: name,
          autofocus: true,
          decoration: InputDecoration(
            labelText: s.name,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in const ['quantity', 'rating', 'boolean', 'text'])
              ChoiceChip(
                key: ValueKey('kind-$k'),
                label: Text(s.measureKind(k)),
                selected: kind == k,
                onSelected: (_) => setState(() => kind = k),
              ),
          ],
        ),
        if (kind == 'quantity') ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey('measure-unit'),
            isExpanded: true,
            initialValue: unit,
            decoration: InputDecoration(
              labelText: s.measureUnit,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final u in measureUnits)
                DropdownMenuItem(
                  value: u,
                  child: Text(u == 'count' ? s.noUnit : unitText(u)),
                ),
            ],
            onChanged: (v) => setState(() => unit = v ?? unit),
          ),
        ],
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// One measure: a chart of its numbers, its entries and adding one.
final class MeasureScreen extends StatelessWidget {
  const MeasureScreen({super.key, required this.measure, this.clock});
  final Map<String, Object?> measure;
  final DateTime? clock;

  Future<List<Map<String, Object?>>> _load(ProfileClient p) async => [
    for (final o in await p.call<List<Object?>>('observation list', {
      'measure': measure['id'],
    }))
      if ((o! as Map)['deleted'] != true)
        (o as Map)['observation']! as Map<String, Object?>,
  ]..sort((a, b) => '${b['observedAt']}'.compareTo('${a['observedAt']}'));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${measure['name']}'),
        actions: [
          Remindable(
            item: MeasureItem.of(measure),
            now: clock ?? DateTime.now(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('add-value'),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) =>
              MeasureValueSheet(measure: measure, now: clock ?? DateTime.now()),
        ),
        icon: const Icon(Icons.add),
        label: Text(s.addValue),
      ),
      body: ProfileLoader<List<Map<String, Object?>>>(
        load: _load,
        builder: (context, entries) {
          final f = Fmt.of(context);
          // Quantities in the measure's own unit, whatever unit they were
          // entered in.
          final unitFactor = measure['kind'] == 'quantity'
              ? double.parse(Unit.parse('${measure['unit']}').factor)
              : 1.0;
          double? number(Object? v) => switch (v) {
            final int i => i.toDouble(),
            final Map<String, Object?> m =>
              double.parse(Quantity.fromJson(m).value.toString()) / unitFactor,
            _ => null,
          };
          final points = [
            for (final e in entries.reversed)
              if (number(e['value']) case final double v)
                (DateTime.parse('${e['observedAt']}'), v),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              if (points.length >= 2)
                SectionCard(
                  child: LineChart(
                    values: [for (final p in points) p.$2],
                    xs: [
                      for (final p in points)
                        p.$1.difference(points.first.$1).inMinutes / (24 * 60),
                    ],
                    yLabel: (v) => f.number(v, digits: 1),
                    height: 140,
                  ),
                ),
              SectionCard(
                child: entries.isEmpty
                    ? EmptyNote(s.noValuesYet)
                    : Column(
                        children: [
                          for (final e in entries)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                measureValueText(s, f, measure, e['value']),
                              ),
                              subtitle: Text(
                                e['observedAt'] == null
                                    ? '${e['date']}'
                                    : '${f.shortDate('${e['observedAt']}'.substring(0, 10))}'
                                          ' ${f.clock(e['observedAt'])}',
                              ),
                              trailing: IconButton(
                                tooltip: s.delete,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(context, e),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _delete(BuildContext context, Map<String, Object?> e) async {
    final s = S.of(context);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteEntryTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await profile.write('observation delete', {
        'id': e['id'],
        'expectedVersion': e['contentVersion'],
        'confirm': true,
      });
      messenger.showSnackBar(SnackBar(content: Text(s.entryDeleted)));
    } on BodyTmiException catch (err) {
      messenger.showSnackBar(SnackBar(content: Text(err.message)));
    }
  }
}

/// One value being entered, by the measure's kind.
final class MeasureInput {
  MeasureInput(this.kind, this.unit);

  /// quantity, rating, boolean or text.
  final String kind;
  final String unit;
  final text = TextEditingController();
  int? rating;
  bool? yes;

  void dispose() => text.dispose();

  /// The value as recorded; null when nothing is entered.
  ({Object? value, bool invalid}) read(PresentationLocale locale) {
    final typed = text.text.trim();
    switch (kind) {
      case 'quantity':
        if (typed.isEmpty) return (value: null, invalid: false);
        final v = parseDecimal(locale, typed);
        return (
          value: v == null ? null : {'value': v, 'unit': unit},
          invalid: v == null,
        );
      case 'rating':
        return (value: rating, invalid: false);
      case 'boolean':
        return (value: yes, invalid: false);
      default:
        return (value: typed.isEmpty ? null : typed, invalid: false);
    }
  }

  Widget field({
    required Key key,
    required String label,
    required VoidCallback onChanged,
    bool autofocus = false,
  }) => switch (kind) {
    'quantity' => DecimalField(
      key: key,
      controller: text,
      label: label,
      suffix: unitText(unit).isEmpty ? null : unitText(unit),
      autofocus: autofocus,
    ),
    'rating' => RatingField(
      key: key,
      label: label,
      anchors: const ('0', '10'),
      value: rating,
      onChanged: (v) {
        rating = v;
        onChanged();
      },
    ),
    'boolean' => Builder(
      key: key,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(S.of(context).yes)),
              ButtonSegment(value: false, label: Text(S.of(context).no)),
            ],
            emptySelectionAllowed: true,
            selected: {?yes},
            onSelectionChanged: (v) {
              yes = v.isEmpty ? null : v.single;
              onChanged();
            },
          ),
        ],
      ),
    ),
    _ => TextField(
      key: key,
      controller: text,
      maxLines: 4,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  };
}

/// Records one value of a measure at a chosen time.
final class MeasureValueSheet extends StatefulWidget {
  const MeasureValueSheet({
    super.key,
    required this.measure,
    required this.now,
  });
  final Map<String, Object?> measure;
  final DateTime now;

  @override
  State<MeasureValueSheet> createState() => _MeasureValueSheetState();
}

final class _MeasureValueSheetState extends State<MeasureValueSheet> {
  late final input = MeasureInput(
    '${widget.measure['kind']}',
    '${widget.measure['unit']}',
  );
  late DateTime at = widget.now;
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final f = Fmt.of(context);
    final s = f.s;
    final (:value, :invalid) = input.read(f.locale);
    if (invalid) {
      setState(() => problem = s.valueNotNumber);
      return;
    }
    if (value == null) {
      setState(() => problem = s.valueMissing);
      return;
    }
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      await profile.write('observation record', {
        'observation': {
          'id':
              '${widget.measure['id']}-${stamp(at)}-'
              '${DateTime.now().microsecondsSinceEpoch}',
          'measure': widget.measure['id'],
          'observedAt': isoInstant(at),
          'value': value,
        },
      });
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.valueSaved)));
    } on BodyTmiException catch (e) {
      setState(() {
        busy = false;
        problem = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: '${widget.measure['name']}',
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        TimeRow(
          label: s.time,
          value: at,
          onChanged: (t) => setState(() => at = t),
        ),
        const SizedBox(height: 8),
        input.field(
          key: const ValueKey('measure-value'),
          label: s.valueLabel,
          autofocus: true,
          onChanged: () => setState(() {}),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
