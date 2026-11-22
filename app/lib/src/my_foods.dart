import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'backup.dart' show fileTransfer;
import 'format.dart';
import 'gyms.dart' show freeId;
import 'label_photo.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// Opens My foods & recipes (from the Food tab).
Future<void> openMyFoods(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MyFoodsScreen()));

/// The nutrients a food form asks for, with their label units.
/// In the order of an EU nutrition table.
const foodNutrients = [
  ('energy', 'Energy', 'kcal'),
  ('fat', 'Fat', 'g'),
  ('saturated-fat', 'of which saturated', 'g'),
  ('carbohydrate', 'Carbohydrate', 'g'),
  ('sugars', 'of which sugars', 'g'),
  ('fibre', 'Fibre', 'g'),
  ('protein', 'Protein', 'g'),
  ('salt', 'Salt', 'g'),
];

/// Your foods (typed in, adopted from the dataset, looked up) and your
/// recipes. Every save is a new revision; logged entries keep theirs.
final class MyFoodsScreen extends StatelessWidget {
  const MyFoodsScreen({super.key});

  static Future<List<Map<String, Object?>>> _load(ProfileClient p) async => [
    for (final f in await p.call<List<Object?>>('food list'))
      f! as Map<String, Object?>,
  ]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));

  @override
  Widget build(BuildContext context) =>
      ProfileLoader<List<Map<String, Object?>>>(
        load: _load,
        builder: (context, foods) => Scaffold(
          appBar: AppBar(
            title: const Text('My foods & recipes'),
            actions: [
              IconButton(
                tooltip: 'Import a shared recipe',
                icon: const Icon(Icons.file_open_outlined),
                onPressed: () => importSharedFoods(context),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _add(context, foods),
            icon: const Icon(Icons.add),
            label: const Text('Add'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              for (final (title, kind) in [
                ('Recipes', 'composite'),
                ('Foods', 'base'),
              ])
                SectionCard(
                  title: title,
                  child: () {
                    final list = foods.where((f) => f['kind'] == kind).toList();
                    if (list.isEmpty) {
                      return EmptyNote(
                        kind == 'composite'
                            ? 'No recipes yet. A recipe combines your foods, '
                                  'optionally as a batch split into portions.'
                            : 'No foods yet. Add one from a label, or log a '
                                  'dataset food to keep a copy here.',
                      );
                    }
                    return Column(
                      children: [
                        for (final f in list)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${f['name']}'),
                            subtitle: Text(_source(f)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _edit(context, f, foods),
                          ),
                      ],
                    );
                  }(),
                ),
            ],
          ),
        ),
      );

  static String _source(Map<String, Object?> f) => [
    'revision ${f['revision']}',
    switch (at(f, ['source', 'kind'])) {
      'label' => 'from a label',
      'dataset' => 'from the food database',
      'lookup' => 'looked up',
      _ => null,
    },
  ].whereType<String>().join(' · ');

  Future<void> _add(
    BuildContext context,
    List<Map<String, Object?>> foods,
  ) async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: const Text('Food'),
              subtitle: const Text('nutrients from a label, per 100 g or ml'),
              onTap: () => Navigator.pop(context, 'base'),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Food from a label photo'),
              subtitle: const Text('read on the phone; you check each value'),
              onTap: () => Navigator.pop(context, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.restaurant_menu),
              title: const Text('Recipe'),
              subtitle: const Text('made from your foods'),
              onTap: () => Navigator.pop(context, 'composite'),
            ),
          ],
        ),
      ),
    );
    if (kind == null || !context.mounted) return;
    if (kind == 'photo') return foodFromLabelPhoto(context, foods);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => kind == 'base'
            ? FoodFormScreen(foods: foods)
            : RecipeFormScreen(foods: foods),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    Map<String, Object?> listed,
    List<Map<String, Object?>> foods,
  ) async {
    final shown = await ProfileScope.of(context)
        .call<Map<String, Object?>>('food show', {'foodId': listed['id']});
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => listed['kind'] == 'composite'
            ? RecipeFormScreen(foods: foods, existing: shown)
            : FoodFormScreen(foods: foods, existing: shown),
      ),
    );
  }
}

