part of 'quick_entry.dart';

/// Log food: what is usually logged at the chosen meal first, each with its
/// usual amount and a one-tap button. The screen stays open so a meal of
/// several foods takes a few taps; the bar below shows the meal so far.
final class FoodEntryScreen extends StatefulWidget {
  const FoodEntryScreen({
    super.key,
    required this.now,
    this.day,
    this.meal,
    required this.dataset,
  });
  final DateTime now;

  /// The diary day to log to, or null for today.
  final DateTime? day;

  /// The meal to start with, or null for the one usual at [now].
  final String? meal;
  final Future<String> Function() dataset;

  @override
  State<FoodEntryScreen> createState() => _FoodEntryScreenState();
}

final class _FoodEntryScreenState extends State<FoodEntryScreen> {
  final query = TextEditingController();
  final _searchFocus = FocusNode();
  late String meal = widget.meal ?? mealFor(widget.now);
  List<Map<String, Object?>> own = const [];
  List<FoodChoice> found = const [];

  /// `diary suggest` for [meal]. Read when the screen opens and when the
  /// meal changes, not after each log: rows must not move under the finger.
  List<Map<String, Object?>> atMeal = const [], other = const [];
  Map<String, Object?>? lastMeal;

  /// The diary date logged to, and its entries.
  late String date = isoDate(widget.day ?? widget.now);
  List<Map<String, Object?>>? entries;

  /// Logged with one tap during this visit, by meal and row, so the same
  /// button takes it back.
  final _added = <String, Map<String, Object?>>{};
  final _busy = <String>{};

  /// What was just done, shown in the bar below rather than in a snackbar,
  /// which would cover the bar; with a way back when there is one.
  String? _justLogged;
  Future<void> Function()? _undo;
  bool _open = false;
  Timer? _debounce;
  int _search = 0;
  bool _started = false;
  bool _ready = false;

