part of 'workout_editor.dart';

/// The advanced view: the workout's exercises, then its plan as an outline
/// of nested parts (groups, repeats, sets, rests, time windows, AMRAP
/// blocks), each opened by a tap and changed through its ⋮ menu. It edits
/// [outline] in place and calls [changed] after every change.
final class _OutlineEditor extends StatefulWidget {
  const _OutlineEditor({
    required this.outline,
    required this.data,
    required this.custom,
    required this.changed,
  });
  final Outline outline;
  final _EditorData data;
  final Map<String, String> custom;
  final VoidCallback changed;

  @override
  State<_OutlineEditor> createState() => _OutlineEditorState();
}

/// Whether new AMRAP blocks can be added (the workout screen can run
/// them).
const _amrapRunner = true;

final class _OutlineEditorState extends State<_OutlineEditor> {
  Outline get o => widget.outline;

  void _update(VoidCallback change) {
    setState(change);
    widget.changed();
  }

  String _name(String exercise) =>
      widget.custom[exercise] ?? widget.data.names.exercise(context, exercise);

  String _slotName(String slotId) {
    final slot = o.slot(slotId);
    return slot == null ? prettyId(slotId) : _name(slot.exercise);
  }

  /// The problem with the workout as it stands, or null when valid.
  String? get _problem {
    try {
      WorkoutDefinition.fromJson({
        ...o.definition(),
        'id': o.id.isEmpty ? 'workout' : o.id,
      });
      return null;
    } on BodyTmiException catch (e) {
      return e.message;
    }
  }

  // ---------------------------------------------------------------- slots