/// Imports a shared recipe file (`bodytmi-food-import/1`, from Share
/// recipe) chosen from the phone's files.
Future<void> importSharedFoods(BuildContext context) async {
  final bytes = await fileTransfer.pick();
  if (bytes == null || !context.mounted) return;
  await importSharedBytes(context, bytes);
}

/// Shows what a shared recipe file adds, then imports it all or nothing.
Future<void> importSharedBytes(BuildContext context, Uint8List bytes) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (bytes.length > 8 * 1024 * 1024) {
      throw const BodyTmiException('invalid', 'The file is too large.');
    }
    final Object? document;
    try {
      document = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const BodyTmiException('invalid', 'This is not a shared recipe.');
    }
    if (document is! Map || document['format'] != 'bodytmi-food-import/1') {
      throw const BodyTmiException(
        'invalid',
        'BodyTMI opens shared recipes here; restore backups in More.',
      );
    }
    final preview = await profile.call<Map<String, Object?>>(
      'food import-preview',
      {'document': document},
    );
    final names = {
      for (final f in (document['foods'] as List).cast<Map>())
        '${f['sourceId']}': '${f['name']}',
    };
    final rows = (preview['foods']! as List).cast<Map>();
    String list(String status) => [
      for (final r in rows)
        if (r['status'] == status) names['${r['sourceId']}'],
    ].join(', ');
    final counts = preview['counts']! as Map;
    if (!context.mounted) return;
    final conflicts = counts['conflict'] as int;
    final changed = counts['changed'] as int;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Import shared recipe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (counts['new'] != 0) Text('New: ${list('new')}'),
            if (counts['unchanged'] != 0)
              Muted('Already in your foods: ${list('unchanged')}'),
            if (changed != 0)
              Text('Updated from an earlier import: ${list('changed')}'),
            if (conflicts != 0)
              ProblemText(
                'Cannot import: ${list('conflict')} clash with your foods.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: conflicts != 0 || counts['new'] == 0 && changed == 0
                ? null
                : () => Navigator.pop(dialog, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await profile.write('food import-apply', {
      'document': document,
      'confirm': true,
      'onChanged': 'update',
    });
    messenger.showSnackBar(
      const SnackBar(content: Text('Imported into My foods & recipes.')),
    );
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Text in the locale for an entered decimal, without grouping.
String _shown(PresentationLocale locale, Object? value) => value == null
    ? ''
    : formatNumber(locale, '$value', grouping: false)['text']! as String;

final class _PortionRow {
  _PortionRow([String name = '', String grams = ''])
    : name = TextEditingController(text: name),
      grams = TextEditingController(text: grams);
  final TextEditingController name, grams;
  void dispose() {
    name.dispose();
    grams.dispose();
  }
}

/// A base food: name, per 100 g or 100 ml, the label's nutrients (blank
/// means not declared, never zero) and named portions.
final class FoodFormScreen extends StatefulWidget {
  const FoodFormScreen({
    super.key,
    required this.foods,
    this.existing,
    this.draft,
    this.labelReading,
  });
  final List<Map<String, Object?>> foods;
  final Map<String, Object?>? existing; // food show response

  /// An unsaved food to review, e.g. from a barcode lookup.
  final Map<String, Object?>? draft;

  /// The `food label-read` result a [draft] came from (a label photo).
  final Map<String, Object?>? labelReading;

  @override
  State<FoodFormScreen> createState() => _FoodFormScreenState();
}

final class _FoodFormScreenState extends State<FoodFormScreen> {
  Map<String, Object?> get _old =>
      (widget.existing?['food'] as Map<String, Object?>?) ??
      widget.draft ??
      const {};
  late final name = TextEditingController(text: '${_old['name'] ?? ''}');
  late String basis = '${_old['basis'] ?? '100g'}';

  /// The prefilled text per nutrient: a value type such as "<" stays only
  /// while its value is unchanged.
  final _original = <String, String>{};
  final nutrients = {
    for (final (id, _, _) in foodNutrients) id: TextEditingController(),
  };

  /// Each field's unit: the form's default, or the unit a prefilled value
  /// was entered in (a label or lookup may give energy in kJ).
  final units = {for (final (id, _, unit) in foodNutrients) id: unit};
  final portions = <_PortionRow>[];
  String? problem;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Fmt.of(context).locale;
    for (final MapEntry(:key, :value) in nutrients.entries) {
      final q = at(_old, ['nutrients', key]);
      value.text = _shown(
        locale,
        at(q, ['entered', 'value']) ?? at(q, ['value']),
      );
      if ((at(q, ['entered', 'unit']) ?? at(q, ['unit'])) case final String u) {
        units[key] = u;
      }
      _original[key] = value.text;
    }
    for (final p in (_old['portions'] as List?) ?? const []) {
      portions.add(
        _PortionRow(
          '${(p as Map)['name'] ?? p['id']}',
          _shown(locale, at(p, ['amount', 'entered', 'value'])),
        ),
      );
    }
  }

  @override
  void dispose() {
    name.dispose();
    for (final c in nutrients.values) {
      c.dispose();
    }
    for (final p in portions) {
      p.dispose();
    }
    super.dispose();
  }

  String get _unit => basis == '100ml' ? 'ml' : 'g';

  Future<void> _save() async {
    final locale = Fmt.of(context).locale;
    if (name.text.trim().isEmpty) {
      setState(() => problem = 'Give the food a name.');
      return;
    }
    // Nutrients the form does not show (a database food has dozens) stay
    // as they were entered.
    final values = <String, Object?>{
      for (final MapEntry(:key, :value)
          in ((_old['nutrients'] as Map?) ?? const {}).entries)
        if (!nutrients.containsKey(key))
          '$key': <String, Object?>{
            'value': at(value, ['entered', 'value']) ?? at(value, ['value']),
            'unit': at(value, ['entered', 'unit']) ?? at(value, ['unit']),
          },
    };
    for (final (id, label, _) in foodNutrients) {
      final text = nutrients[id]!.text.trim();
      if (text.isEmpty) continue;
      final v = parseDecimal(locale, text);
      if (v == null) {
        setState(() => problem = '$label is not a number.');
        return;
      }
      values[id] = <String, Object?>{'value': v, 'unit': units[id]};
    }
    if (!values.containsKey('energy')) {
      setState(() => problem = 'Enter at least the energy.');
      return;
    }
    final portionList = <Object?>[];
    final ids = <String>{};
    for (final p in portions) {
      if (p.name.text.trim().isEmpty && p.grams.text.trim().isEmpty) continue;
      final v = parseDecimal(locale, p.grams.text.trim());
      if (p.name.text.trim().isEmpty || v == null) {
        setState(() => problem = 'Each portion needs a name and an amount.');
        return;
      }
      final id = freeId(p.name.text, ids, fallback: 'portion');
      ids.add(id);
      portionList.add(<String, Object?>{
        'id': id,
        'name': p.name.text.trim(),
        'amount': <String, Object?>{'value': v, 'unit': _unit},
      });
    }
    final food = <String, Object?>{
      ..._old,
      'id':
          _old['id'] ??
          freeId(name.text, [
            for (final f in widget.foods) '${f['id']}',
          ], fallback: 'food'),
      'name': name.text.trim(),
      'kind': 'base',
      'basis': basis,
      'source': _old['source'] ?? <String, Object?>{'kind': 'label'},
      'nutrients': values,
    }..remove('portions');
    if (portionList.isNotEmpty) food['portions'] = portionList;
    final types = <String, Object?>{
      for (final e in ((_old['valueTypes'] as Map?) ?? const {}).entries)
        if (values.containsKey(e.key) &&
            nutrients['${e.key}']?.text.trim() == _original['${e.key}'])
          '${e.key}': e.value,
    };
    food.remove('valueTypes');
    if (types.isNotEmpty) food['valueTypes'] = types;
    await _publish(context, food, widget.existing);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.existing != null
            ? 'Food'
            : widget.draft != null
            ? 'Review food'
            : 'New food',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(
            labelText: 'Name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        // The basis is fixed once a food exists or comes from a lookup;
        // a disabled toggle would hide which one it is, so say it.
        if (widget.existing == null &&
            (widget.draft == null || widget.labelReading != null))
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '100g', label: Text('per 100 g')),
              ButtonSegment(value: '100ml', label: Text('per 100 ml')),
            ],
            selected: {basis},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => basis = s.single),
          )
        else
          Text(
            basis == '100ml' ? 'Values per 100 ml' : 'Values per 100 g',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 10),
        if (widget.labelReading case final reading?)
          LabelReadingCard(reading: reading),
        if (at(_old, ['source', 'kind']) == 'lookup')
          Muted(
            'From Open Food Facts'
            '${at(_old, ['source', 'url']) == null ? '' : ' (${at(_old, ['source', 'url'])})'}. '
            'Check it against the package before saving. '
            '${at(_old, ['source', 'notes']) ?? ''}',
          ),
        const Muted(
          'As printed on the label. Leave a value blank if the '
          'label does not give it; it is then unknown, not zero.',
        ),
        const SizedBox(height: 8),
        for (final (id, label, _) in foodNutrients)
          DecimalField(
            controller: nutrients[id]!,
            label: label,
            suffix: units[id],
          ),
        const Text('Portions'),
        for (final (i, p) in portions.indexed)
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: p.name,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DecimalField(
                  controller: p.grams,
                  label: 'Amount',
                  suffix: _unit,
                ),
              ),
              IconButton(
                tooltip: 'Remove portion',
                onPressed: () => setState(() => portions.removeAt(i).dispose()),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => portions.add(_PortionRow())),
            icon: const Icon(Icons.add),
            label: const Text('Add portion'),
          ),
        ),
        if (problem != null) ProblemText(problem!),
        const SizedBox(height: 8),
        FilledButton(onPressed: _save, child: const Text('Save')),
        if (widget.existing != null)
          const Muted(
            'Saving makes a new revision; logged entries keep the '
            'one they used.',
          ),
      ],
    ),
  );
}

