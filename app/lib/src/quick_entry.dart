import 'dart:async';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'label_photo.dart' show foodFromLabelPhoto;
import 'my_foods.dart' show lookUpBarcode;
import 'profile.dart';
import 'session.dart' show parseDecimal;
import 'sleep.dart' show SleepSheet;
import 'widgets.dart';

/// Opens the quick-add menu (design A's "+" on Today).
Future<void> showQuickAdd(BuildContext context, {DateTime? clock}) {
  final s = S.of(context);
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, label, open) in [
              (
                Icons.monitor_weight_outlined,
                s.weighIn,
                () => showWeighIn(context, clock: clock),
              ),
              (
                Icons.restaurant_outlined,
                s.tabFood,
                () => openFoodEntry(context, clock: clock),
              ),
              (
                Icons.bolt_outlined,
                s.quickKcal,
                () => showQuickEnergy(context, clock: clock),
              ),
              (
                Icons.bedtime_outlined,
                s.areaSleep,
                () => showSleepEntry(context, clock: clock),
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.pop(sheet);
                  open();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// `yyyymmdd-hhmmss` for record ids.
String stamp(DateTime t) =>
    '${t.year}${_two(t.month)}${_two(t.day)}-'
    '${_two(t.hour)}${_two(t.minute)}${_two(t.second)}';
String _two(int v) => v.toString().padLeft(2, '0');

/// A record id for an entry at [t]. Entry times are chosen to the minute, so
/// the stamp alone would make two entries at the same time collide.
String entryId(String prefix, DateTime t) =>
    '$prefix-${stamp(t)}-${DateTime.now().microsecondsSinceEpoch}';

/// Runs [write]; on success closes the sheet and confirms, otherwise shows
/// the command's message and keeps the input.
Future<void> saveAndClose(
  BuildContext context,
  String done,
  Future<void> Function(ProfileClient profile) write,
) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await write(profile);
    if (context.mounted) Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(done)));
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Common sheet frame with a title and a primary action.
final class EntrySheet extends StatelessWidget {
  const EntrySheet({
    super.key,
    required this.title,
    required this.children,
    required this.action,
    required this.onAction,
  });
  final String title;
  final List<Widget> children;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      16 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          ...children,
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: onAction, child: Text(action)),
          ),
        ],
      ),
    ),
  );
}

/// A time-of-day row that opens the platform time picker.
final class TimeRow extends StatelessWidget {
  const TimeRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(
      '${_two(value.hour)}:${_two(value.minute)}',
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    ),
    onTap: () async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(value),
      );
      if (picked != null) {
        onChanged(
          DateTime(
            value.year,
            value.month,
            value.day,
            picked.hour,
            picked.minute,
          ),
        );
      }
    },
  );
}

/// The diary day an entry goes to: today by default (by the time and the
/// day start), or a chosen day.
final class DayRow extends StatelessWidget {
  const DayRow({
    super.key,
    required this.value,
    required this.today,
    required this.onChanged,
  });

  /// The chosen day, or null for "today".
  final DateTime? value;
  final DateTime today;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final d = value;
    final isToday =
        d == null ||
        (d.year == today.year && d.month == today.month && d.day == today.day);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(S.of(context).day),
      trailing: Text(
        isToday ? S.of(context).tabToday : Fmt.of(context).longDate(d),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: d ?? today,
          firstDate: DateTime(2000),
          lastDate: today,
        );
        if (picked == null) return;
        onChanged(
          picked.year == today.year &&
                  picked.month == today.month &&
                  picked.day == today.day
              ? null
              : picked,
        );
      },
    );
  }
}

/// [time]'s clock time on [day].
DateTime onDay(DateTime day, DateTime time) =>
    DateTime(day.year, day.month, day.day, time.hour, time.minute);

final class DecimalField extends StatelessWidget {
  const DecimalField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.helper,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? helper;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

/// A whole-number field styled like [DecimalField] (outlined, same spacing),
/// so counts never look like free-text notes.
final class CountField extends StatelessWidget {
  const CountField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
  });
  final TextEditingController controller;
  final String label;
  final String? helper;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

// ---------------------------------------------------------------- weigh-in

Future<void> showWeighIn(BuildContext context, {DateTime? clock}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WeighIn(now: clock ?? DateTime.now()),
    );

final class _WeighIn extends StatefulWidget {
  const _WeighIn({required this.now});
  final DateTime now;

  @override
  State<_WeighIn> createState() => _WeighInState();
}

final class _WeighInState extends State<_WeighIn> {
  final mass = TextEditingController();
  String unit = 'kg';
  late DateTime at = widget.now;
  String? problem;

