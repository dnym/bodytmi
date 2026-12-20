part of 'workout_editor.dart';

/// What "More options" returns: the slot's extra fields and the metrics
/// that start from last time (besides weight, which the sheet itself has).
typedef _SlotOptions = ({Map<String, Object?> extra, Set<String> prefill});

/// Less common exercise options: settings (grip, stance, …), tempo,
/// bodyweight load, how a weight is entered, more start-from-last-time
/// metrics and timed-set cues. Fields it does not show stay as they are.
final class _SlotOptionsSheet extends StatefulWidget {
  const _SlotOptionsSheet({
    required this.extra,
    required this.metrics,
    required this.massKey,
    required this.prefill,
  });
  final Map<String, Object?> extra;

  /// The exercise's target metrics as the sheet currently has them.
  final Set<String> metrics;
  final String massKey;
  final Set<String> prefill;

  @override
  State<_SlotOptionsSheet> createState() => _SlotOptionsSheetState();
}

/// Standard tempo notation: lowering, pause at the bottom, lifting, pause
/// at the top, in seconds ("3-1-2-0").
const _tempoPhases = ['lower', 'bottom', 'lift', 'top'];

/// A tempo plan ({phases}) as typed text: whole seconds for the four
/// standard phases, else each phase's seconds in order.
String _tempoShown(Object? tempo) {
  final phases = (at(tempo, ['phases']) as List?) ?? const [];
  if (phases.isEmpty) return '';
  final byId = {
    for (final p in phases) '${(p as Map)['id']}': p['milliseconds'] as int,
  };
  if (byId.keys.every(_tempoPhases.contains)) {
    return [for (final id in _tempoPhases) '${(byId[id] ?? 0) ~/ 1000}']
        .join('-');
  }
  return [
    for (final p in phases) '${((p as Map)['milliseconds'] as int) / 1000}',
  ].join('-');
}

/// The tempo plan typed as seconds per phase ("3-1-2-0"; zero phases are
/// skipped), or null when it cannot be read or has no phase.
Map<String, Object?>? _tempoTyped(String text) {
  final parts = text.trim().split(RegExp(r'[\s\-/:]+'));
  final seconds = [
    for (final p in parts) double.tryParse(p.replaceAll(',', '.')),
  ];
  if (seconds.any((x) => x == null || x < 0) || seconds.length > 16) {
    return null;
  }
  final named = seconds.length == 4;
  final phases = [
    for (final (i, x) in seconds.indexed)
      if (x! > 0)
        {
          'id': named ? _tempoPhases[i] : 'phase-${i + 1}',
          'milliseconds': (x * 1000).round(),
        },
  ];
  return phases.isEmpty ? null : {'phases': phases};
}

final class _SlotOptionsSheetState extends State<_SlotOptionsSheet> {
  late final Map<String, Object?> extra = _deep(widget.extra);
  late final Set<String> prefill = {...widget.prefill};
  late final tempo = TextEditingController(text: _tempoText());
  late final nearEnd = TextEditingController(
    text: switch (_timing?['nearEndMilliseconds']) {
      final int ms => '${ms ~/ 1000}',
      _ => '',
    },
  );
  late bool confirmOnTarget = _timing?['confirmOnTarget'] == true;
  late bool bodyweight = extra['effectiveMass'] != null;
  late final fraction = TextEditingController(
    text: '${at(extra, ['effectiveMass', 'bodyMassFraction']) ?? '1'}',
  );
  late bool addedFromWeight =
      at(extra, ['effectiveMass', 'addedMass', 'metric']) != null;
  late String? basis = at(extra, ['convention', 'massBasis']) as String?;

  late final implements = TextEditingController(
    text: '${at(extra, ['convention', 'implements']) ?? 1}',
  );
  String? problem;

  static Map<String, Object?> _deep(Map<String, Object?> m) =>
      (jsonDecode(jsonEncode(m)) as Map).cast<String, Object?>();

  bool get timed => widget.metrics.contains('duration');
  bool get weighted => widget.metrics.contains(widget.massKey);
  Map<String, Object?>? get _timing =>
      (extra['timing'] as Map?)?.cast<String, Object?>();

  Map<String, Object?> get _levers =>
      (extra['categories'] as Map?)?.cast<String, Object?>() ?? {};

  String _tempoText() => _tempoShown(_timing?['tempo']);

  /// Whether a setting prescribes the tempo (then the exercise has none
  /// of its own).
  bool get _leverTempo =>
      _levers.values.any((l) => (l as Map)['tempos'] != null);