  static const _mealRows = 8, _otherRows = 10;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _start();
  }

  Future<void> _start() async {
    final profile = ProfileScope.of(context);
    if (widget.day == null) {
      // After midnight the evening's diary day goes on.
      final settings = await profile.call<Map<String, Object?>>(
        'diary settings',
      );
      date = diaryDate(
        isoInstant(widget.now),
        dayStart: parseDayStart(settings['dayStart']),
      );
    }
    await Future.wait([_loadOwn(), _loadSuggestions(), _loadDay()]);
    if (!mounted) return;
    setState(() => _ready = true);
    // Nothing to offer yet: searching is the only way on.
    if (own.isEmpty && atMeal.isEmpty && other.isEmpty) {
      _searchFocus.requestFocus();
    }
  }

  Future<void> _loadOwn() async {
    final list = await ProfileScope.of(context)
        .call<List<Object?>>('food list');
    if (!mounted) return;
    setState(() => own = list.cast<Map<String, Object?>>());
    await _run();
  }

  Future<void> _loadSuggestions() async {
    final asked = meal;
    final r = await ProfileScope.of(context).call<Map<String, Object?>>(
      'diary suggest',
      {'date': date, 'meal': asked, 'limit': 200},
    );
    if (!mounted || asked != meal) return;
    setState(() {
      atMeal = (r['atMeal']! as List).cast();
      other = (r['other']! as List).cast();
      lastMeal = r['lastMeal'] as Map<String, Object?>?;
    });
  }

  Future<void> _loadDay() async {
    final d = await ProfileScope.of(context)
        .call<Map<String, Object?>>('diary day', {
          'date': date,
          'nutrients': const ['energy'],
        });
    if (!mounted) return;
    setState(() {
      entries = (d['entries']! as List).cast();
      final now = {
        for (final e in entries!)
          '${at(e, ['entry', 'id'])}': e['entry']! as Map<String, Object?>,
      };
      // Follow edits and removals made through the list below.
      _added.removeWhere((_, e) => !now.containsKey(e['id']));
      _added.updateAll((_, e) => now[e['id']]!);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _run);
  }

  Future<void> _run() async {
    final text = query.text.trim();
    final search = ++_search;
    final wanted = foldDiacritics(text.toLowerCase());
    final mine = [
      for (final f in own)
        if (f['archived'] != true &&
            foldDiacritics('${f['name']}'.toLowerCase()).contains(wanted))
          FoodChoice.own('${f['id']}', '${f['name']}'),
    ];
    final shipped = <FoodChoice>[];
    if (text.length >= 2) {
      final result = await ProfileScope.of(context).pure<Map<String, Object?>>(
        'food dataset-search',
        {'dataset': await widget.dataset(), 'query': text, 'limit': 30},
      );
      // A database food already taken into the profile is offered once, as
      // the profile's own with its portions.
      final taken = {
        for (final f in own)
          if (f['archived'] != true &&
              at(f, ['source', 'dataset']) == result['dataset'])
            at(f, ['source', 'number']): f,
      };
      for (final r in (result['results'] as List).cast<Map>()) {
        final f = taken[r['number']];
        if (f == null) {
          shipped.add(
            FoodChoice.dataset(
              r['number']! as int,
              '${r['name']}',
              r['english'] as String?,
            ),
          );
        } else if (!mine.any((m) => m.id == f['id'])) {
          mine.add(FoodChoice.own('${f['id']}', '${f['name']}'));
        }
      }
    }
    if (mounted && search == _search) {
      setState(() => found = [...mine, ...shipped]);
    }
  }

  void _chooseMeal(String m) {
    if (m == meal) return;
    setState(() {
      meal = m;
      _justLogged = null;
      _undo = null;
      // Never show one meal's foods under another's heading.
      atMeal = other = const [];
      lastMeal = null;
    });
    _guard(_loadSuggestions);
  }

  Future<void> _guard(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Now, or for another meal or day that meal's time (see [timeForMeal]).
  Future<DateTime> _time() async =>
      widget.day == null && meal == mealFor(widget.now)
      ? widget.now
      : timeForMeal(
          ProfileScope.of(context),
          meal,
          onDay(DateTime.parse(date), widget.now),
          date,
        );

  static String _key(Map<String, Object?> item) =>
      item['food'] == null ? 'quick:${item['name']}' : _foodKey(item);
  static String _foodKey(Map<String, Object?> item) =>
      'food:${at(item, ['food', 'id'])}';

  /// Logs [item] as last time, or takes back what this visit logged.
  Future<void> _toggle(Map<String, Object?> item) async {
    final key = '$meal/${_key(item)}';
    if (!_busy.add(key)) return;
    setState(() {});
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    final to = meal;
    _undo = null;
    await _guard(() async {
      if (_added[key] case final entry?) {
        await profile.write('diary delete', {
          'id': entry['id'],
          'expectedVersion': entry['version'],
          'confirm': true,
        });
        _added.remove(key);
        _justLogged = null;
      } else {
        final time = await _time();
        _added[key] = await profile.write<Map<String, Object?>>('diary add', {
          'entry': {
            'id': entryId('food', time),
            'at': isoInstant(time),
            'date': date,
            'meal': to,
            if (item['food'] != null) ...{
              'food': {
                'id': at(item, ['food', 'id']),
              },
              'amount': item['amount'],
            } else ...{
              'name': item['name'],
              'quick': item['quick'],
            },
          },
        });
        _justLogged = s.foodAdded('${item['name']}');
      }
      if (mounted) await _loadDay();
    });
    _busy.remove(key);
    if (mounted) setState(() {});
  }

  /// Copies the last meal of this kind, with Undo for the whole of it.
  Future<void> _repeatMeal() async {
    if (!_busy.add('repeat')) return;
    setState(() {});
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    final to = meal;
    await _guard(() async {
      final copies = await profile.write<List<Object?>>('diary repeat', {
        'from': lastMeal!['date'],
        'to': date,
        'meal': to,
        'idPrefix': entryId('food', widget.now),
      });
      _justLogged = s.pasted(copies.length, mealName(s, to));
      _undo = () async {
        for (final c in copies.cast<Map<String, Object?>>()) {
          await profile.write('diary delete', {
            'id': c['id'],
            'expectedVersion': c['version'],
            'confirm': true,
          });
        }
      };
      if (mounted) await _loadDay();
    });
    _busy.remove('repeat');
    if (mounted) setState(() {});
  }

  /// Removes an entry of the meal, with Undo.
  Future<void> _remove(Map<String, Object?> row) => _guard(() async {
    final profile = ProfileScope.of(context);
    final s = S.of(context);
    final entry = row['entry']! as Map<String, Object?>;
    await profile.write('diary delete', {
      'id': entry['id'],
      'expectedVersion': entry['version'],
      'confirm': true,
    });
    _justLogged = s.removedEntry('${row['foodName'] ?? s.quickEntry}');
    _undo = () => profile.write('diary add', {
      'entry': {...entry}..remove('version'),
    });
    if (mounted) await _loadDay();
  });

  Future<void> _takeBack() async {
    final undo = _undo;
    if (undo == null) return;
    setState(() {
      _undo = null;
      _justLogged = null;
    });
    await _guard(() async {
      try {
        await undo();
      } finally {
        if (mounted) await _loadDay();
      }
    });
  }

  List<Map<String, Object?>> get _mealEntries => [
    for (final e in entries ?? const <Map<String, Object?>>[])
      if (at(e, ['entry', 'meal']) == meal) e,
  ];

  static double _kcal(Object? row) =>
      double.tryParse(
        '${at(row, ['nutrition', 'nutrients', 'energy', 'value'])}',
      ) ??
      0;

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
            tooltip: s.quickKcal,
            icon: const Icon(Icons.bolt_outlined),
            onPressed: () async {
              await showQuickEnergy(
                context,
                clock: widget.now,
                day: widget.day,
                meal: meal,
              );
              if (mounted) await _guard(_loadDay);
            },
          ),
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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: TextField(
              controller: query,
              focusNode: _searchFocus,
              onChanged: _changed,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.searchFoods,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: MealChips(value: meal, onChanged: _chooseMeal),
            ),
          ),
          Expanded(
            child: !_ready
                ? const SizedBox()
                : ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: query.text.trim().isEmpty
                        ? _suggested(context)
                        : _results(context),
                  ),
          ),
        ],
      ),
      // The Scaffold's own bar, so snackbars sit above it; it stays above
      // the keyboard.
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _mealBar(context),
      ),
    );
  }

  List<Widget> _suggested(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final here = atMeal.take(_mealRows).toList();
    final rest = other.take(_otherRows).toList();
    final shown = {for (final i in here.followedBy(rest)) _key(i)};
    final mine =
        [
          for (final o in own)
            if (o['archived'] != true && !shown.contains('food:${o['id']}')) o,
        ]..sort(
          (a, b) => '${a['name']}'.toLowerCase().compareTo(
            '${b['name']}'.toLowerCase(),
          ),
        );
    final last = lastMeal;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Muted(text),
    );
    return [
      if (last != null && entries != null && _mealEntries.isEmpty)
        ListTile(
          key: const ValueKey('repeat-meal'),
          leading: const Icon(Icons.replay),
          title: Text(
            s.sameAs(mealName(s, meal), f.shortDate('${last['date']}')),
          ),
          subtitle: Text(
            '${(last['names']! as List).join(', ')} · '
            '${f.number(_kcal(last), digits: 0)} kcal',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton.filledTonal(
            tooltip: s.pasteIntoMeal(mealName(s, meal)),
            onPressed: _busy.contains('repeat') ? null : _repeatMeal,
            icon: const Icon(Icons.add),
          ),
          onTap: _busy.contains('repeat') ? null : _repeatMeal,
        ),
      if (here.isNotEmpty) header(s.usuallyAt(mealName(s, meal))),
      for (final i in here) _row(context, i),
      if (rest.isNotEmpty) header(s.otherRecentFoods),
      for (final i in rest) _row(context, i),
      if (mine.isNotEmpty) header(s.allYourFoods),
      for (final o in mine)
        _foodRow(context, FoodChoice.own('${o['id']}', '${o['name']}')),
      if (shown.isEmpty && mine.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Muted(s.typeTwoLetters),
        ),
    ];
  }

  List<Widget> _results(BuildContext context) {
    final s = S.of(context);
    final wanted = foldDiacritics(query.text.trim().toLowerCase());
    final quick = [
      for (final i in atMeal.followedBy(other))
        if (i['food'] == null &&
            foldDiacritics('${i['name']}'.toLowerCase()).contains(wanted))
          i,
    ];
    return [
      for (final c in found.where((c) => c.id != null)) _foodRow(context, c),
      for (final i in quick) _row(context, i),
      for (final c in found.where((c) => c.id == null)) _foodRow(context, c),
      if (found.isEmpty && quick.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Muted(
            query.text.trim().length < 2 ? s.typeTwoLetters : s.noMatches,
          ),
        ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Muted(s.datasetCredit, align: TextAlign.center),
      ),
    ];
  }

  /// A food: with its usual amount when it has been logged before.
  Widget _foodRow(BuildContext context, FoodChoice c) {
    if (c.id != null) {
      for (final i in atMeal.followedBy(other)) {
        if (at(i, ['food', 'id']) == c.id) return _row(context, i);
      }
    }
    final s = S.of(context);
    return ListTile(
      title: Text(c.name),
      subtitle: query.text.trim().isEmpty
          ? null
          : Text(c.id != null ? s.yourFood : datasetSubtitle(s, c)),
      onTap: () => _choose(c),
    );
  }

  Widget _row(BuildContext context, Map<String, Object?> item) {
    final f = Fmt.of(context);
    final s = f.s;
    final name = '${item['name']}';
    final isFood = item['food'] != null;
    final amount = amountText(f, item['amount'], item['portionName']);
    final key = '$meal/${_key(item)}';
    final added = _added.containsKey(key);
    final canLog = !isFood || item['amount'] != null;
    final energy = at(item, ['nutrition', 'nutrients', 'energy', 'value']);
    final logged =
        !added &&
        _mealEntries.any(
          (e) => isFood
              ? at(e, ['entry', 'food', 'id']) == at(item, ['food', 'id'])
              : at(e, ['entry', 'name']) == item['name'],
        );
    return ListTile(
      title: Text(name),
      subtitle: Text(
        [
          if (logged) s.alreadyLogged,
          if (amount.isNotEmpty) amount,
          if (energy != null) '${f.number(energy, digits: 0)} kcal',
        ].join(' · '),
      ),
      trailing: !canLog
          ? null
          : added
          ? IconButton.filled(
              tooltip: s.unlog(name),
              onPressed: _busy.contains(key) ? null : () => _toggle(item),
              icon: const Icon(Icons.check),
            )
          : IconButton.filledTonal(
              tooltip: s.logUsual(
                name,
                amount.isEmpty ? '${f.number(energy, digits: 0)} kcal' : amount,
              ),
              onPressed: _busy.contains(key) ? null : () => _toggle(item),
              icon: const Icon(Icons.add),
            ),
      onTap: isFood
          ? () => _choose(
              FoodChoice.own('${at(item, ['food', 'id'])}', name),
              usual: item['amount'] as Map<String, Object?>?,
            )
          : _busy.contains(key)
          ? null
          : () => _toggle(item),
    );
  }

  /// The meal so far: tap to see, edit or remove its entries.
  Widget _mealBar(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final rows = _mealEntries;
    final name = mealName(s, meal);
    final kcal = rows.fold<double>(0, (sum, e) => sum + _kcal(e));
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_open && rows.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.3,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final e in rows)
                    ListTile(
                      dense: true,
                      title: Text('${e['foodName'] ?? s.quickEntry}'),
                      subtitle: Text(
                        [
                          amountText(
                            f,
                            at(e, ['entry', 'amount']),
                            e['portionName'],
                          ),
                          '${f.number(_kcal(e), digits: 0)} kcal',
                        ].where((t) => t.isNotEmpty).join(' · '),
                      ),
                      onTap: () async {
                        await _guard(() => editDiaryEntry(context, e));
                        if (mounted) await _guard(_loadDay);
                      },
                      trailing: IconButton(
                        tooltip: s.remove,
                        onPressed: () => _remove(e),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const ValueKey('meal-so-far'),
                  onTap: rows.isEmpty
                      ? null
                      : () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rows.isEmpty
                                      ? s.mealEmptySoFar(name)
                                      : s.mealSoFar(
                                          name,
                                          rows.length,
                                          f.number(kcal, digits: 0),
                                        ),
                                ),
                                if (_justLogged case final t?) Muted(t),
                              ],
                            ),
                          ),
                        ),
                        if (rows.isNotEmpty)
                          Icon(_open ? Icons.expand_more : Icons.expand_less),
                      ],
                    ),
                  ),
                ),
              ),
              if (_undo != null)
                TextButton(onPressed: _takeBack, child: Text(s.undo)),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(s.done),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _choose(FoodChoice choice, {Map<String, Object?>? usual}) =>
      _guard(() async {
        final profile = ProfileScope.of(context);
        final s = S.of(context);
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
          per100 =
              (shown['per100g'] ?? shown['per100ml']) as Map<String, Object?>?;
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
            meal: meal,
            usual: usual,
            dataset: widget.dataset,
          ),
        );
        if (!mounted) return;
        if (saved == true) {
          // Ready for the next food.
          query.clear();
          _justLogged = s.foodAdded(choice.name);
          _undo = null;
          _searchFocus.unfocus();
        }
        // A portion may have been saved with the food even when nothing was
        // logged.
        await Future.wait([_loadOwn(), _loadDay()]);
      });
}