  Future<ExerciseDraft?> _editSlot({ExerciseDraft? existing}) async {
    final taken = o.takenIds;
    if (existing != null) taken.remove(existing.slotId);
    final r = await showModalBottomSheet<_ExerciseResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExerciseSheet(
        data: widget.data,
        existing: existing,
        custom: widget.custom,
        takenIds: taken,
      ),
    );
    if (r == null) return null;
    if (r.customName != null) {
      widget.custom[r.exercise.exercise] = r.customName!;
    }
    return r.exercise;
  }

  Future<void> _changeSlot(int index) async {
    final before = o.slots[index];
    final after = await _editSlot(existing: before);
    if (after == null) return;
    _update(() {
      o.slots[index] = after;
      o.renameSlot(before.slotId, after.slotId);
    });
  }

  /// Asks for an exercise of the workout, or a new one (added as a slot).
  Future<String?> _pickSlot({String? title}) async {
    final s = S.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                title ?? s.chooseExercise,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            for (final slot in o.slots)
              ListTile(
                title: Text(_name(slot.exercise)),
                subtitle: Text(_slotDetail(slot)),
                onTap: () => Navigator.pop(context, slot.slotId),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(s.newExerciseEllipsis),
              onTap: () => Navigator.pop(context, ''),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return null;
    if (picked.isNotEmpty) return picked;
    final added = await _editSlot();
    if (added == null) return null;
    _update(() => o.slots.add(added));
    return added.slotId;
  }

  String _slotDetail(ExerciseDraft e) {
    final f = Fmt.of(context);
    return [
      if (widget.data.implementations.containsKey(e.implementation))
        widget.data.names.implementation(context, e.implementation),
      _WorkoutEditorScreenState._targets(f, e.targets),
    ].where((x) => x.isNotEmpty).join(' · ');
  }

  // ---------------------------------------------------------------- adding

  /// Asks which part to add and builds it (null when cancelled).
  Future<Node?> _newPart() async {
    final s = S.of(context);
    final kind = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (key, icon, title, note) in [
                ('set', Icons.fitness_center, s.partSet, s.partSetNote),
                ('sets', Icons.repeat, s.partSets, s.partSetsNote),
                ('rest', Icons.timer_outlined, s.partRest, s.partRestNote),
                ('superset', Icons.swap_vert, s.superset, s.partSupersetNote),
                ('drop', Icons.trending_down, s.partDropSet, s.partDropSetNote),
                ('cluster', Icons.grain, s.partCluster, s.partClusterNote),
                (
                  'restPause',
                  Icons.pause_circle_outline,
                  s.partRestPause,
                  s.partRestPauseNote,
                ),
                ('emom', Icons.av_timer, s.partEmom, s.partEmomNote),
                // AMRAP blocks need an in-app runner before sessions with
                // one can finish; they come back with it.
                if (_amrapRunner)
                  ('amrap', Icons.all_inclusive, s.partAmrap, s.partAmrapNote),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(title),
                  subtitle: Text(note),
                  onTap: () => Navigator.pop(context, key),
                ),
            ],
          ),
        ),
      ),
    );
    if (kind == null || !mounted) return null;
    if (kind == 'rest') return Templates.rest(o);
    if (kind == 'amrap') {
      final round = await _editSlot();
      if (round == null) return null;
      return Templates.amrap(o, round);
    }
    final slot = await _pickSlot();
    if (slot == null) return null;
    switch (kind) {
      case 'set':
        return Templates.set(o, slot);
      case 'sets':
        return Templates.sets(o, slot);
      case 'drop':
        return Templates.dropSet(o, slot);
      case 'cluster':
        return Templates.cluster(o, slot);
      case 'restPause':
        return Templates.restPause(o, slot);
      case 'emom':
        return Templates.emom(o, slot);
      case 'superset':
        if (!mounted) return null;
        final second = await _pickSlot(title: s.secondExercise);
        if (second == null || second == slot) return null;
        return Templates.superset(o, [slot, second]);
    }
    return null;
  }

  Future<void> _addAfter(List<int> path) async {
    final part = await _newPart();
    if (part != null) _update(() => o.insertAfter(path, part));
  }

  Future<void> _addInside(List<int> path) async {
    final part = await _newPart();
    if (part != null) _update(() => o.addInside(path, part));
  }

  // ---------------------------------------------------------------- editing

  Future<Node?> _sheet(Widget sheet) => showModalBottomSheet<Node>(
    context: context,
    isScrollControlled: true,
    builder: (_) => sheet,
  );

  Future<void> _edit(List<int> path) async {
    final n = o.node(path);
    final Node? changed = switch (n['type']) {
      'effort' => await _sheet(
        _EffortNodeSheet(
          node: n,
          slots: o.slots,
          names: {for (final x in o.slots) x.slotId: _name(x.exercise)},
          imposed: _imposedLevers(path),
        ),
      ),
      'repeat' => await _sheet(_RepeatNodeSheet(node: n)),
      'sequence' => await _sheet(_GroupNodeSheet(node: n)),
      'window' => await _sheet(_WindowNodeSheet(node: n)),
      'rest' => await _editRest(n),
      'amrap' => await _editAmrap(n),
      _ => null,
    };
    if (changed != null) _update(() => o.replace(path, changed));
  }

  /// Settings that variants around [path] decide for their slot.
  Map<String, Set<String>> _imposedLevers(List<int> path) {
    final out = <String, Set<String>>{};
    for (var i = 0; i < path.length; i++) {
      final n = o.node(path.sublist(0, i));
      if (n['type'] == 'variant') {
        (out['${n['slot']}'] ??= {}).add('${n['lever']}');
      }
    }
    return out;
  }

  /// Every (slot, setting) the workout's exercises declare.
  List<(String, String, List<String>)> get _levers => [
    for (final slot in o.slots)
      if (slot.extra['categories'] case final Map c)
        for (final e in c.entries)
          (
            slot.slotId,
            '${e.key}',
            [
              for (final v in (at(e.value, ['values']) as List?) ?? const [])
                '$v',
            ],
          ),
  ];

  Future<void> _varyBy(List<int> path) async {
    final s = S.of(context);
    final levers = _levers;
    if (levers.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.noSettingsYet)));
      return;
    }
    final picked = await showModalBottomSheet<(String, String, List<String>)>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                s.chooseSetting,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            for (final l in levers)
              ListTile(
                title: Text('${_slotName(l.$1)} · ${prettyId(l.$2)}'),
                subtitle: Text(l.$3.map(prettyId).join(' · ')),
                onTap: () => Navigator.pop(context, l),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _update(() => o.varyBy(path, picked.$1, picked.$2, picked.$3));
  }

  Future<void> _keepBranch(List<int> path) async {
    final s = S.of(context);
    final n = o.node(path);
    final value = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                s.chooseBranch,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            for (final v in Outline.branchValues(n))
              ListTile(
                title: Text(prettyId(v)),
                onTap: () => Navigator.pop(context, v),
              ),
          ],
        ),
      ),
    );
    if (value != null) _update(() => o.keepBranch(path, value));
  }

  Future<Node?> _editRest(Node n) async {
    final s = S.of(context);
    final r = await showModalBottomSheet<(RestValue, bool)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RestSheet(
        title: s.partRest,
        initial: (
          seconds: (n['durationSeconds'] as int?) ?? 0,
          max: n['maxDurationSeconds'] as int?,
          manual: n['manual'] == true,
          hard: n['hardSeconds'] as int?,
          failed: n['failedSeconds'] as int?,
        ),
        follows: false,
        between: null,
      ),
    );
    if (r == null) return null;
    final v = r.$1;
    if (!v.manual && v.seconds == 0) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.restNeedsTime)));
      }
      return null;
    }
    return {
      'id': n['id'],
      'type': 'rest',
      if (v.manual) 'manual': true else 'durationSeconds': v.seconds,
      if (!v.manual && v.max != null) 'maxDurationSeconds': v.max,
      if (!v.manual) ...{'hardSeconds': ?v.hard, 'failedSeconds': ?v.failed},
    };
  }

  Future<Node?> _editAmrap(Node n) async {
    final spec = o.amrap('${n['amrapId']}');
    if (spec == null) return null;
    final changed = await showModalBottomSheet<Node>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AmrapNodeSheet(
        spec: spec,
        openRound: (round) => Navigator.of(context).push<Map<String, Object?>>(
          MaterialPageRoute(
            builder: (_) => _AmrapRoundScreen(
              round: round,
              data: widget.data,
              custom: widget.custom,
            ),
          ),
        ),
      ),
    );
    if (changed == null) return null;
    _update(() {
      o.amraps[o.amraps.indexOf(spec)] = changed;
    });
    return null;
  }

  // ---------------------------------------------------------------- rows

  String _summary(Node n) {
    final f = Fmt.of(context);
    final s = f.s;
    switch (n['type']) {
      case 'sequence':
        return n['bout'] == true ? s.partOneSet : s.partGroup;
      case 'repeat':
        final rest = (n['restBetweenSeconds'] as int?) ?? 0;
        return [
          s.timesCount(n['count']! as int),
          if (rest > 0)
            s.restLower(
              restLabel(
                s,
                rest,
                n['restBetweenMaxSeconds'] as int?,
                false,
                n['restBetweenHardSeconds'] as int?,
                n['restBetweenFailedSeconds'] as int?,
              ),
            ),
          if (n['bout'] == true) s.oneSetLower,
        ].join(' · ');
      case 'window':
        return s.withinTime(restText(s, n['durationSeconds']! as int));
      case 'rest':
        return _capital(
          s.restLower(
            restLabel(
              s,
              (n['durationSeconds'] as int?) ?? 0,
              n['maxDurationSeconds'] as int?,
              n['manual'] == true,
              n['hardSeconds'] as int?,
              n['failedSeconds'] as int?,
            ),
          ),
        );
      case 'effort':
        final slot = o.slot('${n['slot']}');
        final targets = {...?slot?.targets, ..._quantitiesOf(n['targets'])};
        final reps = (n['objectives'] as Map?)?['reps'] as Map?;
        if (reps?['mode'] == 'maxEffort') targets.remove('reps');
        if (reps?['mode'] == 'range') targets.remove('reps');
        return [
          _slotName('${n['slot']}'),
          if (n['role'] != null && n['role'] != 'work') s.role('${n['role']}'),
          if (n['side'] != null) s.sideName('${n['side']}'),
          if (reps?['mode'] == 'maxEffort') s.maxReps,
          if (reps?['mode'] == 'range')
            s.repRange(
              f.number(at(reps, ['minimum', 'value']), digits: 0),
              f.number(at(reps, ['maximum', 'value']), digits: 0),
            ),
          _WorkoutEditorScreenState._targets(f, targets),
          if (n['rpe'] case final String rpe) s.atEffort(effortLabel(s, rpe)),
        ].where((x) => x.isNotEmpty).join(' · ');
      case 'amrap':
        final spec = o.amrap('${n['amrapId']}');
        final ms = (spec?['durationMilliseconds'] as int?) ?? 0;
        final round = spec?['roundDefinition'] as Map?;
        return [
          s.amrapFor(restText(s, ms ~/ 1000)),
          for (final x in (round?['slots'] as List?) ?? const [])
            _name('${(x as Map)['exercise']}'),
        ].join(' · ');
      case 'variant':
        return s.variesBy(prettyId('${n['lever']}'));
      case 'warmup':
        return '${_slotName('${n['slot']}')} · ${rampLine(f, n, (n['restSeconds'] as int?) ?? 0)}';
      default:
        return s.lockedPart('${n['type']}');
    }
  }

  static IconData _icon(Node n) => switch (n['type']) {
    'sequence' => n['bout'] == true ? Icons.trending_down : Icons.list,
    'repeat' => Icons.repeat,
    'window' => Icons.av_timer,
    'rest' => Icons.timer_outlined,
    'effort' => Icons.fitness_center,
    'amrap' => Icons.all_inclusive,
    'variant' => Icons.call_split,
    'warmup' => Icons.trending_up,
    _ => Icons.lock_outline,
  };

  static String _capital(String t) =>
      t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';

  Widget _row(List<int> path, Node n) {
    final s = S.of(context);
    final editable = const {
      'sequence',
      'repeat',
      'window',
      'rest',
      'effort',
      'amrap',
    }.contains(n['type']);
    return InkWell(
      onTap: editable ? () => _edit(path) : null,
      child: Padding(
        padding: EdgeInsets.only(left: 18.0 * path.length),
        child: Row(
          children: [
            Icon(_icon(n), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(switch (o.branchOf(path)) {
                  (final v, final value) =>
                    '${s.whenSetting(prettyId('${v['lever']}'), prettyId(value))}'
                        ' · ${_summary(n)}',
                  null => _summary(n),
                }),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: s.moreOptions,
              onSelected: (a) => switch (a) {
                'after' => _addAfter(path),
                'inside' => _addInside(path),
                'up' => _update(() => o.move(path, -1)),
                'down' => _update(() => o.move(path, 1)),
                'repeat' ||
                'sequence' ||
                'window' => _update(() => o.wrap(path, a)),
                'unwrap' => _update(() => o.unwrap(path)),
                'delete' => _update(() => o.remove(path)),
                'vary' => _varyBy(path),
                'keep' => _keepBranch(path),
                _ => null,
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'after', child: Text(s.addAfter)),
                if (Outline.isContainer(n))
                  PopupMenuItem(value: 'inside', child: Text(s.addInside)),
                if (o.canMove(path, -1))
                  PopupMenuItem(value: 'up', child: Text(s.moveUp)),
                if (o.canMove(path, 1))
                  PopupMenuItem(value: 'down', child: Text(s.moveDown)),
                PopupMenuItem(value: 'repeat', child: Text(s.wrapRepeat)),
                PopupMenuItem(value: 'sequence', child: Text(s.wrapGroup)),
                PopupMenuItem(value: 'window', child: Text(s.wrapWindow)),
                if (o.canUnwrap(path))
                  PopupMenuItem(value: 'unwrap', child: Text(s.unwrap)),
                if (n['type'] != 'amrap')
                  PopupMenuItem(value: 'vary', child: Text(s.varyBySetting)),
                if (n['type'] == 'variant')
                  PopupMenuItem(value: 'keep', child: Text(s.keepOneBranch)),
                if (o.canRemove(path))
                  PopupMenuItem(value: 'delete', child: Text(s.remove)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final used = o.usedSlots;
    final problem = _problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: s.exercisesTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, slot) in o.slots.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(_name(slot.exercise)),
                  subtitle: Text(_slotDetail(slot)),
                  onTap: () => _changeSlot(i),
                  trailing: used.contains(slot.slotId)
                      ? const Icon(Icons.edit_outlined, size: 20)
                      : IconButton(
                          tooltip: s.remove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _update(() => o.slots.removeAt(i)),
                        ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final added = await _editSlot();
                    if (added != null) _update(() => o.slots.add(added));
                  },
                  icon: const Icon(Icons.add),
                  label: Text(s.addExercise),
                ),
              ),
            ],
          ),
        ),
        SectionCard(
          title: s.planTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Muted(s.outlineNote),
              const SizedBox(height: 6),
              for (final (path, n) in o.rows()) _row(path, n),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _addAfter(
                    o.plan['type'] == 'sequence'
                        ? [Outline.children(o.plan).length - 1]
                        : const [],
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(s.addPart),
                ),
              ),
            ],
          ),
        ),
        if (problem != null) ProblemText(problem),
        if (problem == null && _windowsAndAmrap)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Muted(s.windowsAndAmrap),
          ),
      ],
    );
  }

  /// Time windows and AMRAP blocks each run on their own clock in the
  /// workout screen, which cannot yet run both in one workout.
  bool get _windowsAndAmrap {
    final types = {for (final (_, n) in o.rows()) n['type']};
    return types.contains('window') && types.contains('amrap');
  }
}