  @override
  void dispose() {
    for (final c in [tempo, nearEnd, fraction, implements]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _editLever([String? name]) async {
    final r = await showModalBottomSheet<(String, Map<String, Object?>?)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LeverSheet(
        name: name,
        lever: name == null
            ? null
            : (_levers[name] as Map?)?.cast<String, Object?>(),
        taken: {..._levers.keys}..remove(name),
        // One setting at most can prescribe the tempo.
        allowTempo: !_levers.entries.any(
          (e) => e.key != name && (e.value as Map)['tempos'] != null,
        ),
      ),
    );
    if (r == null) return;
    setState(() {
      final levers = {..._levers};
      if (name != null) levers.remove(name);
      if (r.$2 != null) levers[r.$1] = r.$2;
      if (levers.isEmpty) {
        extra.remove('categories');
      } else {
        extra['categories'] = levers;
      }
    });
  }

  void _done() {
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    // Tempo and timed-set cues share the slot's timing defaults.
    final timing = <String, Object?>{...?_timing};
    final text = tempo.text.trim();
    if (text.isEmpty || _leverTempo) {
      timing.remove('tempo');
    } else {
      final typed = _tempoTyped(text);
      if (typed == null) {
        setState(() => problem = s.enterTempo);
        return;
      }
      timing['tempo'] = typed;
    }
    final cue = nearEnd.text.trim().isEmpty
        ? 0
        : int.tryParse(nearEnd.text.trim());
    if (cue == null || cue < 0) {
      setState(() => problem = s.enterRestSeconds);
      return;
    }
    if (timed) {
      timing.remove('openEnded');
      if (cue > 0) {
        timing['nearEndMilliseconds'] = cue * 1000;
      } else {
        timing.remove('nearEndMilliseconds');
      }
      if (confirmOnTarget) {
        timing['confirmOnTarget'] = true;
      } else {
        timing.remove('confirmOnTarget');
      }
    } else {
      // Rep sets carry tempo on an open-ended clock of their own.
      timing
        ..remove('nearEndMilliseconds')
        ..remove('confirmOnTarget')
        ..remove('overrun');
      if (timing.containsKey('tempo') || _leverTempo) {
        timing['openEnded'] = true;
      } else {
        timing.remove('openEnded');
      }
    }
    final keep =
        timing.keys.any(
          (k) => !const {
            'metric',
            'preparationMilliseconds',
            'openEnded',
            'overrun',
          }.contains(k),
        ) ||
        ((timing['preparationMilliseconds'] as int?) ?? 0) > 0 ||
        (_leverTempo && !timed);
    if (keep) {
      timing['metric'] ??= 'duration';
      extra['timing'] = timing;
    } else {
      extra.remove('timing');
    }

    if (bodyweight) {
      final share = parseDecimal(locale, fraction.text.trim());
      final v = double.tryParse(share ?? '');
      if (v == null || v <= 0 || v > 1) {
        setState(() => problem = s.enterBodyShare);
        return;
      }
      final zero = {
        'mass': {'value': '0', 'unit': 'kg'},
      };
      final before = extra['effectiveMass'] as Map?;
      final model = <String, Object?>{
        'id': '${before?['id'] ?? 'bodyweight'}',
        'version': 1,
        'bodyMassFraction': share,
        'addedMass': addedFromWeight && weighted
            ? {'metric': widget.massKey, 'multiplier': '1'}
            : zero,
        'assistance': before?['assistance'] ?? zero,
      };
      // A changed model is a new version of it.
      if (before != null) {
        final same =
            jsonEncode({...before}..remove('version')) ==
            jsonEncode({...model}..remove('version'));
        model['version'] = same
            ? before['version']
            : ((before['version'] as int?) ?? 0) + 1;
      }
      extra['effectiveMass'] = model;
      extra['bodyMass'] ??= {'context': 'health'};
    } else {
      extra
        ..remove('effectiveMass')
        ..remove('bodyMass');
    }

    if (basis == null) {
      extra.remove('convention');
    } else {
      final n = int.tryParse(implements.text.trim());
      if (n == null || n < 1 || n > 64) {
        setState(() => problem = s.enterImplements);
        return;
      }
      extra['convention'] = {
        ...((extra['convention'] as Map?) ?? const {}).cast<String, Object?>(),
        'massBasis': basis,
        if (n > 1) 'implements': n else 'implements': null,
      }..removeWhere((_, v) => v == null);
    }
    Navigator.pop<_SlotOptions>(context, (extra: extra, prefill: prefill));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final levers = _levers;
    final others = [
      for (final m in widget.metrics)
        if (m != widget.massKey) m,
    ];
    return EntrySheet(
      title: s.moreOptionsTitle,
      action: s.done,
      onAction: _done,
      children: [
        // Settings.
        Text(
          s.settingsTitle,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Muted(s.settingsNote),
        for (final e in levers.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(prettyId(e.key)),
            subtitle: Text(
              [
                for (final v in (at(e.value, ['values']) as List?) ?? const [])
                  v == at(e.value, ['default'])
                      ? '${prettyId('$v')} (${s.defaultLower})'
                      : prettyId('$v'),
              ].join(' · '),
            ),
            trailing: const Icon(Icons.edit_outlined, size: 20),
            onTap: () => _editLever(e.key),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _editLever(),
            icon: const Icon(Icons.add),
            label: Text(s.addSetting),
          ),
        ),
        const Divider(),
        // Tempo.
        if (_leverTempo)
          Muted(s.tempoFromSetting)
        else
          TextField(
            controller: tempo,
            decoration: InputDecoration(
              labelText: s.tempoLabel,
              hintText: '3-1-2-0',
              helperText: s.tempoHelp,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
        const SizedBox(height: 10),
        if (timed) ...[
          CountField(
            controller: nearEnd,
            label: s.nearEndLabel,
            helper: s.nearEndHelp,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.confirmOnTarget),
            subtitle: Text(s.confirmOnTargetNote),
            value: confirmOnTarget,
            onChanged: (v) => setState(() => confirmOnTarget = v),
          ),
        ],
        const Divider(),
        // Bodyweight load.
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.bodyweightLoad),
          subtitle: Text(s.bodyweightLoadNote),
          value: bodyweight,
          onChanged: (v) => setState(() => bodyweight = v),
        ),
        if (bodyweight) ...[
          DecimalField(
            controller: fraction,
            label: s.bodyShare,
            helper: s.bodyShareHelp,
          ),
          if (weighted)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.weightIsAdded),
              value: addedFromWeight,
              onChanged: (v) => setState(() => addedFromWeight = v),
            ),
        ],
        const Divider(),
        // How a weight is entered.
        if (weighted) ...[
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: basis,
            decoration: InputDecoration(
              labelText: s.weightEntered,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text(s.notSaid)),
              for (final b in const [
                'per-implement',
                'per-side',
                'assembly-total',
                'added-load',
                'nominal-setting',
              ])
                DropdownMenuItem(value: b, child: Text(s.massBasis(b))),
            ],
            onChanged: (v) => setState(() => basis = v),
          ),
          const SizedBox(height: 10),
          if (basis == 'per-implement')
            CountField(controller: implements, label: s.implementsLabel),
          const Divider(),
        ],
        // Start from last time.
        if (others.isNotEmpty) ...[
          Text(
            s.startFromLastTime,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          for (final m in others)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.metric(m)),
              value: prefill.contains(m),
              onChanged: (v) => setState(
                () => v == true ? prefill.add(m) : prefill.remove(m),
              ),
            ),
        ],
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// One setting (a categorical lever): its name and values, one the
/// default. Returns (name, lever) or (name, null) to remove it.
final class _LeverSheet extends StatefulWidget {
  const _LeverSheet({
    this.name,
    this.lever,
    required this.taken,
    this.allowTempo = true,
  });