Future<void> _publish(
  BuildContext context,
  Map<String, Object?> food,
  Map<String, Object?>? existing,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ProfileScope.of(context).write('food publish', {
      'food': food,
      'expectedRevision': existing?['revision'] ?? 0,
    });
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text('${food['name']} saved')));
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

final class _Ingredient {
  _Ingredient(
    this.id,
    this.revision,
    this.name,
    this.unit, {
    String amount = '',
    this.portion,
    this.portions = const [],
  }) : amount = TextEditingController(text: amount);
  final String id;
  final int revision;
  final String name;
  String unit; // g or ml

  /// A portion id (one of [portions]) instead of [unit], or null.
  String? portion;

  /// The ingredient's portions: declared ones and, for a recipe, `whole`
  /// and its batch `portion`.
  List<Map<String, Object?>> portions;
  final TextEditingController amount;
}

/// A recipe: ingredients from your foods or the food database (each pinned
/// to the revision chosen), measured by weight or in their portions, and
/// optionally a batch with its cooked mass, equal portions and named
/// portions of its own.
final class RecipeFormScreen extends StatefulWidget {
  const RecipeFormScreen({super.key, required this.foods, this.existing});
  final List<Map<String, Object?>> foods;
  final Map<String, Object?>? existing; // food show response

  @override
  State<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

final class _RecipeFormScreenState extends State<RecipeFormScreen> {
  Map<String, Object?> get _old =>
      (widget.existing?['food'] as Map<String, Object?>?) ?? const {};
  late final name = TextEditingController(text: '${_old['name'] ?? ''}');
  final ingredients = <_Ingredient>[];
  final finalMass = TextEditingController();
  final batchPortions = TextEditingController();
  final portions = <_PortionRow>[];
  String? problem;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final locale = Fmt.of(context).locale;
    for (final c in (_old['components'] as List?) ?? const []) {
      final ref = (c as Map)['food'] as Map;
      final listed = widget.foods
          .where((f) => f['id'] == ref['id'])
          .firstOrNull;
      final amount = c['amount'] as Map?;
      final entered = (at(c, ['amount', 'entered']) ?? amount) as Map?;
      ingredients.add(
        _Ingredient(
          '${ref['id']}',
          ref['revision']! as int,
          '${listed?['name'] ?? ref['id']}',
          '${entered?['unit'] ?? 'g'}',
          amount: _shown(
            locale,
            amount?['portion'] != null ? amount!['count'] : entered?['value'],
          ),
          portion: amount?['portion'] as String?,
        ),
      );
    }
    final batch = _old['batch'] as Map?;
    if (batch != null) {
      finalMass.text = _shown(
        locale,
        at(batch, ['finalMass', 'entered', 'value']),
      );
      batchPortions.text = '${batch['portions'] ?? ''}';
    }
    for (final p in (_old['portions'] as List?) ?? const []) {
      portions.add(
        _PortionRow(
          '${(p as Map)['name'] ?? p['id']}',
          _shown(locale, at(p, ['amount', 'entered', 'value'])),
        ),
      );
    }
    _loadPortions();
  }