  @override
  void dispose() {
    mass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.weighIn,
      action: s.save,
      onAction: () {
        final value = parseDecimal(Fmt.of(context).locale, mass.text.trim());
        if (value == null) {
          setState(() => problem = s.enterWeight);
          return;
        }
        saveAndClose(
          context,
          s.weighInSaved,
          (p) => p.write('mass record', {
            'measurement': {
              'id': 'mass-${stamp(at)}',
              'context': 'health',
              'observedAt': isoInstant(at),
              'mass': {'value': value, 'unit': unit},
            },
          }),
        );
      },
      children: [
        DecimalField(
          controller: mass,
          label: s.weight,
          suffix: unit,
          autofocus: true,
        ),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'kg', label: Text('kg')),
            ButtonSegment(value: 'lb', label: Text('lb')),
          ],
          selected: {unit},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => unit = s.single),
        ),
        TimeRow(
          label: s.time,
          value: at,
          onChanged: (t) => setState(() => at = t),
        ),
        Muted(s.healthMassNote),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

final class ProblemText extends StatelessWidget {
  const ProblemText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

// ------------------------------------------------------------------- sleep

Future<void> showSleepEntry(BuildContext context, {DateTime? clock}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SleepSheet(now: clock ?? DateTime.now()),
    );

// --------------------------------------------------------------- quick kcal

Future<void> showQuickEnergy(
  BuildContext context, {
  DateTime? clock,
  DateTime? day,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _QuickEnergy(now: clock ?? DateTime.now(), day: day),
);

/// A meal label suggested from the time of day; always editable.
String mealFor(DateTime t) {
  final m = t.hour * 60 + t.minute;
  if (m >= 4 * 60 && m < 10 * 60 + 30) return 'breakfast';
  if (m >= 11 * 60 && m < 14 * 60 + 30) return 'lunch';
  if (m >= 17 * 60 && m < 21 * 60) return 'dinner';
  return 'snack';
}

const _meals = ['breakfast', 'lunch', 'dinner', 'snack'];

final class MealChips extends StatelessWidget {
  const MealChips({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final m in _meals)
        ChoiceChip(
          label: Text(S.of(context).meal(m)),
          selected: value == m,
          onSelected: (_) => onChanged(m),
        ),
    ],
  );
}

final class _QuickEnergy extends StatefulWidget {
  const _QuickEnergy({required this.now, this.day});
  final DateTime now;
  final DateTime? day;

  @override
  State<_QuickEnergy> createState() => _QuickEnergyState();
}

final class _QuickEnergyState extends State<_QuickEnergy> {
  final fields = {
    for (final id in ['energy', 'protein', 'carbohydrate', 'fat'])
      id: TextEditingController(),
  };
  final name = TextEditingController();
  late DateTime? day = widget.day;
  late DateTime at = day == null ? widget.now : onDay(day!, widget.now);
  late String meal = mealFor(widget.now);
  String? problem;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.quickKcal,
      action: s.add,
      onAction: () {
        final locale = Fmt.of(context).locale;
        final quick = <String, Object?>{};
        for (final MapEntry(:key, :value) in fields.entries) {
          if (value.text.trim().isEmpty) continue;
          final parsed = parseDecimal(locale, value.text.trim());
          if (parsed == null) {
            setState(() => problem = s.notANumber(s.nutrient(key)));
            return;
          }
          quick[key] = {
            'value': parsed,
            'unit': key == 'energy' ? 'kcal' : 'g',
          };
        }
        if (!quick.containsKey('energy')) {
          setState(() => problem = s.enterEnergy);
          return;
        }
        saveAndClose(
          context,
          s.addedToDiary,
          (p) => p.write('diary add', {
            'entry': {
              'id': entryId('food', at),
              'at': isoInstant(at),
              if (day != null) 'date': isoDate(day!),
              'meal': meal,
              'quick': quick,
              if (name.text.trim() case final n when n.isNotEmpty) 'name': n,
            },
          }),
        );
      },
      children: [
        DecimalField(
          controller: fields['energy']!,
          label: s.energy,
          suffix: 'kcal',
          autofocus: true,
        ),
        Row(
          children: [
            for (final (id, label) in [
              ('protein', s.nutrient('protein')),
              ('carbohydrate', s.carbsShort),
              ('fat', s.nutrient('fat')),
            ]) ...[
              Expanded(
                child: DecimalField(
                  controller: fields[id]!,
                  label: label,
                  suffix: 'g',
                ),
              ),
              if (id != 'fat') const SizedBox(width: 8),
            ],
          ],
        ),
        Muted(s.macroHint),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('quick-name'),
          controller: name,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: s.whatWasIt,
            border: const OutlineInputBorder(),
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        MealChips(value: meal, onChanged: (m) => setState(() => meal = m)),
        DayRow(
          value: day,
          today: widget.now,
          onChanged: (d) => setState(() {
            day = d;
            at = onDay(d ?? widget.now, at);
          }),
        ),
        TimeRow(
          label: s.time,
          value: at,
          onChanged: (t) => setState(() => at = t),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

// --------------------------------------------------------------------- food

/// The shipped food dataset, copied from the app bundle on first use (the
/// commands read a file path).
Future<String> datasetPath() async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}/slv.json.gz');
  final bytes = await rootBundle.load('assets/slv-food-dataset.bin');
  if (!await file.exists() || await file.length() != bytes.lengthInBytes) {
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
  }
  return file.path;
}

/// Where the food dataset file comes from; tests point it elsewhere.
Future<String> Function() foodDataset = datasetPath;

/// Opens Add food; with [day] (not today) the food goes to that day.
Future<void> openFoodEntry(
  BuildContext context, {
  DateTime? clock,
  DateTime? day,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => FoodEntryScreen(
      now: clock ?? DateTime.now(),
      day: day,
      dataset: foodDataset,
    ),
  ),
);

/// A found food: one of the profile's own, or a dataset food to adopt.
final class FoodChoice {
  FoodChoice.own(this.id, this.name) : number = null, english = null;
  FoodChoice.dataset(int this.number, this.name, this.english) : id = null;
  final String? id;
  final int? number;
  final String name;
  final String? english;
}

final class FoodEntryScreen extends StatefulWidget {
  const FoodEntryScreen({
    super.key,
    required this.now,
    this.day,
    required this.dataset,
  });
  final DateTime now;

