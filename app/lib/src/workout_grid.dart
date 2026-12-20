part of 'workout_editor.dart';

/// The sets of one exercise as a grid: one row per set (generated warm-ups
/// as one row), columns for its targets and, on demand, AMRAP, target
/// effort and rest. Tapping a cell edits it (exact, same as above, or a
/// share of the first work set or of the set above), optionally for every
/// set; tapping a row's number changes its role, moves, copies or removes
/// it. The extra columns scroll sideways while the set numbers stay.
final class _SetGrid extends StatefulWidget {
  const _SetGrid({
    super.key,
    required this.exercise,
    required this.block,
    required this.changed,
    required this.editRamp,
    required this.addWarmups,
    this.workRange,
  });
  final ExerciseDraft exercise;
  final BlockDraft block;

  /// The range the exercise's progression moves its work sets through:
  /// (metric, "6–9"), else null.
  final (String, String)? workRange;

  /// Called after the rows were written back into the block.
  final VoidCallback changed;
  final void Function(SetGroup group) editRamp;
  final VoidCallback addWarmups;

  @override
  State<_SetGrid> createState() => _SetGridState();
}

const _rowHeight = 44.0;

final class _SetGridState extends State<_SetGrid> {
  late List<SetRow> rows = rowsOf(widget.block);

  /// Optional columns shown: rpe, rest.
  late final Set<String> shown = {
    'rest',
    if (rows.any((r) => r.rpe != null)) 'rpe',
  };

  @override
  void didUpdateWidget(_SetGrid old) {
    super.didUpdateWidget(old);
    rows = rowsOf(widget.block);
  }

  /// The target columns, weight first as a set is read ("50 kg × 8").
  List<String> get metrics {
    int rank(String m) => switch (m) {
      'mass' || 'load' => 0,
      'reps' => 1,
      'duration' => 2,
      _ => 3,
    };
    final keys = widget.exercise.targets.keys.toList();
    return [for (var r = 0; r < 4; r++) ...keys.where((k) => rank(k) == r)];
  }

  void _write() {
    setRows(widget.block, rows);
    rows = rowsOf(widget.block);
    widget.changed();
  }

  double _width(String column) => switch (column) {
    'rpe' => 84,
    'rest' => 84,
    _ => 96,
  };

  List<String> get columns => [
    ...metrics,
    if (shown.contains('rpe')) 'rpe',
    if (shown.contains('rest')) 'rest',
  ];

  String _label(int index) {
    final r = rows[index];
    if (r.ramp != null) return 'W';
    final n = rows
        .take(index + 1)
        .where((x) => x.ramp == null && x.role == r.role)
        .length;
    final prefix = switch (r.role) {
      'warmup' => 'W',
      'backoff' => 'B',
      'drop' => 'D',
      _ => '',
    };
    return '$prefix$n${r.eachSide ? ' ⇆' : ''}';
  }

  String _header(S s, String column) {
    if (column == 'rpe') return s.effortColumn;
    if (column == 'rest') return s.restColumn;
    final unit = '${widget.exercise.targets[column]?['unit'] ?? ''}';
    final name = s.metric(column == 'load' ? 'mass' : column);
    return unit.isEmpty || unit == 'rep' ? name : '$name ($unit)';
  }