  /// Each ingredient's portions, from its pinned revision.
  Future<void> _loadPortions() async {
    final profile = ProfileScope.of(context);
    for (final i in [...ingredients]) {
      final shown = await profile.call<Map<String, Object?>>('food show', {
        'foodId': i.id,
        'revision': i.revision,
      });
      if (!mounted) return;
      setState(
        () => i.portions = foodPortions(shown['food']! as Map<String, Object?>),
      );
    }
  }

  @override
  void dispose() {
    name.dispose();
    finalMass.dispose();
    batchPortions.dispose();
    for (final i in ingredients) {
      i.amount.dispose();
    }
    for (final p in portions) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _addIngredient() async {
    final profile = ProfileScope.of(context);
    final candidates = [
      for (final f in widget.foods)
        if (f['id'] != _old['id']) f,
    ];
    final chosen = await showModalBottomSheet<FoodChoice>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FoodPicker(foods: candidates),
    );
    if (chosen == null || !mounted) return;
    var id = chosen.id;
    try {
      if (id == null) {
        // A food database food is copied into your foods first.
        final adopted = await profile.write<Map<String, Object?>>(
          'food adopt',
          {'dataset': await foodDataset(), 'number': chosen.number},
        );
        id = at(adopted, ['food', 'id'])! as String;
      }
      final shown = await profile.call<Map<String, Object?>>('food show', {
        'foodId': id,
      });
      final food = shown['food']! as Map<String, Object?>;
      if (!mounted) return;
      setState(
        () => ingredients.add(
          _Ingredient(
            id!,
            shown['revision']! as int,
            '${food['name']}',
            food['basis'] == '100ml' ? 'ml' : 'g',
            portions: foodPortions(food),
          ),
        ),
      );
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    }
  }

