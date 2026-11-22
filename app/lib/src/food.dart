import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:material_ui/material_ui.dart';

import 'diary_edit.dart';
import 'format.dart';
import 'my_foods.dart';
import 'profile.dart';
import 'quick_entry.dart' show MealChips, stamp;
import 'today.dart' show FoodSummary;
import 'widgets.dart';

/// A meal copied in the Food tab, kept while the app runs, to paste into
/// another meal or day.
final copiedMeal = ValueNotifier<CopiedMeal?>(null);

typedef CopiedMeal = ({String date, String meal, int count});

String _mealName(String meal) =>
    meal.isEmpty ? meal : '${meal[0].toUpperCase()}${meal.substring(1)}';

/// The Food tab: one diary day with its budget, entries by meal.
final class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, this.clock, required this.dayOffset});
  final DateTime? clock;

  /// Days from today; shared with the Add food button.
  final ValueNotifier<int> dayOffset;

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

final class _FoodScreenState extends State<FoodScreen> {
  int get dayOffset => widget.dayOffset.value;
  set dayOffset(int v) => widget.dayOffset.value = v;

  @override
  void initState() {
    super.initState();
    widget.dayOffset.addListener(_changed);
    copiedMeal.addListener(_changed);
  }

  @override
  void dispose() {
    widget.dayOffset.removeListener(_changed);
    copiedMeal.removeListener(_changed);
    super.dispose();
  }

  String _copiedLabel(Fmt f, CopiedMeal c) =>
      '${_mealName(c.meal)}, ${f.shortDate(c.date)} '
      '(${c.count} item${c.count == 1 ? '' : 's'})';

  /// Copy this meal, or paste the copied one into it.
  Future<void> _mealMenu(String meal, int count) async {
    final f = Fmt.of(context);
    final copied = copiedMeal.value;
    final date = isoDate(_day);
    final canPaste =
        copied != null && !(copied.date == date && copied.meal == meal);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text('Copy ${_mealName(meal)}'),
              subtitle: Text('$count item${count == 1 ? '' : 's'}'),
              onTap: () => Navigator.pop(sheet, 'copy'),
            ),
            if (canPaste)
              ListTile(
                leading: const Icon(Icons.content_paste),
                title: Text('Paste into ${_mealName(meal)}'),
                subtitle: Text(_copiedLabel(f, copied)),
                onTap: () => Navigator.pop(sheet, 'paste'),
              ),
          ],
        ),
      ),
    );
    if (action == 'copy') {
      copiedMeal.value = (date: date, meal: meal, count: count);
    } else if (action == 'paste') {
      await _paste(meal);
    }
  }

  /// Asks which meal to paste the copied meal into.
  Future<void> _pasteInto() async {
    final copied = copiedMeal.value;
    if (copied == null) return;
    var meal = copied.meal;
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, set) => AlertDialog(
          title: const Text('Paste into'),
          content: MealChips(
            value: meal,
            onChanged: (m) => set(() => meal = m),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, meal),
              child: const Text('Paste'),
            ),
          ],
        ),
      ),
    );
    if (chosen != null) await _paste(chosen);
  }

  Future<void> _paste(String meal) async {
    final copied = copiedMeal.value!;
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final added = await profile.write<List<Object?>>('diary repeat', {
        'from': copied.date,
        'to': isoDate(_day),
        'meal': copied.meal,
        'toMeal': meal,
        'idPrefix': 'food-${stamp(DateTime.now())}',
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Pasted ${added.length} item${added.length == 1 ? '' : 's'} '
            'into ${_mealName(meal)}.',
          ),
        ),
      );
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _changed() => setState(() {});

  DateTime get _day {
    final now = widget.clock ?? DateTime.now();
    return DateTime(now.year, now.month, now.day + dayOffset);
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous day',
                onPressed: () => setState(() => dayOffset--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  dayOffset == 0 ? 'Today' : f.longDate(_day),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                onPressed: dayOffset >= 0
                    ? null
                    : () => setState(() => dayOffset++),
                icon: const Icon(Icons.chevron_right),
              ),
              if (dayOffset != 0)
                TextButton(
                  onPressed: () => setState(() => dayOffset = 0),
                  child: const Text('Today'),
                ),
            ],
          ),
        ),
        Expanded(
          child: ProfileLoader<Map<String, Object?>>(
            key: ValueKey(dayOffset),
            load: (p) => p.call('diary day', {'date': isoDate(_day)}),
            builder: (context, diary) {
              final meals = <String, List<Map<String, Object?>>>{};
              for (final e in (diary['entries'] as List?) ?? const []) {
                final meal = '${at(e, ['entry', 'meal']) ?? 'Other'}';
                meals
                    .putIfAbsent(meal, () => [])
                    .add(e as Map<String, Object?>);
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => openMyFoods(context),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('My foods & recipes'),
                    ),
                  ),
                  SectionCard(
                    title:
                        at(diary, ['budget', 'dayType', 'name']) as String? ??
                        'Totals',
                    trailing: Pill(
                      '${diary['status']}',
                      warn: diary['status'] != 'complete',
                    ),
                    child: FoodSummary(
                      diary: diary,
                      energy: at(diary, [
                        'budget',
                        'goals',
                        'energy',
                      ]) as Map<String, Object?>?,
                    ),
                  ),
                  if (copiedMeal.value case final copied?)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.content_paste),
                        title: Text('Copied: ${_copiedLabel(f, copied)}'),
                        subtitle: const Text(
                          'Paste it into a meal of this day.',
                        ),
                        onTap: _pasteInto,
                        trailing: IconButton(
                          tooltip: 'Forget the copied meal',
                          icon: const Icon(Icons.close),
                          onPressed: () => copiedMeal.value = null,
                        ),
                      ),
                    ),
                  if (meals.isEmpty)
                    GestureDetector(
                      onLongPress: _pasteInto,
                      child: const SectionCard(
                        child: EmptyNote('Nothing logged.'),
                      ),
                    ),
                  for (final MapEntry(key: meal, value: entries)
                      in meals.entries)
                    GestureDetector(
                      onLongPress: meal == 'Other'
                          ? null
                          : () => _mealMenu(meal, entries.length),
                      child: SectionCard(
                        title:
                            '$meal · ${f.clock(at(entries.first, ['entry', 'at']))}',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Muted(
                              '${f.number(entries.fold<double>(0, (a, e) => a + (double.tryParse('${at(e, ['nutrition', 'nutrients', 'energy', 'value'])}') ?? 0)), digits: 0)} kcal',
                            ),
                            if (meal != 'Other')
                              IconButton(
                                tooltip: 'Copy or paste $meal',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    _mealMenu(meal, entries.length),
                                icon: const Icon(Icons.more_vert),
                              ),
                          ],
                        ),
                        child: Column(
                          children: [
                            for (final e in entries)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => editDiaryEntry(context, e),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${e['foodName'] ?? 'Quick entry'}',
                                            ),
                                            Muted(_amount(f, at(e, ['entry']))),
                                          ],
                                        ),
                                      ),
                                      Muted(
                                        f.number(
                                          at(e, [
                                            'nutrition',
                                            'nutrients',
                                            'energy',
                                            'value',
                                          ]),
                                          digits: 0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  static String _amount(Fmt f, Object? entry) {
    final amount = at(entry, ['amount']);
    if (amount is! Map) return '';
    if (amount['portion'] != null) {
      return '${f.number(amount['count'])} × ${amount['portion']}';
    }
    final entered = amount['entered'] ?? amount;
    return f.quantity(entered, digits: 2);
  }
}