Map<String, QuantityJson> _quantitiesOf(Object? v) => {
  for (final e in ((v as Map?) ?? const {}).entries)
    '${e.key}': {...(e.value as Map).cast<String, Object?>()},
};

// ---------------------------------------------------------------- sheets

/// One set: which exercise, its kind, side, reps and own targets. Fields
/// the sheet does not show (settings, …) stay as they are.
final class _EffortNodeSheet extends StatefulWidget {
  const _EffortNodeSheet({
    required this.node,
    required this.slots,
    required this.names,
    this.imposed = const {},
  });
  final Node node;
  final List<ExerciseDraft> slots;
  final Map<String, String> names;

  /// Settings decided by variants around this set: slot → levers.
  final Map<String, Set<String>> imposed;

  @override
  State<_EffortNodeSheet> createState() => _EffortNodeSheetState();
}

final class _EffortNodeSheetState extends State<_EffortNodeSheet> {
  late String slot = '${widget.node['slot']}';
  late String role = '${widget.node['role'] ?? 'work'}';
  late String side = '${widget.node['side'] ?? ''}';
  late String? rpe = widget.node['rpe'] as String?;
  late _RepsMode reps = switch (((widget.node['objectives'] as Map?)?['reps']
      as Map?)?['mode']) {
    'range' => _RepsMode.range,
    'maxEffort' => _RepsMode.max,
    _ => _RepsMode.target,
  };
  final repsLow = TextEditingController();
  final repsHigh = TextEditingController();
  final overrides = <String, TextEditingController>{};
  late final Map<String, String> settings = {
    for (final e in ((widget.node['settings'] as Map?) ?? const {}).entries)
      '${e.key}': '${e.value}',
  };
  String? problem;
  bool _filled = false;