  Future<void> _save() async {
    final locale = Fmt.of(context).locale;
    if (name.text.trim().isEmpty) {
      setState(() => problem = 'Give the recipe a name.');
      return;
    }
    if (ingredients.isEmpty) {
      setState(() => problem = 'Add at least one ingredient.');
      return;
    }
    final components = <Object?>[];
    for (final i in ingredients) {
      final v = parseDecimal(locale, i.amount.text.trim());
      if (v == null) {
        setState(() => problem = 'Enter how much ${i.name} goes in.');
        return;
      }
      components.add(<String, Object?>{
        'food': <String, Object?>{'id': i.id, 'revision': i.revision},
        'amount': i.portion == null
            ? <String, Object?>{'value': v, 'unit': i.unit}
            : <String, Object?>{'portion': i.portion, 'count': v},
      });
    }
    final recipe = <String, Object?>{
      'id':
          _old['id'] ??
          freeId(name.text, [
            for (final f in widget.foods) '${f['id']}',
          ], fallback: 'recipe'),
      'name': name.text.trim(),
      'kind': 'composite',
      'components': components,
    };
    final mass = finalMass.text.trim();
    final count = batchPortions.text.trim();
    if (mass.isNotEmpty || count.isNotEmpty) {
      final m = parseDecimal(locale, mass);
      final n = count.isEmpty ? null : int.tryParse(count);
      if (m == null || (count.isNotEmpty && n == null)) {
        setState(
          () => problem =
              'The batch needs its cooked weight, and portions '
              'as a whole number.',
        );
        return;
      }
      recipe['batch'] = <String, Object?>{
        'finalMass': <String, Object?>{'value': m, 'unit': 'g'},
        'portions': ?n,
      };
    }
    final portionList = <Object?>[];
    final ids = <String>{...reservedPortions};
    for (final p in portions) {
      if (p.name.text.trim().isEmpty && p.grams.text.trim().isEmpty) continue;
      final v = parseDecimal(locale, p.grams.text.trim());
      if (p.name.text.trim().isEmpty || v == null) {
        setState(() => problem = 'Each portion needs a name and a weight.');
        return;
      }
      final id = freeId(p.name.text, ids, fallback: 'portion');
      ids.add(id);
      portionList.add(<String, Object?>{
        'id': id,
        'name': p.name.text.trim(),
        'amount': <String, Object?>{'value': v, 'unit': 'g'},
      });
    }
    if (portionList.isNotEmpty) recipe['portions'] = portionList;
    await _publish(context, recipe, widget.existing);
  }