  /// Whether this setting may give each value its own tempo.
  final bool allowTempo;
  final String? name;
  final Map<String, Object?>? lever;
  final Set<String> taken;

  @override
  State<_LeverSheet> createState() => _LeverSheetState();
}

final class _LeverSheetState extends State<_LeverSheet> {
  late final name = TextEditingController(
    text: widget.name == null ? '' : prettyId(widget.name!),
  );
  late final values = TextEditingController(
    text: [
      for (final v in (widget.lever?['values'] as List?) ?? const [])
        prettyId('$v'),
    ].join(', '),
  );
  late String? fallback = widget.lever?['default'] as String?;
  String? problem;

  /// Each value's tempo as typed, when the setting prescribes tempo.
  late bool withTempo = widget.lever?['tempos'] != null;
  final _tempos = <String, TextEditingController>{};

  TextEditingController _tempo(String id) => _tempos.putIfAbsent(
    id,
    () => TextEditingController(
      text: _tempoShown(at(widget.lever, ['tempos', id])),
    ),
  );

  @override
  void dispose() {
    name.dispose();
    values.dispose();
    for (final c in _tempos.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _ids {
    final out = <String>[];
    for (final v in values.text.split(',')) {
      final id = freshId(v.trim(), const {}, fallback: '');
      if (id.isNotEmpty && !out.contains(id)) out.add(id);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ids = _ids;
    if (fallback != null && !ids.contains(fallback)) fallback = null;
    return EntrySheet(
      title: widget.name == null ? s.addSetting : s.editSetting,
      action: s.done,
      onAction: () {
        final id = freshId(name.text.trim(), const {}, fallback: '');
        if (id.isEmpty || widget.taken.contains(id)) {
          setState(() => problem = s.settingNeedsName);
          return;
        }
        if (ids.length < 2) {
          setState(() => problem = s.settingNeedsValues);
          return;
        }
        final tempos = <String, Object?>{};
        if (withTempo) {
          for (final v in ids) {
            final typed = _tempoTyped(_tempo(v).text);
            if (typed == null) {
              setState(() => problem = s.enterTempoFor(prettyId(v)));
              return;
            }
            tempos[v] = typed;
          }
        }
        Navigator.pop(context, (
          id,
          <String, Object?>{
            if (withTempo) 'tempos': tempos,
            'values': ids,
            'default': fallback ?? ids.first,
          },
        ));
      },
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: name,
            decoration: InputDecoration(
              labelText: s.settingName,
              hintText: s.settingNameHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: values,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.settingValues,
              hintText: s.settingValuesHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        if (ids.length >= 2)
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: fallback ?? ids.first,
            decoration: InputDecoration(
              labelText: s.settingDefault,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final v in ids)
                DropdownMenuItem(value: v, child: Text(prettyId(v))),
            ],
            onChanged: (v) => setState(() => fallback = v),
          ),
        if (widget.allowTempo && ids.length >= 2) ...[
          SwitchListTile(
            key: const ValueKey('tempo-per-value'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.tempoPerValue),
            subtitle: Text(s.tempoHelp),
            value: withTempo,
            onChanged: (v) => setState(() => withTempo = v),
          ),
          if (withTempo)
            for (final v in ids)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  key: ValueKey('tempo-$v'),
                  controller: _tempo(v),
                  decoration: InputDecoration(
                    labelText: s.tempoOf(prettyId(v)),
                    hintText: '3-1-2-0',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
        ],
        if (widget.name != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.pop(context, (widget.name!, null)),
              icon: const Icon(Icons.delete_outline),
              label: Text(s.removeSetting),
            ),
          ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// Opens the new-rule sheet on its own; returns the saved `preset list`
/// row, or null when cancelled.
Future<Map<String, Object?>?> newProgressionRule(
  BuildContext context, {
  required Set<String> taken,
}) => showModalBottomSheet<Map<String, Object?>>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _PresetSheet(taken: taken),
);

/// Opens the new-deload sheet; returns the saved deload, or null.
Future<Map<String, Object?>?> newDeload(
  BuildContext context, {
  required Set<String> taken,
}) => showModalBottomSheet<Map<String, Object?>>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _DeloadSheet(taken: taken),
);

/// A new double progression: a range of reps (one more per workout) or of
/// time (some seconds more per workout); when every set reaches the top,
/// the weight goes up and the range starts again at the bottom. The rule is
/// only that range: how much the weight goes up, what bounds it and any
/// deload are set on each exercise. Publishes it and returns its
/// `preset list` row. With [timed] null the sheet asks which it is.
final class _PresetSheet extends StatefulWidget {
  const _PresetSheet({required this.taken});
  final Set<String> taken;

  /// Reps or time is asked in the sheet.
  bool? get timed => null;

  @override
  State<_PresetSheet> createState() => _PresetSheetState();
}

final class _PresetSheetState extends State<_PresetSheet> {
  late bool timed = widget.timed ?? false;
  late final low = TextEditingController(text: timed ? '30' : '8');
  late final high = TextEditingController(text: timed ? '60' : '12');
  final more = TextEditingController(text: '5');

  /// The target stays at the bottom of the range (a time range only).
  bool fixed = false;
  final name = TextEditingController();
  String? problem;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // The suggested name follows the range as it is typed.
    for (final c in [low, high]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [low, high, more, name]) {
      c.dispose();
    }
    super.dispose();
  }

  String _defaultName(S s) => timed
      ? (fixed ? s.fixedTimeName : s.timeRangeName)(
          low.text.trim(),
          high.text.trim(),
        )
      : s.rangeName(low.text.trim(), high.text.trim());

  Future<void> _save() async {
    final s = S.of(context);
    final lo = int.tryParse(low.text.trim());
    final hi = int.tryParse(high.text.trim());
    final by = int.tryParse(more.text.trim());
    if (lo == null || hi == null || lo < 1 || hi <= lo) {
      setState(() => problem = timed ? s.enterTimeRange : s.enterRepRange);
      return;
    }
    if (timed && (fixed ? false : by == null || by < 1 || by > hi - lo)) {
      setState(() => problem = s.enterTimeStep);
      return;
    }
    final title = name.text.trim().isEmpty ? _defaultName(s) : name.text.trim();
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final unit = timed ? 's' : 'rep';
    setState(() => busy = true);
    try {
      final row = await profile.write<Map<String, Object?>>('preset publish', {
        'preset': {
          'id': freshId(title, widget.taken, fallback: 'progression'),
          'name': title,
          'ruleType': 'double',
          'rule': {
            'lower': {'value': '$lo', 'unit': unit},
            'upper': {'value': '$hi', 'unit': unit},
            if (timed) 'step': {'value': fixed ? '0' : '$by', 'unit': unit},
          },
        },
        'expectedRevision': 0,
      });
      navigator.pop(row);
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.newProgression,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        if (widget.timed == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(s.repsAndWeight, key: const ValueKey('by-reps')),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(s.timeAndWeight, key: const ValueKey('by-time')),
                ),
              ],
              selected: {timed},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() {
                timed = v.single;
                low.text = timed ? '30' : '8';
                high.text = timed ? '60' : '12';
              }),
            ),
          ),
        Muted(
          timed ? (fixed ? s.fixedTimeNote : s.timeRangeNote) : s.rangeNote,
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CountField(
                key: const ValueKey('range-from'),
                controller: low,
                label: timed ? s.secondsFrom : s.repsFrom,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CountField(
                key: const ValueKey('range-to'),
                controller: high,
                label: timed ? s.secondsTo : s.repsTo,
              ),
            ),
          ],
        ),
        if (timed)
          SwitchListTile(
            key: const ValueKey('range-fixed'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.fixedTarget),
            subtitle: Text(s.fixedTargetHelp),
            value: fixed,
            onChanged: (v) => setState(() => fixed = v),
          ),
        if (timed && !fixed)
          CountField(
            key: const ValueKey('range-step'),
            controller: more,
            label: s.secondsMore,
          ),
        TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: s.progressionName,
            hintText: _defaultName(s),
            border: const OutlineInputBorder(),
          ),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}

