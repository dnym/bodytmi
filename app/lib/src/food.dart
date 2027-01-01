import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:material_ui/material_ui.dart';

import 'diary_edit.dart';
import 'format.dart';
import 'l10n/strings.dart';
import 'my_foods.dart';
import 'profile.dart';
import 'quick_entry.dart'
    show MealChips, amountText, mealName, mealPlan, openFoodEntry, stamp;
import 'today.dart' show FoodSummary;
import 'water.dart';
import 'widgets.dart';

/// A meal copied in the Food tab, kept while the app runs, to paste into
/// another meal or day.
final copiedMeal = ValueNotifier<CopiedMeal?>(null);

typedef CopiedMeal = ({String date, String meal, int count});

/// The Food tab: one diary day with its budget, entries by meal.
final class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, this.clock, required this.dayOffset});
  final DateTime? clock;

  /// Days from today; shared with the Log food button.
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
    mealPlan.addListener(_changed);
  }

  @override
  void dispose() {
    widget.dayOffset.removeListener(_changed);
    copiedMeal.removeListener(_changed);
    mealPlan.removeListener(_changed);
    super.dispose();
  }

  String _copiedLabel(Fmt f, CopiedMeal c) =>
      '${mealName(f.s, c.meal)}, ${f.shortDate(c.date)} (${f.s.items(c.count)})';

  /// Copy this meal, or paste the copied one into it.
  Future<void> _mealMenu(String meal, int count) async {
    final f = Fmt.of(context);
    final s = f.s;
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
              title: Text(s.copyMeal(mealName(s, meal))),
              subtitle: Text(s.items(count)),
              onTap: () => Navigator.pop(sheet, 'copy'),
            ),
            if (canPaste)
              ListTile(
                leading: const Icon(Icons.content_paste),
                title: Text(s.pasteIntoMeal(mealName(s, meal))),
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
    final s = S.of(context);
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, set) => AlertDialog(
          title: Text(s.pasteInto),
          content: MealChips(
            value: meal,
            onChanged: (m) => set(() => meal = m),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, meal),
              child: Text(s.paste),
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
    final s = S.of(context);
    try {
      final added = await profile.write<List<Object?>>('diary repeat', {
        'from': copied.date,
        'to': isoDate(_day),
        'meal': copied.meal,
        'toMeal': meal,
        'idPrefix': 'food-${stamp(DateTime.now())}',
      });
      messenger.showSnackBar(
        SnackBar(content: Text(s.pasted(added.length, mealName(s, meal)))),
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
    final s = f.s;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              IconButton(
                tooltip: s.previousDay,
                onPressed: () => setState(() => dayOffset--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  dayOffset == 0 ? s.tabToday : f.longDate(_day),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: s.nextDay,
                onPressed: dayOffset >= 0
                    ? null
                    : () => setState(() => dayOffset++),
                icon: const Icon(Icons.chevron_right),
              ),
              if (dayOffset != 0)
                TextButton(
                  onPressed: () => setState(() => dayOffset = 0),
                  child: Text(s.tabToday),
                ),
            ],
          ),
        ),
        Expanded(
          // Swipe right for the day before, left for the day after (never
          // past today), like the arrows above.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v > 300) {
                setState(() => dayOffset--);
              } else if (v < -300 && dayOffset < 0) {
                setState(() => dayOffset++);
              }
            },
            child: ProfileLoader<Map<String, Object?>>(
              key: ValueKey(dayOffset),
              load: (p) => p.call('diary day', {'date': isoDate(_day)}),
              builder: (context, diary) {
                final meals = <String, List<Map<String, Object?>>>{};
                for (final e in (diary['entries'] as List?) ?? const []) {
                  // '' collects entries without a meal.
                  final meal = '${at(e, ['entry', 'meal']) ?? ''}';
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
                        label: Text(s.myFoods),
                      ),
                    ),
                    SectionCard(
                      title:
                          at(diary, ['budget', 'dayType', 'name']) as String? ??
                          s.totals,
                      trailing: Pill(
                        s.diaryStatus('${diary['status']}'),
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
                    WaterCard(
                      key: ValueKey('water-${isoDate(_day)}'),
                      day: _day,
                      clock: widget.clock,
                    ),
                    if (copiedMeal.value case final copied?)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.content_paste),
                          title: Text(s.copied(_copiedLabel(f, copied))),
                          subtitle: Text(s.pasteHint),
                          onTap: _pasteInto,
                          trailing: IconButton(
                            tooltip: s.forgetCopied,
                            icon: const Icon(Icons.close),
                            onPressed: () => copiedMeal.value = null,
                          ),
                        ),
                      ),
                    if (meals.isEmpty)
                      GestureDetector(
                        onLongPress: _pasteInto,
                        child: SectionCard(child: EmptyNote(s.nothingLogged)),
                      ),
                    for (final MapEntry(key: meal, value: entries)
                        in meals.entries)
                      GestureDetector(
                        onLongPress: meal.isEmpty
                            ? null
                            : () => _mealMenu(meal, entries.length),
                        child: SectionCard(
                          title:
                              '${meal.isEmpty ? s.tabFood : mealName(s, meal)} · '
                              '${f.clock(at(entries.first, ['entry', 'at']))}',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Muted(
                                '${f.number(entries.fold<double>(0, (a, e) => a + (double.tryParse('${at(e, ['nutrition', 'nutrients', 'energy', 'value'])}') ?? 0)), digits: 0)} kcal',
                              ),
                              if (meal.isNotEmpty)
                                IconButton(
                                  tooltip: s.addTo(
                                    mealName(s, meal).toLowerCase(),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => openFoodEntry(
                                    context,
                                    clock: widget.clock,
                                    day: dayOffset == 0 ? null : _day,
                                    meal: meal,
                                  ),
                                  icon: const Icon(Icons.add),
                                ),
                              if (meal.isNotEmpty)
                                IconButton(
                                  tooltip: s.copyOrPaste(
                                    mealName(s, meal).toLowerCase(),
                                  ),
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
                                                '${e['foodName'] ?? s.quickEntry}',
                                              ),
                                              Muted(
                                                amountText(
                                                  f,
                                                  at(e, ['entry', 'amount']),
                                                  e['portionName'],
                                                ),
                                              ),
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
        ),
      ],
    );
  }
}