final class _FoodAmount extends StatefulWidget {
  const _FoodAmount({
    required this.choice,
    required this.food,
    this.per100,
    this.cookingWaterPer100,
    required this.now,
    this.day,
    required this.meal,
    this.usual,
    required this.dataset,
  });

  final String meal;

  /// The amount logged last, filled in to start with.
  final Map<String, Object?>? usual;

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
  late String meal = widget.meal;
  final _amountFocus = FocusNode();

  /// The food as it is now: a database food becomes one of the profile's
  /// own (with an id) once a portion is added to it.
  late Map<String, Object?> food = widget.food;
  late String? foodId = widget.choice.id;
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
    if (widget.usual case final usual?) {
      portion = usual['portion'] as String?;
      final entered = (usual['entered'] ?? usual) as Map;
      amount.text =
          formatNumber(
                Fmt.of(context).locale,
                '${portion == null ? entered['value'] : usual['count']}',
                grouping: false,
              )['text']!
              as String;
      // Typing replaces the suggestion.
      amount.selection = TextSelection(
        baseOffset: 0,
        extentOffset: amount.text.length,
      );
    }
    amount.addListener(() => setState(() {}));
    _loadRate(portion);
    if (meal != mealFor(widget.now) || day != null) {
      _chooseMeal(meal);
    }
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
    if (foodId == null) {
      if (portion == null && widget.per100 != null) {
        _rates[key] = _perOne(widget.per100, 100);
        if (widget.cookingWaterPer100 case final w?) _absorbs[key] = w / 100;
      }
      return;
    }
    try {
      final n = await ProfileScope.of(context)
          .call<Map<String, Object?>>('food nutrition', {
            'food': {'id': foodId},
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

  String get _unit => food['basis'] == '100ml' ? 'ml' : 'g';

  List<Map<String, Object?>> get _portions => foodPortions(S.of(context), food);

  @override
  void dispose() {
    amount.dispose();
    _amountFocus.dispose();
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

  /// Copies the database food into the profile; repeated adoption of an
  /// unchanged food publishes nothing. Returns its revision number.
  Future<int> _adopt(ProfileClient profile) async {
    final adopted = await profile.write<Map<String, Object?>>('food adopt', {
      'dataset': await widget.dataset(),
      'number': widget.choice.number,
    });
    food = adopted['food']! as Map<String, Object?>;
    foodId = food['id']! as String;
    return adopted['revision']! as int;
  }

  /// Names a portion and its weight, saves it with the food and selects it.
  Future<void> _newPortion() async {
    final made = await showDialog<({String name, String value})>(
      context: context,
      builder: (_) => _NewPortionDialog(unit: _unit),
    );
    if (made == null || !mounted) return;
    final profile = ProfileScope.of(context);
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final revision = foodId == null
          ? await _adopt(profile)
          : (await profile.call<Map<String, Object?>>('food show', {
                  'foodId': foodId,
                }))['revision']!
                as int;
      final declared = [
        for (final p in (food['portions'] as List?) ?? const []) p as Map,
      ];
      // The same name again corrects that portion.
      final same = declared.where(
        (p) =>
            '${p['name'] ?? p['id']}'.toLowerCase() == made.name.toLowerCase(),
      );
      final id = same.isNotEmpty
          ? '${same.first['id']}'
          : freshId(made.name, {
              'whole',
              'portion',
              for (final p in declared) '${p['id']}',
            }, fallback: 'size');
      final saved = await profile.write<Map<String, Object?>>(
        'food add-portion',
        {
          'foodId': foodId,
          'portion': {
            'id': id,
            'name': made.name,
            'amount': {'value': made.value, 'unit': _unit},
          },
          'expectedRevision': revision,
        },
      );
      if (!mounted) return;
      setState(() {
        food = saved['food']! as Map<String, Object?>;
        portion = id;
        _rates.remove(id);
        _absorbs.remove(id);
        amount.clear();
      });
      _amountFocus.requestFocus();
      await _loadRate(id);
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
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
    try {
      if (foodId == null) await _adopt(profile);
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
          focusNode: _amountFocus,
        ),
        if (_portions.isNotEmpty || food['kind'] == 'base')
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
              if (food['kind'] == 'base')
                ActionChip(
                  key: const ValueKey('new-portion'),
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(s.newPortion),
                  onPressed: busy ? null : _newPortion,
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

/// "1 dl = 35 g": a portion's name and weight (or volume).
final class _NewPortionDialog extends StatefulWidget {
  const _NewPortionDialog({required this.unit});
  final String unit;

  @override
  State<_NewPortionDialog> createState() => _NewPortionDialogState();
}

final class _NewPortionDialogState extends State<_NewPortionDialog> {
  final name = TextEditingController();
  final value = TextEditingController();
  final _valueFocus = FocusNode();
  String? problem;

  @override
  void dispose() {
    name.dispose();
    value.dispose();
    _valueFocus.dispose();
    super.dispose();
  }

  void _save() {
    final v = parseDecimal(Fmt.of(context).locale, value.text.trim());
    // "1 dl" typed in full means the same as "dl".
    final n = name.text.trim().replaceFirst(RegExp(r'^1\s+(?=\S)'), '');
    if (n.isEmpty || v == null || (double.tryParse(v) ?? 0) <= 0) {
      setState(() => problem = S.of(context).portionNeedsAmount);
      return;
    }
    Navigator.pop(context, (name: n, value: v));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.newPortion),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Muted(s.newPortionHint),
            Wrap(
              spacing: 8,
              children: [
                for (final p in s.commonPortions)
                  ActionChip(
                    label: Text(p),
                    onPressed: () {
                      name.text = p;
                      _valueFocus.requestFocus();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 18, right: 8),
                  child: Text('1'),
                ),
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('portion-name'),
                    controller: name,
                    maxLength: 64,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: s.portionNameLabel,
                      border: const OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 18, left: 8, right: 8),
                  child: Text('='),
                ),
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const ValueKey('portion-value'),
                    controller: value,
                    focusNode: _valueFocus,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onSubmitted: (_) => _save(),
                    decoration: InputDecoration(
                      suffixText: widget.unit,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (problem != null) ProblemText(problem!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(s.save)),
      ],
    );
  }
}