/// A new deload: after so many failed workouts in a row, the weight drops
/// by a percentage. Saved once under its own name and picked per exercise.
final class _DeloadSheet extends StatefulWidget {
  const _DeloadSheet({required this.taken});
  final Set<String> taken;

  @override
  State<_DeloadSheet> createState() => _DeloadSheetState();
}

final class _DeloadSheetState extends State<_DeloadSheet> {
  final after = TextEditingController(text: '3');
  final percent = TextEditingController(text: '10');
  final name = TextEditingController();
  String? problem;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    for (final c in [after, percent]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [after, percent, name]) {
      c.dispose();
    }
    super.dispose();
  }

  String _defaultName(S s) =>
      s.deloadName(after.text.trim(), percent.text.trim());

  Future<void> _save() async {
    final s = S.of(context);
    final n = int.tryParse(after.text.trim());
    final pct = parseDecimal(Fmt.of(context).locale, percent.text.trim());
    final value = pct == null ? null : double.tryParse(pct);
    if (n == null ||
        n < 1 ||
        n > 100 ||
        value == null ||
        value <= 0 ||
        value >= 100) {
      setState(() => problem = s.enterDeload);
      return;
    }
    final title = name.text.trim().isEmpty ? _defaultName(s) : name.text.trim();
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      final saved = await profile.write<Map<String, Object?>>('deload save', {
        'deload': {
          'id': freshId(title, widget.taken, fallback: 'deload'),
          'name': title,
          'after': n,
          'percent': pct,
        },
      });
      navigator.pop(saved);
    } on BodyTmiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          problem = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return EntrySheet(
      title: s.newDeload,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        Muted(s.deloadNote),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CountField(
                key: const ValueKey('deload-after'),
                controller: after,
                label: s.deloadAfterLabel,
                helper: s.deloadAfterHelp,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DecimalField(
                key: const ValueKey('deload-percent'),
                controller: percent,
                label: s.deloadPercentLabel,
                suffix: '%',
              ),
            ),
          ],
        ),
        TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: s.progressionName,
            hintText: _defaultName(s),
            border: const OutlineInputBorder(),
          ),
        ),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