  /// The slot's settings this set may choose (not decided around it).
  Map<String, Map> get _levers => {
    if (_slot?.extra['categories'] case final Map c)
      for (final e in c.entries)
        if (!(widget.imposed[slot]?.contains(e.key) ?? false))
          '${e.key}': e.value as Map,
  };

  ExerciseDraft? get _slot =>
      widget.slots.where((x) => x.slotId == slot).firstOrNull;

  TextEditingController _field(String metric) =>
      overrides.putIfAbsent(metric, TextEditingController.new);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final f = Fmt.of(context);
    for (final e in _quantitiesOf(widget.node['targets']).entries) {
      _field(e.key).text = f.number(e.value['value'], digits: 3);
    }
    final range = (widget.node['objectives'] as Map?)?['reps'] as Map?;
    if (range?['mode'] == 'range') {
      repsLow.text = f.number(at(range, ['minimum', 'value']), digits: 0);
      repsHigh.text = f.number(at(range, ['maximum', 'value']), digits: 0);
    }
  }

  @override
  void dispose() {
    for (final c in [repsLow, repsHigh, ...overrides.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    final base = _slot?.targets ?? const {};
    final targets = <String, Object?>{};
    for (final e in base.entries) {
      if (e.key == 'reps' && reps == _RepsMode.max) continue;
      final text = overrides[e.key]?.text.trim() ?? '';
      if (text.isEmpty) continue;
      final v = parseDecimal(locale, text);
      if (v == null) {
        setState(() => problem = s.notANumber(s.metric(e.key)));
        return;
      }
      if (v != '${e.value['value']}') {
        targets[e.key] = {'value': v, 'unit': e.value['unit']};
      }
    }
    final objectives = <String, Object?>{
      ...((widget.node['objectives'] as Map?) ?? const {}).cast(),
    }..remove('reps');
    if (reps == _RepsMode.range) {
      final lo = int.tryParse(repsLow.text.trim());
      final hi = int.tryParse(repsHigh.text.trim());
      if (lo == null || hi == null || lo < 1 || hi <= lo) {
        setState(() => problem = s.enterRepRange);
        return;
      }
      objectives['reps'] = {
        'mode': 'range',
        'minimum': {'value': '$lo', 'unit': 'rep'},
        'maximum': {'value': '$hi', 'unit': 'rep'},
        'upperMeaning': 'progressionThreshold',
      };
    } else if (reps == _RepsMode.max) {
      objectives['reps'] = {'mode': 'maxEffort', 'unit': 'rep'};
    }
    final next = <String, Object?>{...widget.node}
      ..['slot'] = slot
      ..['role'] = role
      ..remove('side')
      ..remove('rpe')
      ..remove('targets')
      ..remove('objectives')
      ..remove('settings');
    final levers = _levers;
    final chosen = {
      for (final e in settings.entries)
        if (levers.containsKey(e.key)) e.key: e.value,
    };
    if (chosen.isNotEmpty) next['settings'] = chosen;
    if (side.isNotEmpty) next['side'] = side;
    if (rpe != null) next['rpe'] = rpe;
    if (targets.isNotEmpty) next['targets'] = targets;
    if (objectives.isNotEmpty) next['objectives'] = objectives;
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = Fmt.of(context);
    final base = _slot?.targets ?? const <String, QuantityJson>{};
    final hasReps =
        base.containsKey('reps') ||
        ((widget.node['objectives'] as Map?)?.containsKey('reps') ?? false);
    return EntrySheet(
      title: s.partSet,
      action: s.done,
      onAction: _done,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: slot,
            decoration: InputDecoration(
              labelText: s.exercise,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final x in widget.slots)
                DropdownMenuItem(
                  value: x.slotId,
                  child: Text(widget.names[x.slotId] ?? x.slotId),
                ),
            ],
            onChanged: (v) => setState(() => slot = v ?? slot),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: role,
            decoration: InputDecoration(
              labelText: s.setRole,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final r in const ['warmup', 'work', 'backoff', 'drop'])
                DropdownMenuItem(
                  value: r,
                  child: Text(_OutlineEditorState._capital(s.role(r))),
                ),
            ],
            onChanged: (v) => setState(() => role = v ?? 'work'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: '', label: Text(s.bothSides)),
              ButtonSegment(value: 'left', label: Text(s.sideName('left'))),
              ButtonSegment(value: 'right', label: Text(s.sideName('right'))),
            ],
            selected: {side},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => side = v.single),
          ),
        ),
        EffortTargetField(
          value: rpe,
          onChanged: (v) => setState(() => rpe = v),
        ),
        if (_levers.isNotEmpty) ...[
          Muted(s.settingsForSet),
          const SizedBox(height: 6),
          for (final e in _levers.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: settings[e.key],
                decoration: InputDecoration(
                  labelText: prettyId(e.key),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(
                      s.defaultSetting(prettyId('${e.value['default']}')),
                    ),
                  ),
                  for (final v in (e.value['values'] as List?) ?? const [])
                    DropdownMenuItem(value: '$v', child: Text(prettyId('$v'))),
                ],
                onChanged: (v) => setState(() {
                  if (v == null) {
                    settings.remove(e.key);
                  } else {
                    settings[e.key] = v;
                  }
                }),
              ),
            ),
        ],
        if (hasReps) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SegmentedButton<_RepsMode>(
              segments: [
                ButtonSegment(
                  value: _RepsMode.target,
                  label: Text(s.repsTarget),
                ),
                ButtonSegment(value: _RepsMode.range, label: Text(s.repsRange)),
                ButtonSegment(value: _RepsMode.max, label: Text(s.repsMax)),
              ],
              selected: {reps},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => reps = v.single),
            ),
          ),
          if (reps == _RepsMode.range)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CountField(controller: repsLow, label: s.repsFrom),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CountField(controller: repsHigh, label: s.repsTo),
                ),
              ],
            ),
        ],
        if (base.isNotEmpty) ...[
          Muted(s.overrideTargetsNote),
          const SizedBox(height: 8),
          for (final e in base.entries)
            if (!(e.key == 'reps' && reps == _RepsMode.max))
              DecimalField(
                controller: _field(e.key),
                label: s.metric(e.key == 'load' ? 'mass' : e.key),
                suffix: '${e.value['unit']}' == 'rep'
                    ? null
                    : '${e.value['unit']}',
                helper: s.exerciseTargetIs(
                  f.number(e.value['value'], digits: 3),
                ),
              ),
        ],
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// A repeat: how many times, rest between, and whether it counts as one
/// set (a cluster).
final class _RepeatNodeSheet extends StatefulWidget {
  const _RepeatNodeSheet({required this.node});
  final Node node;

