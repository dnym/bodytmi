import 'dart:async';
import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:bodytmi_locale/bodytmi_locale.dart'
    show PresentationLocale, formatNumber;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'diary_edit.dart' show editDiaryEntry;
import 'format.dart';
import 'l10n/strings.dart';
import 'label_photo.dart' show foodFromLabelPhoto;
import 'meals.dart';
import 'my_foods.dart' show lookUpBarcode;
import 'profile.dart';
import 'session.dart' show parseDecimal;
import 'sleep.dart' show SleepSheet;
import 'widgets.dart';
import 'workout_model.dart' show freshId;

export 'meals.dart';

part 'food_log.dart';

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
    this.focusNode,
  });
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? helper;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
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
  String? meal,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) =>
      _QuickEnergy(now: clock ?? DateTime.now(), day: day, meal: meal),
);

final class _QuickEnergy extends StatefulWidget {
  const _QuickEnergy({required this.now, this.day, this.meal});
  final DateTime now;
  final DateTime? day;
  final String? meal;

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
  late String meal = widget.meal ?? mealFor(widget.now);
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
    if (widget.meal case final m? when m != mealFor(widget.now)) _chooseMeal(m);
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
///
/// [meal] is the meal to log to, else the one usual at this time.
Future<void> openFoodEntry(
  BuildContext context, {
  DateTime? clock,
  DateTime? day,
  String? meal,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => FoodEntryScreen(
      now: clock ?? DateTime.now(),
      day: day,
      meal: meal,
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

/// A logged or suggested amount: `35 g`, `2 × dl`, `1 × Whole recipe`.
/// [portionName] is the portion's own name, when it has one.
String amountText(Fmt f, Object? amount, Object? portionName) {
  if (amount is! Map) return '';
  if (amount['portion'] case final p?) {
    final name = switch (p) {
      'whole' => f.s.wholeRecipe,
      'portion' => f.s.portion,
      _ => '${portionName ?? p}',
    };
    return '${f.number(amount['count'])} × $name';
  }
  return f.quantity(amount['entered'] ?? amount, digits: 2);
}

/// A food database hit: its English name (English only) and number.
String datasetSubtitle(S s, FoodChoice f) => [
  if (s.showEnglishFoodNames && f.english != null) f.english,
  'Livsmedelsverket #${f.number}',
].join(' · ');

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
