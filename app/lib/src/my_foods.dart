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
import 'l10n/strings.dart';
import 'label_photo.dart';
import 'profile.dart';
import 'program_share.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'removal.dart' show backupBeforeDelete;
import 'widgets.dart';

/// Opens My foods & recipes (from the Food tab).
Future<void> openMyFoods(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const MyFoodsScreen()));

/// The nutrients a food form asks for, with their default units, in the
/// order of an EU nutrition table (labels: `S.nutrient`).
const foodNutrients = [
  ('energy', 'kcal'),
  ('fat', 'g'),
  ('saturated-fat', 'g'),
  ('carbohydrate', 'g'),
  ('sugars', 'g'),
  ('fibre', 'g'),
  ('protein', 'g'),
  ('salt', 'g'),
  ('water', 'g'),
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
  Widget build(
    BuildContext context,
  ) => ProfileLoader<List<Map<String, Object?>>>(
    load: _load,
    builder: (context, foods) {
      final s = S.of(context);
      return Scaffold(
        appBar: AppBar(
          title: Text(s.myFoods),
          actions: [
            IconButton(
              tooltip: s.importSharedRecipe,
              icon: const Icon(Icons.file_open_outlined),
              onPressed: () => importSharedFoods(context),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _add(context, foods),
          icon: const Icon(Icons.add),
          label: Text(s.add),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            for (final (title, kind) in [
              (s.recipes, 'composite'),
              (s.foods, 'base'),
            ])
              SectionCard(
                title: title,
                child: () {
                  final list = foods
                      .where((f) => f['kind'] == kind && f['archived'] != true)
                      .toList();
                  if (list.isEmpty) {
                    return EmptyNote(
                      kind == 'composite' ? s.noRecipesYet : s.noFoodsYet,
                    );
                  }
                  return Column(
                    children: [for (final f in list) _row(context, f, foods)],
                  );
                }(),
              ),
            if (foods.any((f) => f['archived'] == true))
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  s.archivedItems(
                    foods.where((f) => f['archived'] == true).length,
                  ),
                ),
                children: [
                  Muted(s.archivedFoodsNote),
                  for (final f in foods.where((f) => f['archived'] == true))
                    _row(context, f, foods),
                ],
              ),
          ],
        ),
      );
    },
  );

  Widget _row(
    BuildContext context,
    Map<String, Object?> f,
    List<Map<String, Object?>> foods,
  ) {
    final s = S.of(context);
    final archived = f['archived'] == true;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${f['name']}'),
      subtitle: Text(_source(s, f)),
      trailing: PopupMenuButton<String>(
        tooltip: s.moreOptions,
        onSelected: (v) => switch (v) {
          'archive' => _write(context, 'food archive', {
            'foodId': f['id'],
            'at': isoInstant(DateTime.now()),
          }),
          'restore' => _write(context, 'food unarchive', {'foodId': f['id']}),
          _ => _delete(context, f, foods),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: archived ? 'restore' : 'archive',
            child: Text(archived ? s.restoreWorkout : s.archiveWorkout),
          ),
          PopupMenuItem(value: 'delete', child: Text(s.deleteWorkout)),
        ],
      ),
      onTap: () => _edit(context, f, foods),
    );
  }

  static Future<void> _write(
    BuildContext context,
    String command,
    Map<String, Object?> fields,
  ) async {
    try {
      await ProfileScope.of(context).write<Object?>(command, fields);
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// Unused: confirm and delete. Logged: archive, or delete with the diary
  /// entries. In a recipe: archive only.
  Future<void> _delete(
    BuildContext context,
    Map<String, Object?> f,
    List<Map<String, Object?>> foods,
  ) async {
    final s = S.of(context);
    final p = ProfileScope.of(context);
    final usage = await p.call<Map<String, Object?>>('food usage', {
      'foodId': f['id'],
    });
    if (!context.mounted) return;
    final name = '${f['name']}';
    final recipes = (usage['recipes'] as List?) ?? const [];
    final entries = usage['diaryEntries'] as int? ?? 0;
    final archived = usage['archived'] == true;
    Future<void> archive() => _write(context, 'food archive', {
      'foodId': f['id'],
      'at': isoInstant(DateTime.now()),
    });
    if (recipes.isNotEmpty) {
      final names = [
        for (final id in recipes)
          '${foods.where((x) => x['id'] == id).firstOrNull?['name'] ?? id}',
      ];
      final choice = await askArchiveOrDelete(
        context,
        title: s.cannotDeleteWorkout(name),
        body: s.foodInRecipes(names.join(', ')),
        canArchive: !archived,
      );
      if (choice == ArchiveOrDelete.archive && context.mounted) {
        await archive();
      }
      return;
    }
    if (entries == 0) {
      if (await confirmDeleteForGood(
            context,
            title: s.deleteFoodTitle(name),
            body: s.deleteFoodUnusedBody,
          ) &&
          context.mounted) {
        await _write(context, 'food delete', {
          'foodId': f['id'],
          'confirm': true,
        });
      }
      return;
    }
    var keepName = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteFoodTitle(name)),
        content: StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.foodLoggedBody(entries)),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const ValueKey('keep-name'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: keepName,
                onChanged: (v) => setState(() => keepName = v ?? true),
                title: Text(s.keepFoodName(name)),
              ),
              Muted(s.entryNotesStay),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          if (!archived)
            TextButton(
              onPressed: () => Navigator.pop(context, 'archive'),
              child: Text(s.archiveWorkout),
            ),
          FilledButton.tonal(
            key: const ValueKey('keep-eaten'),
            onPressed: () => Navigator.pop(context, 'keep'),
            child: Text(s.keepWhatWasEaten),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, 'delete'),
            child: Text(s.deleteWithEntries),
          ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'archive') return archive();
    final profile = ProfileScope.of(context);
    try {
      await backupBeforeDelete(profile);
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!context.mounted) return;
    await _write(context, 'food delete', {
      'foodId': f['id'],
      'confirm': true,
      if (choice == 'keep') ...{
        'keepEaten': true,
        'keepName': keepName,
      } else
        'withHistory': true,
    });
  }

  static String _source(S s, Map<String, Object?> f) => [
    s.revisionLower(f['revision'] ?? ''),
    if (at(f, ['source', 'kind']) case final String kind) s.foodSource(kind),
  ].join(' · ');

  Future<void> _add(
    BuildContext context,
    List<Map<String, Object?>> foods,
  ) async {
    final s = S.of(context);
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: Text(s.food),
              subtitle: Text(s.foodHint),
              onTap: () => Navigator.pop(context, 'base'),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(s.foodFromPhoto),
              subtitle: Text(s.foodFromPhotoHint),
              onTap: () => Navigator.pop(context, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.restaurant_menu),
              title: Text(s.recipe),
              subtitle: Text(s.recipeHint),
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
/// A shared program file goes to its own import ([importSharedProgram]).
Future<void> importSharedBytes(BuildContext context, Uint8List bytes) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    if (bytes.length > 8 * 1024 * 1024) {
      throw BodyTmiException('invalid', s.fileTooLarge);
    }
    final Object? document;
    try {
      document = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw BodyTmiException('invalid', s.notASharedRecipe);
    }
    if (document is Map<String, Object?> &&
        document['format'] == sharedProgramFormat) {
      if (context.mounted) await importSharedProgram(context, document);
      return;
    }
    if (document is! Map || document['format'] != 'bodytmi-food-import/1') {
      throw BodyTmiException('invalid', s.openRecipesHere);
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
        title: Text(s.importSharedRecipeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (counts['new'] != 0) Text(s.importNew(list('new'))),
            if (counts['unchanged'] != 0)
              Muted(s.importUnchanged(list('unchanged'))),
            if (changed != 0) Text(s.importChanged(list('changed'))),
            if (conflicts != 0) ProblemText(s.importConflict(list('conflict'))),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: conflicts != 0 || counts['new'] == 0 && changed == 0
                ? null
                : () => Navigator.pop(dialog, true),
            child: Text(s.import),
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
    messenger.showSnackBar(SnackBar(content: Text(s.importedIntoMyFoods)));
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
    for (final (id, _) in foodNutrients) id: TextEditingController(),
  };

  /// Each field's unit: the form's default, or the unit a prefilled value
  /// was entered in (a label or lookup may give energy in kJ).
  final units = {for (final (id, unit) in foodNutrients) id: unit};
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
    final s = S.of(context);
    if (name.text.trim().isEmpty) {
      setState(() => problem = s.nameFood);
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
    for (final (id, _) in foodNutrients) {
      final text = nutrients[id]!.text.trim();
      if (text.isEmpty) continue;
      final v = parseDecimal(locale, text);
      if (v == null) {
        setState(() => problem = s.notANumber(s.nutrient(id)));
        return;
      }
      values[id] = <String, Object?>{'value': v, 'unit': units[id]};
    }
    if (!values.containsKey('energy')) {
      setState(() => problem = s.enterAtLeastEnergy);
      return;
    }
    final portionList = <Object?>[];
    final ids = <String>{};
    for (final p in portions) {
      if (p.name.text.trim().isEmpty && p.grams.text.trim().isEmpty) continue;
      final v = parseDecimal(locale, p.grams.text.trim());
      if (p.name.text.trim().isEmpty || v == null) {
        setState(() => problem = s.portionNeedsAmount);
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
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing != null
              ? s.food
              : widget.draft != null
              ? s.reviewFood
              : s.newFood,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          TextField(
            controller: name,
            decoration: InputDecoration(
              labelText: s.name,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          // The basis is fixed once a food exists or comes from a lookup;
          // a disabled toggle would hide which one it is, so say it.
          if (widget.existing == null &&
              (widget.draft == null || widget.labelReading != null))
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: '100g', label: Text(s.per100g)),
                ButtonSegment(value: '100ml', label: Text(s.per100ml)),
              ],
              selected: {basis},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => basis = s.single),
            )
          else
            Text(
              basis == '100ml' ? s.valuesPer100ml : s.valuesPer100g,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: 10),
          if (widget.labelReading case final reading?)
            LabelReadingCard(reading: reading),
          if (at(_old, ['source', 'kind']) == 'lookup')
            Muted(
              s.fromOpenFoodFacts(
                at(_old, ['source', 'url']) == null
                    ? ''
                    : ' (${at(_old, ['source', 'url'])})',
                '${at(_old, ['source', 'notes']) ?? ''}',
              ),
            ),
          Muted(s.asPrinted),
          const SizedBox(height: 8),
          for (final (id, _) in foodNutrients)
            DecimalField(
              controller: nutrients[id]!,
              label: s.nutrient(id),
              suffix: units[id],
              helper: id == 'water' ? s.waterFieldHelp : null,
            ),
          Text(s.portions),
          for (final (i, p) in portions.indexed)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: p.name,
                    decoration: InputDecoration(labelText: s.name),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DecimalField(
                    controller: p.grams,
                    label: s.amount,
                    suffix: _unit,
                  ),
                ),
                IconButton(
                  tooltip: s.removePortion,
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
              label: Text(s.addPortion),
            ),
          ),
          if (problem != null) ProblemText(problem!),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: Text(s.save)),
          if (widget.existing != null) Muted(s.newRevisionNote),
        ],
      ),
    );
  }
}