  @override
  State<_RepeatNodeSheet> createState() => _RepeatNodeSheetState();
}

final class _RepeatNodeSheetState extends State<_RepeatNodeSheet> {
  late final count = TextEditingController(text: '${widget.node['count']}');
  late final rest = _RestInput((
    seconds: (widget.node['restBetweenSeconds'] as int?) ?? 0,
    max: widget.node['restBetweenMaxSeconds'] as int?,
    manual: false,
    hard: widget.node['restBetweenHardSeconds'] as int?,
    failed: widget.node['restBetweenFailedSeconds'] as int?,
  ));
  late bool bout = widget.node['bout'] == true;
  String? problem;

  @override
  void dispose() {
    count.dispose();
    rest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.partRepeat,
      action: s.done,
      onAction: () {
        final n = int.tryParse(count.text.trim());
        final r = rest.read();
        if (n == null || n < 1 || n > 1000 || r == null) {
          setState(() => problem = s.enterRounds);
          return;
        }
        final next = <String, Object?>{...widget.node}
          ..['count'] = n
          ..['restBetweenSeconds'] = r.seconds
          ..remove('restBetweenMaxSeconds')
          ..remove('restBetweenHardSeconds')
          ..remove('restBetweenFailedSeconds')
          ..remove('bout');
        if (r.max != null && r.seconds > 0) {
          next['restBetweenMaxSeconds'] = r.max;
        }
        if (r.seconds > 0) {
          if (r.hard != null) next['restBetweenHardSeconds'] = r.hard;
          if (r.failed != null) next['restBetweenFailedSeconds'] = r.failed;
        }
        if (bout) next['bout'] = true;
        Navigator.pop(context, next);
      },
      children: [
        CountField(controller: count, label: s.timesLabel),
        rest.fields(
          context,
          s.restBetweenSeconds,
          changed: () => setState(() {}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.countsAsOneSet),
          subtitle: Text(s.countsAsOneSetRepeatNote),
          value: bout,
          onChanged: (v) => setState(() => bout = v),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// A group of parts done in order; optionally counted as one set (a drop
/// set or rest-pause set).
final class _GroupNodeSheet extends StatefulWidget {
  const _GroupNodeSheet({required this.node});
  final Node node;

  @override
  State<_GroupNodeSheet> createState() => _GroupNodeSheetState();
}

final class _GroupNodeSheetState extends State<_GroupNodeSheet> {
  late bool bout = widget.node['bout'] == true;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.partGroup,
      action: s.done,
      onAction: () {
        final next = <String, Object?>{...widget.node}..remove('bout');
        if (bout) next['bout'] = true;
        Navigator.pop(context, next);
      },
      children: [
        Muted(s.groupNote),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.countsAsOneSet),
          subtitle: Text(s.countsAsOneSetGroupNote),
          value: bout,
          onChanged: (v) => setState(() => bout = v),
        ),
      ],
    );
  }
}

