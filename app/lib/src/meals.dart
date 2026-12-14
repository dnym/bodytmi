import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'workout_model.dart' show freshId;

/// One meal the diary offers (`diary settings`): the label entries carry,
/// an optional own name and an optional usual time, minutes after midnight.
typedef Meal = ({String id, String? name, int? time});

/// The meals offered when logging, in order of their usual time.
final class MealPlan {
  const MealPlan(this.meals, this.revision);

  /// The meals before `diary settings` has been read.
  static const standard = MealPlan([
    (id: 'breakfast', name: null, time: 450),
    (id: 'lunch', name: null, time: 720),
    (id: 'dinner', name: null, time: 1080),
    (id: 'snack', name: null, time: null),
  ], 0);

  factory MealPlan.fromJson(Map<String, Object?> settings) => MealPlan([
    for (final m in (settings['meals'] as List?) ?? const [])
      (
        id: '${(m as Map)['id']}',
        name: m['name'] as String?,
        time: _minutes(m['time']),
      ),
  ], settings['revision'] as int? ?? 0);

  final List<Meal> meals;
  final int revision;

  static int? _minutes(Object? time) => time is String
      ? int.parse(time.substring(0, 2)) * 60 + int.parse(time.substring(3))
      : null;

  Meal? _meal(String id) {
    for (final m in meals) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// The meal's own name, else the built-in name, else the label itself.
  String name(S s, String id) => _meal(id)?.name ?? s.meal(id);

  /// The usual time of [id], minutes after midnight, if it has one.
  int? timeOf(String id) => _meal(id)?.time;

  /// The meal suggested at [t]: the one whose usual time is nearest within
  /// two hours, else the first meal without a usual time.
  String suggest(DateTime t) {
    final now = t.hour * 60 + t.minute;
    Meal? nearest;
    for (final m in meals) {
      if (m.time == null) continue;
      if (nearest == null ||
          (m.time! - now).abs() < (nearest.time! - now).abs()) {
        nearest = m;
      }
    }
    if (nearest != null && (nearest.time! - now).abs() <= 120) {
      return nearest.id;
    }
    for (final m in meals) {
      if (m.time == null) return m.id;
    }
    return (nearest ?? meals.first).id;
  }
}

/// The profile's meals; read when the app opens and when meals are edited.
final mealPlan = ValueNotifier<MealPlan>(MealPlan.standard);

Future<void> loadMeals(ProfileClient profile) async {
  try {
    mealPlan.value = MealPlan.fromJson(
      await profile.call<Map<String, Object?>>('diary settings'),
    );
  } on BodyTmiException {
    // Keep what is shown; the next read tries again.
  }
}

/// A meal label suggested from the time of day; always editable.
String mealFor(DateTime t) => mealPlan.value.suggest(t);

/// The display name of a meal label.
String mealName(S s, String id) => mealPlan.value.name(s, id);

String _clock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// The time an entry gets when [meal] is chosen for diary day [date]: the
/// time of what is already logged for that meal that day, else the meal's
/// usual time, else [at] unchanged. The date of [at] is kept.
Future<DateTime> timeForMeal(
  ProfileClient profile,
  String meal,
  DateTime at,
  String date, {
  String? exceptId,
}) async {
  DateTime on(int hour, int minute) =>
      DateTime(at.year, at.month, at.day, hour, minute);
  try {
    final day = await profile.call<Map<String, Object?>>('diary day', {
      'date': date,
    });
    DateTime? logged;
    for (final e in (day['entries'] as List?) ?? const []) {
      final entry = (e as Map)['entry'] as Map;
      if (entry['meal'] != meal || entry['id'] == exceptId) continue;
      final t = DateTime.parse('${entry['at']}').toLocal();
      if (logged == null || t.isAfter(logged)) logged = t;
    }
    if (logged != null) return on(logged.hour, logged.minute);
  } on BodyTmiException {
    // Fall back to the usual time.
  }
  final usual = mealPlan.value.timeOf(meal);
  return usual == null ? at : on(usual ~/ 60, usual % 60);
}

/// The meals to choose from, and a button to edit them.
final class MealChips extends StatefulWidget {
  const MealChips({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<MealChips> createState() => _MealChipsState();
}

final class _MealChipsState extends State<MealChips> {
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    loadMeals(ProfileScope.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ValueListenableBuilder<MealPlan>(
      valueListenable: mealPlan,
      builder: (context, plan, _) => Wrap(
        spacing: 8,
        children: [
          for (final id in [
            for (final m in plan.meals) m.id,
            // A label no longer among the meals stays selectable.
            if (widget.value.isNotEmpty &&
                !plan.meals.any((m) => m.id == widget.value))
              widget.value,
          ])
            ChoiceChip(
              label: Text(plan.name(s, id)),
              selected: widget.value == id,
              onSelected: (_) => widget.onChanged(id),
            ),
          ActionChip(
            tooltip: s.editMeals,
            label: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => MealsSheet(plan: plan),
            ),
          ),
        ],
      ),
    );
  }
}

/// Edits the meals: names and usual times. Saved in order of time, meals
/// without a time last.
final class MealsSheet extends StatefulWidget {
  const MealsSheet({super.key, required this.plan});
  final MealPlan plan;