Future<void> _publish(
  BuildContext context,
  Map<String, Object?> food,
  Map<String, Object?>? existing,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    await ProfileScope.of(context).write('food publish', {
      'food': food,
      'expectedRevision': existing?['revision'] ?? 0,
    });
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(s.savedName('${food['name']}'))),
    );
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
        () => i.portions = foodPortions(
          S.of(context),
          shown['food']! as Map<String, Object?>,
        ),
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
            portions: foodPortions(S.of(context), food),
          ),
        ),
      );
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    }
  }

  Future<void> _save() async {
    final locale = Fmt.of(context).locale;
    final s = S.of(context);
    if (name.text.trim().isEmpty) {
      setState(() => problem = s.nameRecipe);
      return;
    }
    if (ingredients.isEmpty) {
      setState(() => problem = s.addOneIngredient);
      return;
    }
    final components = <Object?>[];
    for (final i in ingredients) {
      final v = parseDecimal(locale, i.amount.text.trim());
      if (v == null) {
        setState(() => problem = s.howMuchGoesIn(i.name));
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
        setState(() => problem = s.batchNeeds);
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
        setState(() => problem = s.portionNeedsWeight);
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
    final saved = S.of(context).savedRecipeFile;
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
          messenger.showSnackBar(SnackBar(content: Text(saved)));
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
    final s = f.s;
    final whole = widget.existing?['whole'] as Map?;
    final portion = widget.existing?['perPortion'] as Map?;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? s.newRecipe : s.recipe),
        actions: [
          if (widget.existing != null) ...[
            IconButton(
              tooltip: s.shareRecipe,
              icon: const Icon(Icons.share),
              onPressed: _share,
            ),
            IconButton(
              tooltip: s.saveRecipeFile,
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
            decoration: InputDecoration(
              labelText: s.name,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Text(s.ingredients),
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
                          label: i.portion == null ? s.amount : s.count,
                          suffix: i.portion == null ? i.unit : null,
                        ),
                      ),
                      IconButton(
                        tooltip: s.removeIngredient,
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
              label: Text(s.addIngredient),
            ),
          ),
          const SizedBox(height: 8),
          Text(s.batchOptional),
          Muted(s.batchNote),
          Row(
            children: [
              Expanded(
                child: DecimalField(
                  controller: finalMass,
                  label: s.cookedWeight,
                  suffix: 'g',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: batchPortions,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: s.portions),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(s.namedPortionsOptional),
          Muted(s.namedPortionsNote),
          for (final (i, p) in portions.indexed)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: p.name,
                    decoration: InputDecoration(labelText: s.name),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DecimalField(
                    controller: p.grams,
                    label: s.weight,
                    suffix: 'g',
                  ),
                ),
                IconButton(
                  tooltip: s.removePortion,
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
              label: Text(s.addPortion),
            ),
          ),
          if (whole != null)
            SectionCard(
              title: s.nutrition,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.wholeNutrition(_nutrition(f, whole))),
                  if (portion != null)
                    Text(s.portionNutrition(_nutrition(f, portion))),
                  Muted(s.nutritionNote),
                ],
              ),
            ),
          if (problem != null) ProblemText(problem!),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: Text(s.save)),
        ],
      ),
    );
  }

  static String _nutrition(Fmt f, Map n) {
    final parts = <String>[];
    for (final (id, unit) in foodNutrients.where(
      (n) => const {'energy', 'protein', 'carbohydrate', 'fat'}.contains(n.$1),
    )) {
      final v = at(n, ['nutrients', id]) as Map?;
      if (v == null || v['value'] == null) continue;
      final partial = v['status'] == 'partial' ? f.s.partialSuffix : '';
      parts.add(
        id == 'energy'
            ? '${f.number(v['value'], digits: 0)} kcal$partial'
            : '${f.s.nutrientInText(id)} '
                  '${f.number(v['value'])} $unit$partial',
      );
    }
    return parts.isEmpty ? f.s.unknown : parts.join(' · ');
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
    final s = S.of(context);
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
            decoration: InputDecoration(
              labelText: s.searchFoods,
              prefixIcon: const Icon(Icons.search),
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
                      f['kind'] == 'composite'
                          ? s.yourRecipeLower
                          : s.yourFoodLower,
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      FoodChoice.own('${f['id']}', '${f['name']}'),
                    ),
                  ),
                for (final c in shipped)
                  ListTile(
                    title: Text(c.name),
                    subtitle: Text(datasetSubtitle(s, c)),
                    onTap: () => Navigator.pop(context, c),
                  ),
                if (mine.isEmpty && shipped.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Muted(
                      query.trim().length < 2
                          ? s.typeTwoLettersDatabase
                          : s.noMatches,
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
  final unreachable = S.of(context).openFoodFactsUnreachable;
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
          e.code == 'io' || e.code == 'storage' ? unreachable : e.message,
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
      setState(() => problem = S.of(context).barcodeDigits);
      return;
    }
    Navigator.pop(context, digits);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.lookUpBarcode),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.barcode),
            onSubmitted: (_) => _done(),
          ),
          if (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final scanned = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => const BarcodeScanScreen(),
                    ),
                  );
                  if (scanned == null || !mounted) return;
                  code.text = scanned;
                  _done();
                },
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(s.scanWithCamera),
              ),
            ),
          const SizedBox(height: 8),
          Muted(s.barcodePrivacy),
          if (problem != null) ProblemText(problem!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(s.lookUp)),
      ],
    );
  }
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
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.scanBarcode)),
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
                      ? s.cameraDenied
                      : s.cameraFailed,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                s.pointCamera,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