/// A time window: what is inside is done within this time; the rest of
/// the window is rest (every minute on the minute).
final class _WindowNodeSheet extends StatefulWidget {
  const _WindowNodeSheet({required this.node});
  final Node node;

  @override
  State<_WindowNodeSheet> createState() => _WindowNodeSheetState();
}

final class _WindowNodeSheetState extends State<_WindowNodeSheet> {
  late final seconds = TextEditingController(
    text: '${widget.node['durationSeconds']}',
  );
  String? problem;

  @override
  void dispose() {
    seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.partWindow,
      action: s.done,
      onAction: () {
        final n = int.tryParse(seconds.text.trim());
        if (n == null || n < 1) {
          setState(() => problem = s.enterRestSeconds);
          return;
        }
        Navigator.pop(context, {...widget.node, 'durationSeconds': n});
      },
      children: [
        Muted(s.windowNote),
        const SizedBox(height: 8),
        CountField(controller: seconds, label: s.seconds),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// An AMRAP block: how long, and its round (a small workout of its own).
final class _AmrapNodeSheet extends StatefulWidget {
  const _AmrapNodeSheet({required this.spec, required this.openRound});
  final Node spec;
  final Future<Map<String, Object?>?> Function(Map<String, Object?> round)
  openRound;

  @override
  State<_AmrapNodeSheet> createState() => _AmrapNodeSheetState();
}

final class _AmrapNodeSheetState extends State<_AmrapNodeSheet> {
  late final minutes = TextEditingController(
    text: _minutesText((widget.spec['durationMilliseconds'] as int?) ?? 0),
  );
  late Map<String, Object?> round = (widget.spec['roundDefinition']! as Map)
      .cast<String, Object?>();
  String? problem;

  static String _minutesText(int ms) {
    final m = ms / 60000;
    return m == m.roundToDouble() ? '${m.toInt()}' : '$m';
  }

  @override
  void dispose() {
    minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.partAmrap,
      action: s.done,
      onAction: () {
        final locale = Fmt.of(context).locale;
        final v = double.tryParse(
          parseDecimal(locale, minutes.text.trim()) ?? '',
        );
        if (v == null || v <= 0 || v > 600) {
          setState(() => problem = s.enterAmrapMinutes);
          return;
        }
        Navigator.pop(context, {
          ...widget.spec,
          'durationMilliseconds': (v * 60000).round(),
          'roundDefinition': round,
        });
      },
      children: [
        Muted(s.amrapNote),
        const SizedBox(height: 8),
        DecimalField(controller: minutes, label: s.minutesLabel, suffix: 'min'),
        OutlinedButton.icon(
          onPressed: () async {
            final edited = await widget.openRound(round);
            if (edited != null) setState(() => round = edited);
          },
          icon: const Icon(Icons.edit_outlined),
          label: Text(s.editRound),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// The round of an AMRAP block, edited like a workout in the advanced view;
/// Done returns its definition.
final class _AmrapRoundScreen extends StatefulWidget {
  const _AmrapRoundScreen({
    required this.round,
    required this.data,
    required this.custom,
  });
  final Map<String, Object?> round;
  final _EditorData data;
  final Map<String, String> custom;

  @override
  State<_AmrapRoundScreen> createState() => _AmrapRoundScreenState();
}

final class _AmrapRoundScreenState extends State<_AmrapRoundScreen> {
  late final outline = Outline.fromDefinition(widget.round);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.amrapRound),
        actions: [
          TextButton(
            onPressed: () {
              try {
                WorkoutDefinition.fromJson(outline.definition());
              } on BodyTmiException catch (e) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.message)));
                return;
              }
              Navigator.pop(context, outline.definition());
            },
            child: Text(s.done),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          _OutlineEditor(
            outline: outline,
            data: widget.data,
            custom: widget.custom,
            changed: () => setState(() {}),
          ),
        ],
      ),
    );
  }
}