  /// The diary day to log to, or null for today.
  final DateTime? day;
  final Future<String> Function() dataset;

  @override
  State<FoodEntryScreen> createState() => _FoodEntryScreenState();
}

final class _FoodEntryScreenState extends State<FoodEntryScreen> {
  final query = TextEditingController();
  List<Map<String, Object?>> own = const [];
  List<FoodChoice> found = const [];
  Timer? _debounce;
  int _search = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (own.isEmpty) _loadOwn();
  }

  Future<void> _loadOwn() async {
    final list = await ProfileScope.of(context)
        .call<List<Object?>>('food list');
    if (!mounted) return;
    setState(() => own = list.cast<Map<String, Object?>>());
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    query.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _run);
  }

  Future<void> _run() async {
    final text = query.text.trim();
    final search = ++_search;
    final lower = text.toLowerCase();
    final mine = [
      for (final f in own)
        if (f['archived'] != true &&
            (lower.isEmpty ||
                foldDiacritics('${f['name']}'.toLowerCase())
                    .contains(foldDiacritics(lower))))
          FoodChoice.own('${f['id']}', '${f['name']}'),
    ];
    var shipped = <FoodChoice>[];
    if (text.length >= 2) {
      final result = await ProfileScope.of(context).pure<Map<String, Object?>>(
        'food dataset-search',
        {'dataset': await widget.dataset(), 'query': text, 'limit': 30},
      );
      shipped = [
        for (final r in (result['results'] as List).cast<Map>())
          FoodChoice.dataset(
            r['number']! as int,
            '${r['name']}',
            r['english'] as String?,
          ),
      ];
    }
    if (mounted && search == _search) {
      setState(() => found = [...mine, ...shipped]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.day == null
              ? s.addFood
              : s.addFoodOn(Fmt.of(context).longDate(widget.day!)),
        ),
        actions: [
          IconButton(
            tooltip: s.readLabel,
            icon: const Icon(Icons.document_scanner_outlined),
            onPressed: () async {
              await foodFromLabelPhoto(context, own);
              if (mounted) await _loadOwn();
            },
          ),
          IconButton(
            tooltip: s.lookUpBarcode,
            icon: const Icon(Icons.qr_code_2),
            onPressed: () async {
              await lookUpBarcode(context, own);
              if (mounted) await _loadOwn();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: query,
              autofocus: true,
              onChanged: _changed,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.searchFoods,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: found.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Muted(
                      query.text.trim().length < 2
                          ? s.typeTwoLetters
                          : s.noMatches,
                    ),
                  )
                : ListView.builder(
                    itemCount: found.length,
                    itemBuilder: (context, i) {
                      final f = found[i];
                      return ListTile(
                        title: Text(f.name),
                        subtitle: Text(
                          f.id != null ? s.yourFood : datasetSubtitle(s, f),
                        ),
                        onTap: () => _choose(f),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Muted(s.datasetCredit, align: TextAlign.center),
          ),
        ],
      ),
    );
  }

  Future<void> _choose(FoodChoice choice) async {
    final profile = ProfileScope.of(context);
    final Map<String, Object?> food;
    if (choice.id != null) {
      food =
          (await profile.call<Map<String, Object?>>('food show', {
                'foodId': choice.id,
              }))['food']!
              as Map<String, Object?>;
    } else {
      food =
          (await profile.pure<Map<String, Object?>>('food dataset-show', {
                'dataset': await widget.dataset(),
                'number': choice.number,
              }))['food']!
              as Map<String, Object?>;
    }
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FoodAmount(
        choice: choice,
        food: food,
        now: widget.now,
        day: widget.day,
        dataset: widget.dataset,
      ),
    );
    if (saved == true && mounted) Navigator.pop(context);
  }
}

/// The portions a food can be logged in: its declared portions and, for a
/// recipe, one equal batch portion (`portion`) and the whole recipe
/// (`whole`).
List<Map<String, Object?>> foodPortions(S s, Map<String, Object?> food) => [
  for (final p in (food['portions'] as List?) ?? const [])
    p as Map<String, Object?>,
  if (food['kind'] == 'composite') ...[
    if (at(food, ['batch', 'portions']) case final int n)
      {'id': 'portion', 'name': s.batchPortion(n)},
    {'id': 'whole', 'name': s.wholeRecipe},
  ],
];

/// A food database hit: its English name (English only) and number.
String datasetSubtitle(S s, FoodChoice f) => [
  if (s.showEnglishFoodNames && f.english != null) f.english,
  'Livsmedelsverket #${f.number}',
].join(' · ');

final class _FoodAmount extends StatefulWidget {
  const _FoodAmount({
    required this.choice,
    required this.food,
    required this.now,
    this.day,
    required this.dataset,
  });
  final FoodChoice choice;
  final Map<String, Object?> food;
  final DateTime now;
  final DateTime? day;
  final Future<String> Function() dataset;

