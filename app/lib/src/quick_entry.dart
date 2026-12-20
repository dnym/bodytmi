import 'dart:async';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart' show PresentationLocale;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'label_photo.dart' show foodFromLabelPhoto;
import 'meals.dart';
import 'my_foods.dart' show lookUpBarcode;
import 'profile.dart';
import 'session.dart' show parseDecimal;
import 'sleep.dart' show SleepSheet;
import 'widgets.dart';

export 'meals.dart';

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
    this.tall = false,
  });
  final String title;
  final List<Widget> children;
  final String action;
  final VoidCallback? onAction;

  /// Takes most of the screen whatever it holds, so a form whose fields
  /// come and go does not move under the finger.
  final bool tall;

  @override
  Widget build(BuildContext context) => tall
      ? SizedBox(
          height: MediaQuery.of(context).size.height * 0.9,
          child: _body(context),
        )
      : _body(context);

  Widget _body(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      16 + MediaQuery.of(context).viewInsets.bottom,
    ),
    // The title and the action stay in view; a long form scrolls between
    // them.
    child: Column(
      mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Flexible(
          fit: tall ? FlexFit.tight : FlexFit.loose,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(onPressed: onAction, child: Text(action)),
        ),
      ],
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

  /// The diary day the entry goes to (totals and goals), once loaded.
  Map<String, Object?>? _diary;
  String? _diaryDate;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    for (final c in fields.values) {
      c.addListener(() => setState(() {}));
    }
    _loadDay();
  }

  Future<void> _loadDay() async {
    final date = isoDate(day ?? at);
    if (date == _diaryDate) return;
    _diaryDate = date;
    try {
      final d = await ProfileScope.of(context).call<Map<String, Object?>>(
        'diary day',
        {'date': date, 'nutrients': previewNutrients},
      );
      if (mounted && _diaryDate == date) setState(() => _diary = d);
    } on BodyTmiException {
      if (mounted && _diaryDate == date) setState(() => _diary = null);
    }
  }

  /// Choosing a meal moves the time to that meal's (see [timeForMeal]).
  Future<void> _chooseMeal(String m) async {
    setState(() => meal = m);
    final t = await timeForMeal(
      ProfileScope.of(context),
      m,
      at,
      isoDate(day ?? widget.now),
    );
    if (mounted && meal == m) {
      setState(() => at = t);
      _loadDay();
    }
  }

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
      action: s.log,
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
        if (_diary != null)
          AmountPreview(
            rate: typedNutrients(Fmt.of(context).locale, fields),
            amount: 1,
            diary: _diary,
            unit: '',
            whole: true,
            showAmount: false,
          ),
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
        MealChips(value: meal, onChanged: _chooseMeal),
        DayRow(
          value: day,
          today: widget.now,
          onChanged: (d) {
            setState(() {
              day = d;
              at = onDay(d ?? widget.now, at);
            });
            _loadDay();
          },
        ),
        TimeRow(
          label: s.time,
          value: at,
          onChanged: (t) {
            setState(() => at = t);
            _loadDay();
          },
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

/// Opens Log food; with [day] (not today) the food goes to that day.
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
    Map<String, Object?>? per100;
    Object? cookingWater;
    if (choice.id != null) {
      food =
          (await profile.call<Map<String, Object?>>('food show', {
                'foodId': choice.id,
              }))['food']!
              as Map<String, Object?>;
    } else {
      final shown = await profile.pure<Map<String, Object?>>(
        'food dataset-show',
        {'dataset': await widget.dataset(), 'number': choice.number},
      );
      food = shown['food']! as Map<String, Object?>;
      per100 = (shown['per100g'] ?? shown['per100ml']) as Map<String, Object?>?;
      cookingWater = at(shown, ['cookingWater', 'value']);
    }
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FoodAmount(
        choice: choice,
        food: food,
        per100: per100,
        cookingWaterPer100: double.tryParse('$cookingWater'),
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
    this.per100,
    this.cookingWaterPer100,
    required this.now,
    this.day,
    required this.dataset,
  });

  /// A database food's `cookingWater` grams per 100 g, when it is a dry
  /// starchy food.
  final double? cookingWaterPer100;
  final FoodChoice choice;
  final Map<String, Object?> food;

  /// A database food's nutrition per 100 g or ml (own foods are asked for).
  final Map<String, Object?>? per100;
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

  /// Energy and macros per one gram or millilitre ('' key) or per one of a
  /// portion (its id), for the live preview.
  final _rates = <String, Map<String, double>>{};

  /// Grams of water absorbed in boiling, per one of the same amounts, for
  /// dry starchy foods; [cooked] is the person's choice to add it.
  final _absorbs = <String, double>{};
  bool cooked = false;

  /// The diary day the entry goes to (totals and goals), once loaded.
  Map<String, Object?>? _diary;
  String? _diaryDate;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    amount.addListener(() => setState(() {}));
    _loadRate(null);
    _loadDay();
  }

  static Map<String, double> _perOne(Object? nutrition, double divisor) => {
    for (final id in previewNutrients)
      if (double.tryParse('${at(nutrition, ['nutrients', id, 'value'])}')
          case final v?)
        id: v / divisor,
  };

  Future<void> _loadRate(String? portion) async {
    final key = portion ?? '';
    if (_rates.containsKey(key)) return;
    if (widget.choice.id == null) {
      if (portion == null && widget.per100 != null) {
        _rates[key] = _perOne(widget.per100, 100);
        if (widget.cookingWaterPer100 case final w?) _absorbs[key] = w / 100;
      }
      return;
    }
    try {
      final n = await ProfileScope.of(context)
          .call<Map<String, Object?>>('food nutrition', {
            'food': {'id': widget.choice.id},
            'amount': portion == null
                ? {'value': '100', 'unit': _unit}
                : {'portion': portion, 'count': '1'},
            'nutrients': previewNutrients,
          });
      if (mounted) {
        final divisor = portion == null ? 100.0 : 1.0;
        setState(() {
          _rates[key] = _perOne(n, divisor);
          if (double.tryParse('${at(n, ['cookingWater', 'value'])}')
              case final w?) {
            _absorbs[key] = w / divisor;
          }
        });
      }
    } on BodyTmiException {
      // No preview for this amount; logging still works.
    }
  }

  Future<void> _loadDay() async {
    final date = isoDate(day ?? time);
    if (date == _diaryDate) return;
    _diaryDate = date;
    try {
      final d = await ProfileScope.of(context).call<Map<String, Object?>>(
        'diary day',
        {'date': date, 'nutrients': previewNutrients},
      );
      if (mounted && _diaryDate == date) setState(() => _diary = d);
    } on BodyTmiException {
      if (mounted && _diaryDate == date) setState(() => _diary = null);
    }
  }

  /// Choosing a meal moves the time to that meal's (see [timeForMeal]).
  Future<void> _chooseMeal(String m) async {
    setState(() => meal = m);
    final t = await timeForMeal(
      ProfileScope.of(context),
      m,
      time,
      isoDate(day ?? widget.now),
    );
    if (mounted && meal == m) {
      setState(() => time = t);
      _loadDay();
    }
  }

  String get _unit => widget.food['basis'] == '100ml' ? 'ml' : 'g';

  List<Map<String, Object?>> get _portions =>
      foodPortions(S.of(context), widget.food);

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  /// Water the typed amount would absorb, to the nearest 10 g, or null when
  /// the food is not a dry starchy one or no amount is typed.
  int? get _cookingWater {
    final per = _absorbs[portion ?? ''];
    final typed = double.tryParse(
      parseDecimal(Fmt.of(context).locale, amount.text.trim()) ?? '',
    );
    if (per == null || typed == null || typed <= 0) return null;
    final grams = (per * typed / 10).round() * 10;
    return grams < 10 ? null : grams;
  }

  Future<void> _add() async {
    final value = parseDecimal(Fmt.of(context).locale, amount.text.trim());
    final s = S.of(context);
    final water = cooked ? _cookingWater : null;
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
      if (water != null) {
        // The absorbed water is its own entry: visible and deletable. Water
        // has none of the other label nutrients, so they stay fully known.
        await profile.write('diary add', {
          'entry': {
            'id': entryId('cooking-water', time),
            'at': isoInstant(time),
            if (day != null) 'date': isoDate(day!),
            'meal': meal,
            'name': s.cookingWaterName(widget.choice.name),
            'quick': {
              'energy': {'value': '0', 'unit': 'kcal'},
              for (final id in const [
                'fat',
                'carbohydrate',
                'fibre',
                'protein',
                'salt',
              ])
                id: {'value': '0', 'unit': 'g'},
              'water': {'value': '$water', 'unit': 'g'},
            },
          },
        });
      }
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
      action: s.log,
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
                onSelected: (_) {
                  setState(() => portion = null);
                  _loadRate(null);
                },
              ),
              for (final p in _portions)
                ChoiceChip(
                  label: Text('${p['name'] ?? p['id']}'),
                  selected: portion == p['id'],
                  onSelected: (_) {
                    setState(() => portion = '${p['id']}');
                    _loadRate(portion);
                  },
                ),
            ],
          ),
        if (_rates[portion ?? ''] case final rate?)
          AmountPreview(
            rate: rate,
            amount:
                double.tryParse(
                  parseDecimal(Fmt.of(context).locale, amount.text.trim()) ??
                      '',
                ) ??
                0,
            diary: _diary,
            unit: portion == null
                ? _unit
                : '× ${_portions.firstWhere((p) => p['id'] == portion, orElse: () => {'id': portion})['name'] ?? portion}',
            whole: portion == null,
            onFill: (text) => amount.text = text,
          ),
        if (_cookingWater case final grams?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              key: const ValueKey('cooked-in-water'),
              label: Text(s.cookedInWater(grams)),
              selected: cooked,
              onSelected: (v) => setState(() => cooked = v),
            ),
          ),
        const SizedBox(height: 8),
        MealChips(value: meal, onChanged: _chooseMeal),
        DayRow(
          value: day,
          today: widget.now,
          onChanged: (d) {
            setState(() {
              day = d;
              time = onDay(d ?? widget.now, time);
            });
            _loadDay();
          },
        ),
        TimeRow(
          label: s.time,
          value: time,
          onChanged: (t) {
            setState(() => time = t);
            _loadDay();
          },
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// The numbers typed into quick-entry fields, by nutrient, for the preview;
/// empty and unreadable fields are left out.
Map<String, double> typedNutrients(
  PresentationLocale locale,
  Map<String, TextEditingController> fields,
) => {
  for (final MapEntry(:key, :value) in fields.entries)
    key: ?double.tryParse(parseDecimal(locale, value.text.trim()) ?? ''),
};

/// The nutrients previewed while choosing an amount.
const previewNutrients = ['energy', 'protein', 'carbohydrate', 'fat'];

/// Energy and macros of the amount being entered, the day's totals with it
/// against the day's goals, and buttons that set the amount that reaches a
/// goal. Display arithmetic only: the diary computes what is saved.
final class AmountPreview extends StatelessWidget {
  const AmountPreview({
    super.key,
    required this.rate,
    required this.amount,
    required this.diary,
    required this.unit,
    required this.whole,
    this.onFill,
    this.replaced = const {},
    this.showAmount = true,
  });

  /// Whether the amount's own values get a column; off when the values
  /// are typed directly (quick entries), where only the day is new.
  final bool showAmount;

  /// What the entry being edited already adds to the day's totals, so the
  /// day shows with the new amount in place of the saved one.
  final Map<String, double> replaced;

  /// Per one unit of [amount].
  final Map<String, double> rate;
  final double amount;

  /// `diary day` of the entry's day, or null while unknown.
  final Map<String, Object?>? diary;

  /// Shown after a suggested amount (`g`, `ml`, `× portion`).
  final String unit;

  /// Whether suggested amounts are whole numbers (grams) or tenths.
  final bool whole;

  /// Sets a suggested amount; without it no suggestions are offered.
  final void Function(String amount)? onFill;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    double? number(Object? v) => v == null ? null : double.tryParse('$v');
    final rows = <TableRow>[];
    final fills = <Widget>[];
    for (final id in previewNutrients) {
      final per = rate[id];
      final kcal = id == 'energy';
      final digits = kcal ? 0 : 1;
      final suffix = kcal ? 'kcal' : 'g';
      final now = per == null ? null : per * amount;
      final logged = number(at(diary, ['totals', 'nutrients', id, 'value']));
      final eaten = logged == null && replaced[id] == null
          ? null
          : (logged ?? 0) - (replaced[id] ?? 0);
      final target = number(
        at(diary, ['budget', 'goals', id, 'target', 'value']),
      );
      final goal =
          target ??
          number(at(diary, ['budget', 'goals', id, 'maximum', 'value']));
      final total = diary == null ? null : (eaten ?? 0) + (now ?? 0);
      rows.add(
        TableRow(
          children: [
            Muted(switch (id) {
              'energy' => s.energy,
              'protein' => s.protein,
              'carbohydrate' => s.carbs,
              _ => s.fat,
            }),
            if (showAmount)
              Text(
                now == null ? '—' : '${f.number(now, digits: digits)} $suffix',
                key: ValueKey('this-$id'),
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            Text(
              total == null
                  ? '—'
                  : goal == null
                  ? '${f.number(total, digits: 0)} $suffix'
                  : '${f.number(total, digits: 0)} / '
                        '${f.number(goal, digits: 0)} $suffix',
              key: ValueKey('day-$id'),
              textAlign: TextAlign.end,
            ),
          ],
        ),
      );
      final left = target == null ? null : target - (eaten ?? 0);
      if (onFill != null &&
          left != null &&
          left > 0 &&
          per != null &&
          per > 0) {
        final need = whole
            ? (left / per).ceilToDouble()
            : ((left / per) * 10).ceilToDouble() / 10;
        final text = whole ? need.toStringAsFixed(0) : need.toStringAsFixed(1);
        fills.add(
          ActionChip(
            key: ValueKey('fill-$id'),
            visualDensity: VisualDensity.compact,
            label: Text(
              s.reachTarget(
                s.nutrientInText(id),
                '${f.number(need, digits: 1)} $unit',
              ),
            ),
            onPressed: () => onFill!(text),
          ),
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Table(
            columnWidths: showAmount
                ? const {
                    0: FlexColumnWidth(3),
                    1: FlexColumnWidth(3),
                    2: FlexColumnWidth(4),
                  }
                : const {0: FlexColumnWidth(3), 1: FlexColumnWidth(7)},
            children: [
              TableRow(
                children: [
                  const SizedBox(),
                  if (showAmount) Muted(s.thisAmount, align: TextAlign.end),
                  Muted(s.dayWithThis, align: TextAlign.end),
                ],
              ),
              ...rows,
            ],
          ),
          if (fills.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 8, children: fills),
            ),
        ],
      ),
    );
  }
}