  @override
  State<MealsSheet> createState() => _MealsSheetState();
}

final class _MealRow {
  _MealRow(this.id, String name, this.time)
    : name = TextEditingController(text: name);
  final String? id;
  final TextEditingController name;
  int? time;
}

final class _MealsSheetState extends State<MealsSheet> {
  List<_MealRow>? rows;
  String? problem;
  bool busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = S.of(context);
    rows ??= [
      for (final m in widget.plan.meals)
        _MealRow(m.id, m.name ?? s.meal(m.id), m.time),
    ];
  }

  @override
  void dispose() {
    for (final r in rows ?? const <_MealRow>[]) {
      r.name.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(_MealRow row) async {
    final t = row.time ?? 12 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: t ~/ 60, minute: t % 60),
    );
    if (picked != null) {
      setState(() => row.time = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final rows = this.rows!;
    if (rows.any((r) => r.name.text.trim().isEmpty)) {
      setState(() => problem = s.mealNameHint);
      return;
    }
    final taken = {for (final r in rows) ?r.id};
    final meals = <Meal>[];
    for (final r in rows) {
      final name = r.name.text.trim();
      final id = r.id ?? freshId(name, taken, fallback: 'meal');
      taken.add(id);
      meals.add((
        id: id,
        // A built-in meal left with its own name stays translated.
        name: r.id != null && name == s.meal(id) ? null : name,
        time: r.time,
      ));
    }
    final sorted = [
      ...meals.where((m) => m.time != null).toList()
        ..sort((a, b) => a.time!.compareTo(b.time!)),
      ...meals.where((m) => m.time == null),
    ];
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      await profile.write('diary set-meals', <String, Object?>{
        'meals': [
          for (final m in sorted)
            <String, Object?>{
              'id': m.id,
              if (m.name != null) 'name': m.name,
              if (m.time != null) 'time': _clock(m.time!),
            },
        ],
        'expectedRevision': widget.plan.revision,
      });
      await loadMeals(profile);
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.mealsSaved)));
    } on BodyTmiException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final rows = this.rows!;
    return EntrySheet(
      title: s.editMeals,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(s.mealsHint),
        ),
        for (final (i, r) in rows.indexed) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('meal-name-$i'),
                  controller: r.name,
                  maxLength: 64,
                  decoration: InputDecoration(
                    labelText: s.name,
                    border: const OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
              IconButton(
                tooltip: s.remove,
                onPressed: rows.length == 1
                    ? null
                    : () => setState(() => rows.removeAt(i).name.dispose()),
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
          Row(
            children: [
              TextButton.icon(
                key: ValueKey('meal-time-$i'),
                onPressed: () => _pick(r),
                icon: const Icon(Icons.schedule),
                label: Text(
                  r.time == null
                      ? s.noUsualTime
                      : '${s.usualTime} ${_clock(r.time!)}',
                ),
              ),
              if (r.time != null)
                IconButton(
                  tooltip: s.clearTime,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => r.time = null),
                  icon: const Icon(Icons.close, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 4),
        ],
        if (rows.length < 16)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add-meal'),
              onPressed: () =>
                  setState(() => rows.add(_MealRow(null, '', null))),
              icon: const Icon(Icons.add),
              label: Text(s.addMeal),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