  String _cell(Fmt f, int index, String column) {
    final s = f.s;
    final r = rows[index];
    switch (column) {
      case 'rpe':
        return r.rpe == null ? '–' : 'RPE ${r.rpe}';
      case 'rest':
        if (index == rows.length - 1) return '—';
        if (r.rest.manual) return s.untilReady;
        final mark = r.rest.hard != null || r.rest.failed != null ? '*' : '';
        return r.rest.seconds == 0 ? '–' : '${_clock(r.rest.seconds)}$mark';
    }
    final objective = r.objectives[column] as Map?;
    if (objective?['mode'] == 'maxEffort') {
      final min = at(objective, ['minimum', 'value']);
      return min == null ? 'AMRAP' : '${f.number(min)}+';
    }
    if (objective?['mode'] == 'range') {
      return '${f.number(at(objective, ['minimum', 'value']), digits: 0)}–'
          '${f.number(at(objective, ['maximum', 'value']), digits: 0)}';
    }
    if (r.relative[column] case final Map rel) {
      final pct = f.number(
        '${(double.tryParse('${rel['factor']}') ?? 0) * 100}',
        digits: 1,
      );
      return rel['of'] == 'firstWork' ? s.percentOfFirst(pct) : '$pct % ↑';
    }
    // Work sets on a range progression show the range they move through.
    if (r.role == 'work' &&
        !r.targets.containsKey(column) &&
        widget.workRange?.$1 == column) {
      return widget.workRange!.$2;
    }
    final q = r.targets[column] ?? widget.exercise.targets[column];
    return q == null ? '–' : f.number(q['value'], digits: 3);
  }

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final scheme = Theme.of(context).colorScheme;
    final border = BorderSide(color: scheme.outlineVariant);
    Widget box(
      String text, {
      double? width,
      bool header = false,
      VoidCallback? onTap,
      Alignment align = Alignment.center,
    }) => InkWell(
      onTap: onTap,
      child: Container(
        width: width,
        height: _rowHeight,
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(border: Border(bottom: border)),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: header
              ? TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                )
              : null,
        ),
      ),
    );
    final cols = columns;
    final total = cols.fold<double>(0, (a, c) => a + _width(c));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 52,
              child: Column(
                children: [
                  box('#', header: true),
                  for (var i = 0; i < rows.length; i++)
                    box(
                      _label(i),
                      onTap: () => _rowMenu(i),
                      align: Alignment.centerLeft,
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (final c in cols)
                          box(_header(s, c), width: _width(c), header: true),
                      ],
                    ),
                    for (var i = 0; i < rows.length; i++)
                      if (rows[i].ramp != null)
                        box(
                          rampLine(
                            f,
                            rows[i].ramp!,
                            (rows[i].ramp!['restSeconds'] as int?) ?? 0,
                          ),
                          width: total < 240 ? 240 : total,
                          align: Alignment.centerLeft,
                          onTap: () => widget.editRamp(rows[i].source!),
                        )
                      else
                        Row(
                          children: [
                            for (final c in cols)
                              box(
                                _cell(f, i, c),
                                width: _width(c),
                                onTap: () => _editCell(i, c),
                              ),
                          ],
                        ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: _addSet,
              icon: const Icon(Icons.add),
              label: Text(s.addSet),
            ),
            if (!rows.any((r) => r.ramp != null))
              TextButton.icon(
                onPressed: widget.addWarmups,
                icon: const Icon(Icons.trending_up),
                label: Text(s.addWarmups),
              ),
            TextButton.icon(
              onPressed: _chooseColumns,
              icon: const Icon(Icons.view_column_outlined),
              label: Text(s.gridColumns),
            ),
          ],
        ),
      ],
    );
  }

  void _addSet() {
    SetRow? last;
    for (final r in rows) {
      if (r.ramp == null) last = r;
    }
    setState(() {
      if (last == null) {
        rows.add(
          SetRow(
            role: 'work',
            rest: (
              seconds: 120,
              max: null,
              manual: false,
              hard: null,
              failed: null,
            ),
          ),
        );
      } else {
        final copy = last.copy();
        final last_ = last;
        // The set before the new one rests as long as between its sets.
        if (last.rest.seconds == 0 && !last.rest.manual) {
          final between = last.source?.restBetween ?? 0;
          last.rest = (
            seconds: between > 0 ? between : 120,
            max: last.source?.restBetweenMax,
            manual: false,
            hard: last.source?.restBetweenHard,
            failed: last.source?.restBetweenFailed,
          );
          copy.rest = last.rest;
        }
        rows.insert(rows.indexOf(last_) + 1, copy);
      }
      _write();
    });
  }

  Future<void> _chooseColumns() async {
    final s = S.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text(s.gridColumns)),
              for (final (key, label) in [
                ('rpe', s.targetEffort),
                ('rest', s.restColumn),
              ])
                CheckboxListTile(
                  title: Text(label),
                  value: shown.contains(key),
                  onChanged: (v) {
                    set(() => v! ? shown.add(key) : shown.remove(key));
                    setState(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rowMenu(int index) async {
    final s = S.of(context);
    final row = rows[index];
    if (row.ramp != null) {
      widget.editRamp(row.source!);
      return;
    }
    final real = rows.where((r) => r.ramp == null).length;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final r in const ['warmup', 'work', 'backoff', 'drop'])
                      ChoiceChip(
                        label: Text(_capital(s.role(r))),
                        selected: row.role == r,
                        onSelected: (_) => Navigator.pop(context, 'role:$r'),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                title: Text(s.eachSideTitle),
                value: row.eachSide,
                onChanged: (_) => Navigator.pop(context, 'side'),
              ),
              ListTile(
                leading: const Icon(Icons.copy_outlined),
                title: Text(s.duplicate),
                onTap: () => Navigator.pop(context, 'copy'),
              ),
              if (index > 0)
                ListTile(
                  leading: const Icon(Icons.arrow_upward),
                  title: Text(s.moveUp),
                  onTap: () => Navigator.pop(context, 'up'),
                ),
              if (index < rows.length - 1)
                ListTile(
                  leading: const Icon(Icons.arrow_downward),
                  title: Text(s.moveDown),
                  onTap: () => Navigator.pop(context, 'down'),
                ),
              if (real > 1)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: Text(s.remove),
                  onTap: () => Navigator.pop(context, 'delete'),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    setState(() {
      switch (action) {
        case 'side':
          row.eachSide = !row.eachSide;
        case 'copy':
          rows.insert(index + 1, row.copy());
        case 'up':
          rows.insert(index - 1, rows.removeAt(index));
        case 'down':
          rows.insert(index + 1, rows.removeAt(index));
        case 'delete':
          rows.removeAt(index);
        default:
          row.role = action.substring(5);
          // Work sets follow progression, not other sets.
          if (row.role == 'work') row.relative.clear();
      }
      _write();
    });
  }

  static String _capital(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  Future<void> _editCell(int index, String column) async {
    if (column == 'rest' && index == rows.length - 1) return;
    final result = await showModalBottomSheet<_CellResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CellSheet(
        exercise: widget.exercise,
        rows: rows,
        index: index,
        column: column,
        rowLabel: _label(index),
      ),
    );
    if (result == null) return;
    setState(() {
      for (final (i, r) in rows.indexed) {
        if (r.ramp != null) continue;
        if (i != index && !result.all) continue;
        // The last set has no rest of its own here.
        if (column == 'rest' && i == rows.length - 1) continue;
        result.apply(r, i == 0 ? null : rows[i - 1], widget.exercise);
      }
      _write();
    });
  }
}

/// What a cell sheet decided; applied to one row or to every row.
final class _CellResult {
  _CellResult(this.apply, {required this.all});
  final void Function(SetRow row, SetRow? above, ExerciseDraft exercise) apply;
  final bool all;
}

/// How a target cell is given.
enum _CellMode { exact, above, firstWork, previous, range, max }

final class _CellSheet extends StatefulWidget {
  const _CellSheet({
    required this.exercise,
    required this.rows,
    required this.index,
    required this.column,
    required this.rowLabel,
  });
  final ExerciseDraft exercise;
  final List<SetRow> rows;
  final int index;
  final String column;

  /// The row as the grid names it ("1", "B1", "W2").
  final String rowLabel;

  @override
  State<_CellSheet> createState() => _CellSheetState();
}

final class _CellSheetState extends State<_CellSheet> {
  SetRow get row => widget.rows[widget.index];
  String get column => widget.column;
  bool get isReps => widget.exercise.targets[column]?['unit'] == 'rep';
  bool get isMass => const {
    'kg',
    'lb',
    'g',
  }.contains(widget.exercise.targets[column]?['unit']);
  String get unit => '${widget.exercise.targets[column]?['unit'] ?? ''}';

  late _CellMode mode = () {
    final objective = (row.objectives[column] as Map?)?['mode'];
    if (objective == 'maxEffort') return _CellMode.max;
    if (objective == 'range') return _CellMode.range;
    final rel = row.relative[column] as Map?;
    if (rel?['of'] == 'firstWork') return _CellMode.firstWork;
    if (rel?['of'] == 'previous') return _CellMode.previous;
    return _CellMode.exact;
  }();
  bool all = false;
  final value = TextEditingController();
  final low = TextEditingController();
  final high = TextEditingController();
  final atLeast = TextEditingController();
  final percent = TextEditingController();
  final roundTo = TextEditingController();
  late final rest = _RestInput((
    seconds: row.rest.seconds,
    max: row.rest.max,
    manual: row.rest.manual,
    hard: row.rest.hard,
    failed: row.rest.failed,
  ));
  late String? rpe = row.rpe;
  String? problem;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final f = Fmt.of(context);
    final q = row.targets[column] ?? widget.exercise.targets[column];
    if (q != null) value.text = f.number(q['value'], digits: 3);
    final range = row.objectives[column] as Map?;
    if (range?['mode'] == 'range') {
      low.text = f.number(at(range, ['minimum', 'value']), digits: 0);
      high.text = f.number(at(range, ['maximum', 'value']), digits: 0);
    }
    if (range?['mode'] == 'maxEffort' &&
        at(range, ['minimum', 'value']) != null) {
      atLeast.text = f.number(at(range, ['minimum', 'value']), digits: 0);
    }
    final rel = row.relative[column] as Map?;
    percent.text = f.number(
      '${(double.tryParse('${rel?['factor'] ?? (mode == _CellMode.previous ? '0.8' : '0.9')}') ?? 0.9) * 100}',
      digits: 1,
    );
    roundTo.text = f.number(
      at(rel, ['roundTo', 'value']) ?? (unit == 'lb' ? '5' : '2.5'),
      digits: 3,
    );
  }

  @override
  void dispose() {
    for (final c in [value, low, high, atLeast, percent, roundTo]) {
      c.dispose();
    }
    rest.dispose();
    super.dispose();
  }

  void _done() {
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    final column = this.column;
    void Function(SetRow, SetRow?, ExerciseDraft) apply;
    if (column == 'rpe') {
      final chosen = rpe;
      apply = (r, _, _) => r.rpe = chosen;
    } else if (column == 'rest') {
      final v = rest.read();
      if (v == null) {
        setState(() => problem = s.enterRestRange);
        return;
      }
      apply = (r, _, _) => r.rest = r.role == 'warmup'
          ? (
              seconds: v.seconds,
              max: v.max,
              manual: v.manual,
              hard: null,
              failed: null,
            )
          : v;
    } else {
      switch (mode) {
        case _CellMode.exact:
          final v = parseDecimal(locale, value.text.trim());
          if (v == null) {
            setState(() => problem = s.notANumber(s.metric(column)));
            return;
          }
          apply = (r, _, e) {
            r.relative.remove(column);
            if (isReps) r.objectives.remove(column);
            final base = e.targets[column]!;
            if (v == '${base['value']}') {
              r.targets.remove(column);
            } else {
              r.targets[column] = {'value': v, 'unit': base['unit']};
            }
          };
        case _CellMode.above:
          apply = (r, above, _) {
            if (above == null || above.ramp != null) return;
            r.targets.remove(column);
            r.relative.remove(column);
            r.objectives.remove(column);
            if (above.targets[column] case final q?) {
              r.targets[column] = {...q};
            }
            if (above.objectives[column] case final o?) {
              r.objectives[column] = o;
            }
            if (above.relative[column] case final rel? when r.role != 'work') {
              r.relative[column] = rel;
            }
          };
        case _CellMode.firstWork || _CellMode.previous:
          final p = double.tryParse(
            parseDecimal(locale, percent.text.trim()) ?? '',
          );
          final round = parseDecimal(locale, roundTo.text.trim());
          if (p == null ||
              p <= 0 ||
              p > 200 ||
              round == null ||
              (double.tryParse(round) ?? 0) <= 0) {
            setState(() => problem = s.enterPercentOf);
            return;
          }
          final factor = _factor(p);
          final of = mode == _CellMode.firstWork ? 'firstWork' : 'previous';
          apply = (r, above, _) {
            // Work sets follow progression; the first set has none above.
            if (r.role == 'work') return;
            if (of == 'previous' && above == null) return;
            r.targets.remove(column);
            r.relative[column] = {
              'of': of,
              'factor': factor,
              'roundTo': {'value': round, 'unit': unit},
            };
          };
        case _CellMode.range:
          final lo = int.tryParse(low.text.trim());
          final hi = int.tryParse(high.text.trim());
          if (lo == null || hi == null || lo < 1 || hi <= lo) {
            setState(() => problem = s.enterRepRange);
            return;
          }
          apply = (r, _, e) {
            // The bottom of the range is what the workout suggests.
            r.targets[column] = {'value': '$lo', 'unit': 'rep'};
            r.objectives[column] = {
              'mode': 'range',
              'minimum': {'value': '$lo', 'unit': 'rep'},
              'maximum': {'value': '$hi', 'unit': 'rep'},
              'upperMeaning': 'progressionThreshold',
            };
          };
        case _CellMode.max:
          final text = atLeast.text.trim();
          final min = text.isEmpty ? null : int.tryParse(text);
          if (text.isNotEmpty && (min == null || min < 1)) {
            setState(() => problem = s.enterAtLeastReps);
            return;
          }
          apply = (r, _, _) {
            r.targets.remove(column);
            r.objectives[column] = {
              'mode': 'maxEffort',
              'unit': 'rep',
              if (min != null) 'minimum': {'value': '$min', 'unit': 'rep'},
            };
          };
      }
    }
    Navigator.pop(context, _CellResult(apply, all: all));
  }

  /// 90 → "0.9", 92.5 → "0.925".
  static String _factor(double percent) {
    final text = (percent / 100).toStringAsFixed(4);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final work = row.role == 'work';
    final modes = [
      _CellMode.exact,
      if (widget.index > 0) _CellMode.above,
      if (isMass) ...[
        _CellMode.firstWork,
        if (widget.index > 0) _CellMode.previous,
      ],
      if (isReps) ...[_CellMode.range, _CellMode.max],
    ];
    return EntrySheet(
      title: '${_label(s)} · ${s.setNumber(widget.rowLabel)}',
      action: s.done,
      onAction: _done,
      children: [
        if (column == 'rpe')
          EffortTargetField(
            value: rpe,
            onChanged: (v) => setState(() => rpe = v),
          )
        else if (column == 'rest')
          rest.fields(
            context,
            s.restAfterThisSet,
            allowManual: true,
            allowOutcomes: row.role != 'warmup',
            changed: () => setState(() {}),
          )
        else ...[
          RadioGroup<_CellMode>(
            groupValue: mode,
            onChanged: (v) => setState(() {
              mode = v!;
              if (mode == _CellMode.previous && row.relative[column] == null) {
                percent.text = '80';
              }
            }),
            child: Column(
              children: [
                for (final m in modes)
                  RadioListTile<_CellMode>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: m,
                    enabled:
                        !(work &&
                            (m == _CellMode.firstWork ||
                                m == _CellMode.previous)),
                    title: Text(s.cellMode(m.name)),
                    subtitle:
                        work &&
                            (m == _CellMode.firstWork ||
                                m == _CellMode.previous)
                        ? Text(s.workFollowsProgression)
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (mode == _CellMode.exact)
            DecimalField(
              controller: value,
              label: s.metric(column == 'load' ? 'mass' : column),
              suffix: unit == 'rep' ? null : unit,
            ),
          if (mode == _CellMode.firstWork || mode == _CellMode.previous) ...[
            DecimalField(
              controller: percent,
              label: mode == _CellMode.firstWork
                  ? s.percentOfFirstWork
                  : s.percentOfAbove,
              suffix: '%',
            ),
            DecimalField(
              controller: roundTo,
              label: s.roundDownTo,
              suffix: unit,
              helper: s.roundDownToHelp,
            ),
            Muted(s.relativeNote),
          ],
          if (mode == _CellMode.max)
            CountField(
              controller: atLeast,
              label: s.atLeastReps,
              helper: s.atLeastRepsHelp,
            ),
          if (mode == _CellMode.range)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CountField(controller: low, label: s.repsFrom),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(controller: high, label: s.repsTo),
                ),
              ],
            ),
        ],
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(s.changeForAllSets),
          value: all,
          onChanged: (v) => setState(() => all = v ?? false),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }

  String _label(S s) => switch (column) {
    'rpe' => s.targetEffort,
    'rest' => s.restColumn,
    _ => s.metric(column == 'load' ? 'mass' : column),
  };
}