  @override
  State<_FoodAmount> createState() => _FoodAmountState();
}

final class _FoodAmountState extends State<_FoodAmount> {
  final amount = TextEditingController();
  String? portion;
  late DateTime? day = widget.day;
  late DateTime time = day == null ? widget.now : onDay(day!, widget.now);
  late String meal = mealFor(widget.now);
  String? problem;
  bool busy = false;

  String get _unit => widget.food['basis'] == '100ml' ? 'ml' : 'g';

  List<Map<String, Object?>> get _portions =>
      foodPortions(S.of(context), widget.food);

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final value = parseDecimal(Fmt.of(context).locale, amount.text.trim());
    final s = S.of(context);
    if (value == null) {
      setState(() => problem = s.enterAmount);
      return;
    }
    setState(() => busy = true);
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      var foodId = widget.choice.id;
      if (foodId == null) {
        // Copy the dataset food into the profile; repeated adoption of an
        // unchanged food publishes nothing.
        final adopted = await profile.write<Map<String, Object?>>(
          'food adopt',
          {'dataset': await widget.dataset(), 'number': widget.choice.number},
        );
        foodId = at(adopted, ['food', 'id'])! as String;
      }
      await profile.write('diary add', {
        'entry': {
          'id': entryId('food', time),
          'at': isoInstant(time),
          if (day != null) 'date': isoDate(day!),
          'meal': meal,
          'food': {'id': foodId},
          'amount': portion == null
              ? {'value': value, 'unit': _unit}
              : {'portion': portion, 'count': value},
        },
      });
      if (mounted) Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(content: Text(s.foodAdded(widget.choice.name))),
      );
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
      title: widget.choice.name,
      action: s.add,
      onAction: busy ? null : _add,
      children: [
        DecimalField(
          controller: amount,
          label: portion == null ? s.amount : s.portions,
          suffix: portion == null ? _unit : null,
          autofocus: true,
        ),
        if (_portions.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(_unit),
                selected: portion == null,
                onSelected: (_) => setState(() => portion = null),
              ),
              for (final p in _portions)
                ChoiceChip(
                  label: Text('${p['name'] ?? p['id']}'),
                  selected: portion == p['id'],
                  onSelected: (_) => setState(() => portion = '${p['id']}'),
                ),
            ],
          ),
        const SizedBox(height: 8),
        MealChips(value: meal, onChanged: (m) => setState(() => meal = m)),
        DayRow(
          value: day,
          today: widget.now,
          onChanged: (d) => setState(() {
            day = d;
            time = onDay(d ?? widget.now, time);
          }),
        ),
        TimeRow(
          label: s.time,
          value: time,
          onChanged: (t) => setState(() => time = t),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