  /// Sends the recipe file to another app ([save]: keeps it as a file).
  Future<void> _share({bool save = false}) async {
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final document = await profile.call<Map<String, Object?>>('food share', {
        'foodId': _old['id'],
      });
      final file =
          '${freeId(name.text, const [], fallback: 'recipe')}.bodytmi-food.json';
      final bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(document)),
      );
      if (save) {
        if (await fileTransfer.save(file, bytes)) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Saved. The receiver imports it in My foods & recipes.',
              ),
            ),
          );
        }
      } else {
        await fileTransfer.share(file, bytes);
      }
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final whole = widget.existing?['whole'] as Map?;
    final portion = widget.existing?['perPortion'] as Map?;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New recipe' : 'Recipe'),
        actions: [
          if (widget.existing != null) ...[
            IconButton(
              tooltip: 'Share recipe',
              icon: const Icon(Icons.share),
              onPressed: _share,
            ),
            IconButton(
              tooltip: 'Save recipe as a file',
              icon: const Icon(Icons.save_alt),
              onPressed: () => _share(save: true),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Ingredients'),
          for (final (k, i) in ingredients.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(flex: 3, child: Text(i.name)),
                      Expanded(
                        flex: 2,
                        child: DecimalField(
                          controller: i.amount,
                          label: i.portion == null ? 'Amount' : 'Count',
                          suffix: i.portion == null ? i.unit : null,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove ingredient',
                        onPressed: () =>
                            setState(() => ingredients.removeAt(k)),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (i.portions.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      children: [
                        ChoiceChip(
                          label: Text(i.unit),
                          selected: i.portion == null,
                          onSelected: (_) => setState(() => i.portion = null),
                        ),
                        for (final p in i.portions)
                          ChoiceChip(
                            label: Text('${p['name'] ?? p['id']}'),
                            selected: i.portion == p['id'],
                            onSelected: (_) =>
                                setState(() => i.portion = '${p['id']}'),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addIngredient,
              icon: const Icon(Icons.add),
              label: const Text('Add ingredient'),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Batch (optional)'),
          const Muted(
            'Weigh the cooked dish to log it by weight, or split it '
            'into equal portions.',
          ),
          Row(
            children: [
              Expanded(
                child: DecimalField(
                  controller: finalMass,
                  label: 'Cooked weight',
                  suffix: 'g',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: batchPortions,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Portions'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Named portions (optional)'),
          const Muted(
            'For example 1 slice = 39 g. Log the recipe, or use it in '
            'another recipe, as a number of these. "Whole recipe" is '
            'always available.',
          ),
          for (final (i, p) in portions.indexed)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: p.name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DecimalField(
                    controller: p.grams,
                    label: 'Weight',
                    suffix: 'g',
                  ),
                ),
                IconButton(
                  tooltip: 'Remove portion',
                  onPressed: () =>
                      setState(() => portions.removeAt(i).dispose()),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => portions.add(_PortionRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add portion'),
            ),
          ),
          if (whole != null)
            SectionCard(
              title: 'Nutrition',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Whole: ${_nutrition(f, whole)}'),
                  if (portion != null)
                    Text('Portion: ${_nutrition(f, portion)}'),
                  const Muted(
                    'From the saved revision; partial values '
                    'leave out ingredients that do not declare them.',
                  ),
                ],
              ),
            ),
          if (problem != null) ProblemText(problem!),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }

  static String _nutrition(Fmt f, Map n) {
    final parts = <String>[];
    for (final (id, label, unit) in foodNutrients.where(
      (n) => const {'energy', 'protein', 'carbohydrate', 'fat'}.contains(n.$1),
    )) {
      final v = at(n, ['nutrients', id]) as Map?;
      if (v == null || v['value'] == null) continue;
      final partial = v['status'] == 'partial' ? ' (partial)' : '';
      parts.add(
        id == 'energy'
            ? '${f.number(v['value'], digits: 0)} kcal$partial'
            : '${label.toLowerCase()} ${f.number(v['value'])} $unit$partial',
      );
    }
    return parts.isEmpty ? 'unknown' : parts.join(' · ');
  }
}

/// Picks an ingredient: one of your foods or recipes, or a food database
/// food (copied into your foods when chosen).
final class _FoodPicker extends StatefulWidget {
  const _FoodPicker({required this.foods});
  final List<Map<String, Object?>> foods;

  @override
  State<_FoodPicker> createState() => _FoodPickerState();
}

final class _FoodPickerState extends State<_FoodPicker> {
  String query = '';
  List<FoodChoice> shipped = const [];
  Timer? _debounce;
  int _search = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _changed(String v) {
    setState(() => query = v);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _searchDataset);
  }

  Future<void> _searchDataset() async {
    final text = query.trim();
    final search = ++_search;
    var found = <FoodChoice>[];
    if (text.length >= 2) {
      final result = await ProfileScope.of(context).pure<Map<String, Object?>>(
        'food dataset-search',
        {'dataset': await foodDataset(), 'query': text, 'limit': 30},
      );
      found = [
        for (final r in (result['results'] as List).cast<Map>())
          FoodChoice.dataset(
            r['number']! as int,
            '${r['name']}',
            r['english'] as String?,
          ),
      ];
    }
    if (mounted && search == _search) setState(() => shipped = found);
  }

  @override
  Widget build(BuildContext context) {
    final q = foldDiacritics(query.trim().toLowerCase());
    final mine = [
      for (final f in widget.foods)
        if (q.isEmpty ||
            foldDiacritics('${f['name']}'.toLowerCase()).contains(q))
          f,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Search your foods and the food database',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: _changed,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final f in mine)
                  ListTile(
                    title: Text('${f['name']}'),
                    subtitle: Text(
                      f['kind'] == 'composite' ? 'your recipe' : 'your food',
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      FoodChoice.own('${f['id']}', '${f['name']}'),
                    ),
                  ),
                for (final c in shipped)
                  ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      '${c.english ?? ''}${c.english == null ? '' : ' · '}'
                      'Livsmedelsverket #${c.number}',
                    ),
                    onTap: () => Navigator.pop(context, c),
                  ),
                if (mine.isEmpty && shipped.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Muted(
                      query.trim().length < 2
                          ? 'Type at least two letters to search the food '
                                'database.'
                          : 'No matches. Try fewer or shorter words.',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where barcode lookups go; tests point it at a local server.
String? openFoodFactsEndpoint;

/// Asks for a barcode, looks it up on Open Food Facts (sending only the
/// barcode) and opens the result for review before anything is saved. A
/// barcode already saved opens that food instead.
Future<void> lookUpBarcode(
  BuildContext context,
  List<Map<String, Object?>> foods,
) async {
  final profile = ProfileScope.of(context);
  final code = await showDialog<String>(
    context: context,
    builder: (_) => const _BarcodeDialog(),
  );
  if (code == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final saved = foods.where((f) => f['id'] == 'off-$code').firstOrNull;
  try {
    if (saved != null) {
      final shown = await profile.call<Map<String, Object?>>('food show', {
        'foodId': saved['id'],
      });
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => FoodFormScreen(foods: foods, existing: shown),
        ),
      );
      return;
    }
    final found = await profile.pure<Map<String, Object?>>('food lookup', {
      'barcode': code,
      'endpoint': ?openFoodFactsEndpoint,
    });
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => FoodFormScreen(
          foods: foods,
          draft: found['food'] as Map<String, Object?>?,
        ),
      ),
    );
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          e.code == 'io' || e.code == 'storage'
              ? 'Open Food Facts could not be reached.'
              : e.message,
        ),
      ),
    );
  }
}

final class _BarcodeDialog extends StatefulWidget {
  const _BarcodeDialog();

  @override
  State<_BarcodeDialog> createState() => _BarcodeDialogState();
}

final class _BarcodeDialogState extends State<_BarcodeDialog> {
  final code = TextEditingController();
  String? problem;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  void _done() {
    final digits = code.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[0-9]{6,14}$').hasMatch(digits)) {
      setState(() => problem = 'A barcode is 6 to 14 digits.');
      return;
    }
    Navigator.pop(context, digits);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Look up a barcode'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: code,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Barcode'),
          onSubmitted: (_) => _done(),
        ),
        if (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                final scanned = await Navigator.of(context).push<String>(
                  MaterialPageRoute(builder: (_) => const BarcodeScanScreen()),
                );
                if (scanned == null || !mounted) return;
                code.text = scanned;
                _done();
              },
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Scan with the camera'),
            ),
          ),
        const SizedBox(height: 8),
        const Muted(
          'Sends only this number to Open Food Facts (openfoodfacts.org). '
          'Nothing is saved until you review the result. Scanning reads '
          'the code on the phone (Google ML Kit, on-device); typing it '
          'needs no camera.',
        ),
        if (problem != null) ProblemText(problem!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Look up')),
    ],
  );
}

/// Reads one product barcode with the camera and returns its digits. The
/// camera runs only while this screen is open.
final class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({super.key});

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

final class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  final controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
  );
  bool done = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan a barcode')),
    body: Stack(
      children: [
        MobileScanner(
          controller: controller,
          onDetect: (capture) {
            if (done) return;
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && RegExp(r'^[0-9]{6,14}$').hasMatch(v)) {
                done = true;
                Navigator.pop(context, v);
                return;
              }
            }
          },
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Camera access was not allowed. Type the barcode '
                          'instead, or allow the camera in settings.'
                    : 'The camera could not start. Type the barcode instead.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Point the camera at the barcode.',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
        ),
      ],
    ),
  );
}
