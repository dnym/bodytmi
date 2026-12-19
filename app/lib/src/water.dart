import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// The user's cups and one day's drinks, read through `water cups` and
/// `water day`.
typedef WaterData = ({
  int revision,
  List<Map<String, Object?>> cups,
  String? totalMilliliters,
  List<Map<String, Object?>> drinks,
  String? withFoodMilliliters,
  bool lowerBound,
  bool estimated,
  Map<String, Object?> reference,

  /// The reference plus what the day adds (hot day, sauna).
  int? targetMilliliters,
  Map<String, Object?> extra,

  /// The opt-in exercise rule of thumb for the day, when chosen.
  Map<String, Object?>? exerciseRule,
  Map<String, Object?> settings,
});

Future<WaterData> loadWater(ProfileClient p, String date) async {
  final cups = await p.call<Map<String, Object?>>('water cups', {});
  final day = await p.call<Map<String, Object?>>('water day', {'date': date});
  return (
    targetMilliliters: day['targetMilliliters'] as int?,
    extra: day['extra']! as Map<String, Object?>,
    exerciseRule: day['exerciseRule'] as Map<String, Object?>?,
    settings: await p.call<Map<String, Object?>>('water settings', {}),
    revision: cups['revision']! as int,
    cups: [for (final c in cups['cups']! as List) c as Map<String, Object?>],
    totalMilliliters: day['totalMilliliters'] as String?,
    drinks: [for (final d in day['drinks']! as List) d as Map<String, Object?>],
    withFoodMilliliters: day['totalWithFoodMilliliters'] as String?,
    lowerBound: day['totalIsLowerBound'] == true,
    estimated: ((day['food'] as Map?)?['estimatedItems'] as int? ?? 0) > 0,
    reference: day['reference']! as Map<String, Object?>,
  );
}

/// A volume as entered (`250 ml`, `3 dl`).
String enteredVolume(Fmt f, Object? volume) {
  final entered = (volume as Map)['entered'] as Map? ?? volume;
  return '${f.number(entered['value'], digits: 2)} ${entered['unit']}';
}

/// Millilitres as `750 ml`, or litres from one litre up (`1.25 l`).
String waterTotal(Fmt f, String milliliters) {
  final ml = double.parse(milliliters);
  return ml >= 1000
      ? '${f.number(ml / 1000, digits: 2)} l'
      : '${f.number(ml, digits: 0)} ml';
}

/// Water for one day: the day's total and a button per cup. A tap logs
/// that cup; a long press removes the day's last drink. Shown on Today and
/// on the Food tab (for the day shown there).
final class WaterCard extends StatelessWidget {
  const WaterCard({super.key, required this.day, this.clock});

  /// The local day the drinks belong to.
  final DateTime day;

  /// Now, for tests; drinks on today are logged at this time, drinks on an
  /// earlier day at noon.
  final DateTime? clock;

  @override
  Widget build(BuildContext context) => ProfileLoader<WaterData>(
    load: (p) => loadWater(p, isoDate(day)),
    builder: (context, data) => _WaterBody(day: day, clock: clock, data: data),
  );
}

final class _WaterBody extends StatefulWidget {
  const _WaterBody({
    required this.day,
    required this.clock,
    required this.data,
  });
  final DateTime day;
  final DateTime? clock;
  final WaterData data;

  @override
  State<_WaterBody> createState() => _WaterBodyState();
}

final class _WaterBodyState extends State<_WaterBody> {
  bool busy = false;

  DateTime get _at {
    final now = widget.clock ?? DateTime.now();
    final d = widget.day;
    return now.year == d.year && now.month == d.month && now.day == d.day
        ? now
        : DateTime(d.year, d.month, d.day, 12);
  }

  Future<void> _run(
    Future<void> Function(ProfileClient p) action,
    String done,
  ) async {
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      await action(profile);
      messenger.showSnackBar(
        SnackBar(content: Text(done), duration: const Duration(seconds: 2)),
      );
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _drink(Map<String, Object?> cup) {
    final f = Fmt.of(context);
    final at = _at;
    _run(
      (p) => p.write('water drink', {
        'id': 'water-${stamp(at)}-${DateTime.now().microsecondsSinceEpoch}',
        'at': isoInstant(at),
        'volume': cup['volume'],
      }),
      f.s.waterLogged('${cup['name']} ${enteredVolume(f, cup['volume'])}'),
    );
  }

  void _undo() {
    final s = S.of(context);
    final last = widget.data.drinks.lastOrNull;
    if (last == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.noDrinkToUndo)));
      return;
    }
    _run(
      (p) => p.write('observation delete', {
        'id': last['id'],
        'expectedVersion': last['contentVersion'],
        'confirm': true,
      }),
      s.waterUndone,
    );
  }

  /// Progress toward the adequate intake of total water (drinks and water
  /// in food), or why it cannot be shown.
  List<Widget> _target(Fmt f, WaterData data) {
    final s = f.s;
    final ref = data.reference;
    final target = data.targetMilliliters;
    if (target == null) {
      final options = ref['options'] as List?;
      if (options == null) return const [];
      String of(String sex) => waterTotal(
        f,
        '${options.cast<Map>().firstWhere((o) => o['sex'] == sex)['milliliters']}',
      );
      return [
        const SizedBox(height: 6),
        Muted(s.waterTargetBySex(of('female'), of('male'))),
      ];
    }
    final targetText = waterTotal(f, '$target');
    final total = data.withFoodMilliliters;
    if (total == null) {
      return [
        const SizedBox(height: 6),
        Muted(s.waterTargetNoFood(targetText)),
      ];
    }
    final totalText = waterTotal(f, total);
    return [
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: (double.parse(total) / target).clamp(0, 1).toDouble(),
        minHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),
      const SizedBox(height: 4),
      Muted(
        s.waterWithFood(
          data.lowerBound ? s.waterAtLeast(totalText) : totalText,
          targetText,
        ),
      ),
      if (data.estimated) Muted(s.waterIncludesEstimates),
      Muted(s.waterSource),
      if (data.extra['milliliters'] case final int more when more > 0)
        Muted(s.waterTargetRaised(waterTotal(f, '$more'))),
    ];
  }

  /// Tags the day hot or with sauna ([kind]) by an amount the user gives,
  /// or removes the tag when it is set.
  Future<void> _tag(String kind) async {
    final f = Fmt.of(context);
    final s = f.s;
    final extra = widget.data.extra;
    int? amount;
    if (extra['${kind}Milliliters'] == null) {
      amount = await showDialog<int>(
        context: context,
        builder: (_) => _ExtraDialog(
          title: kind == 'hot' ? s.hotDay : s.sauna,
          initial:
              (widget.data.settings['lastExtra'] as Map?)?['${kind}Milliliters']
                  as int?,
        ),
      );
      if (amount == null || !mounted) return;
    }
    await _run(
      (p) => p.write('water set-extra', {
        'date': isoDate(widget.day),
        'hot': kind == 'hot' ? amount : extra['hotMilliliters'],
        'sauna': kind == 'sauna' ? amount : extra['saunaMilliliters'],
        'expectedRevision': extra['revision'],
      }),
      amount == null
          ? s.waterTargetBack
          : s.waterTargetRaised(waterTotal(f, '$amount')),
    );
  }

  /// The opt-in rule of thumb for the day's exercise, beside the target.
  List<Widget> _rule(Fmt f, WaterData data) {
    final rule = data.exerciseRule;
    if (rule == null || rule['exerciseMinutes'] == 0) return const [];
    final s = f.s;
    final low = rule['lowMilliliters'] as int?;
    return [
      const SizedBox(height: 6),
      Muted(
        low == null
            ? s.galpinNeedsMass
            : s.galpinLine(
                waterTotal(f, '$low'),
                waterTotal(f, '${rule['highMilliliters']}'),
                '${rule['exerciseMinutes']}',
              ),
        key: const ValueKey('exercise-rule'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final data = widget.data;
    return SectionCard(
      title: s.water,
      trailing: IconButton(
        key: const ValueKey('edit-cups'),
        tooltip: s.editCups,
        visualDensity: VisualDensity.compact,
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => CupsSheet(
            revision: data.revision,
            cups: data.cups,
            settings: data.settings,
          ),
        ),
        icon: const Icon(Icons.edit_outlined),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.totalMilliliters case final total?)
            Row(
              children: [
                Expanded(child: BigFigure(waterTotal(f, total))),
                Muted(s.drinkCount(data.drinks.length)),
              ],
            )
          else
            EmptyNote(s.noWaterYet),
          ..._target(f, data),
          ..._rule(f, data),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (kind, label) in [
                ('hot', s.hotDay),
                ('sauna', s.sauna),
              ])
                FilterChip(
                  key: ValueKey('extra-$kind'),
                  label: Text(
                    data.extra['${kind}Milliliters'] == null
                        ? label
                        : '$label +${waterTotal(f, '${data.extra['${kind}Milliliters']}')}',
                  ),
                  selected: data.extra['${kind}Milliliters'] != null,
                  onSelected: busy ? null : (_) => _tag(kind),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cup in data.cups)
                FilledButton.tonalIcon(
                  key: ValueKey('cup-${cup['name']}'),
                  onPressed: busy ? null : () => _drink(cup),
                  onLongPress: busy ? null : _undo,
                  icon: const Icon(Icons.local_drink_outlined, size: 18),
                  label: Text(
                    '${cup['name']} · ${enteredVolume(f, cup['volume'])}',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Muted(s.waterUndoHint),
        ],
      ),
    );
  }
}

/// Edits the cup buttons: names and volumes in ml, in button order.
final class CupsSheet extends StatefulWidget {
  const CupsSheet({
    super.key,
    required this.revision,
    required this.cups,
    this.settings = const {'revision': 0, 'exerciseRule': 'none'},
  });
  final int revision;
  final List<Map<String, Object?>> cups;

  /// The water settings (`water settings`), for the exercise rule switch.
  final Map<String, Object?> settings;

  @override
  State<CupsSheet> createState() => _CupsSheetState();
}

final class _CupsSheetState extends State<CupsSheet> {
  late final rows = [
    for (final c in widget.cups)
      (
        name: TextEditingController(text: '${c['name']}'),
        ml: TextEditingController(text: _ml(c['volume'])),
      ),
  ];
  String? problem;
  bool busy = false;
  late bool galpin = widget.settings['exerciseRule'] == 'galpin';

  static String _ml(Object? volume) {
    final litres = double.parse('${(volume as Map)['value']}');
    final ml = litres * 1000;
    return ml == ml.roundToDouble() ? '${ml.round()}' : '$ml';
  }

  @override
  void dispose() {
    for (final r in rows) {
      r.name.dispose();
      r.ml.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final f = Fmt.of(context);
    final s = f.s;
    final cups = <Map<String, Object?>>[];
    for (final r in rows) {
      final name = r.name.text.trim();
      final ml = parseDecimal(f.locale, r.ml.text.trim());
      if (name.isEmpty || ml == null) {
        setState(() => problem = s.cupVolumeHint);
        return;
      }
      cups.add({
        'name': name,
        'volume': {'value': ml, 'unit': 'ml'},
      });
    }
    final profile = ProfileScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      await profile.write('water set-cups', {
        'cups': cups,
        'expectedRevision': widget.revision,
      });
      if (galpin != (widget.settings['exerciseRule'] == 'galpin')) {
        await profile.write('water set-settings', {
          'exerciseRule': galpin ? 'galpin' : 'none',
          'expectedRevision': widget.settings['revision'],
        });
      }
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(s.cupsSaved)));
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
      title: s.editCups,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        for (final (i, r) in rows.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    key: ValueKey('cup-name-$i'),
                    controller: r.name,
                    decoration: InputDecoration(
                      labelText: s.name,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DecimalField(
                  key: ValueKey('cup-ml-$i'),
                  controller: r.ml,
                  label: 'ml',
                  suffix: 'ml',
                ),
              ),
              IconButton(
                tooltip: s.remove,
                onPressed: rows.length == 1
                    ? null
                    : () => setState(() => rows.removeAt(i)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
        if (rows.length < 12)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add-cup'),
              onPressed: () => setState(
                () => rows.add((
                  name: TextEditingController(),
                  ml: TextEditingController(),
                )),
              ),
              icon: const Icon(Icons.add),
              label: Text(s.addCup),
            ),
          ),
        const Divider(),
        SwitchListTile(
          key: const ValueKey('galpin-rule'),
          contentPadding: EdgeInsets.zero,
          title: Text(s.galpinSwitch),
          subtitle: Text(s.galpinNote),
          value: galpin,
          onChanged: (v) => setState(() => galpin = v),
        ),
        if (problem != null)
          Text(
            problem!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}

/// Asks how much a hot day or a sauna adds to the day's target, in ml.
final class _ExtraDialog extends StatefulWidget {
  const _ExtraDialog({required this.title, this.initial});
  final String title;
  final int? initial;

  @override
  State<_ExtraDialog> createState() => _ExtraDialogState();
}

final class _ExtraDialogState extends State<_ExtraDialog> {
  late final amount = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial}',
  );
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Muted(s.waterExtraNote),
          const SizedBox(height: 12),
          CountField(
            key: const ValueKey('extra-ml'),
            controller: amount,
            label: s.waterExtraLabel,
          ),
          if (problem != null) ProblemText(problem!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            final ml = int.tryParse(amount.text.trim());
            if (ml == null || ml < 1 || ml > 5000) {
              setState(() => problem = s.waterExtraRange);
              return;
            }
            Navigator.pop(context, ml);
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}

/// Sweat rate for a workout (`water sweat-rate`) and a button to log the
/// training weigh-ins it needs. Shown on the workout screen.
final class SweatRateCard extends StatelessWidget {
  const SweatRateCard({super.key, required this.sessionId, this.clock});
  final String sessionId;
  final DateTime? clock;

  @override
  Widget build(BuildContext context) => ProfileLoader<Map<String, Object?>>(
    load: (p) => p.call('water sweat-rate', {'sessionId': sessionId}),
    builder: (context, rate) {
      final f = Fmt.of(context);
      final s = f.s;
      final button = Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('training-weigh-in'),
          onPressed: () => _weighIn(context),
          icon: const Icon(Icons.monitor_weight_outlined),
          label: Text(s.logTrainingWeighIn),
        ),
      );
      if (rate['status'] != 'estimated') {
        return SectionCard(
          title: s.sweatRate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [Muted(s.sweatHint), button],
          ),
        );
      }
      String ml(Object? v) => waterTotal(f, '$v');
      final kg = double.parse('${rate['massChangeKilograms']}');
      final percent = double.parse('${rate['massChangePercent']}');
      String signed(double v, String unit, int digits) =>
          '${v > 0
              ? '+'
              : v < 0
              ? '−'
              : ''}${f.number(v.abs(), digits: digits)} $unit';
      return SectionCard(
        title: s.sweatRate,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BigFigure(s.perHour(ml(rate['sweatRateMillilitersPerHour']))),
            const SizedBox(height: 4),
            Text(
              s.sweatDetail(
                ml(rate['sweatLossMilliliters']),
                signed(kg, 'kg', 2),
                signed(percent, '%', 1),
                ml(rate['fluidMilliliters']),
              ),
            ),
            Muted(
              s.sweatBetween(
                f.clock(at(rate, ['before', 'observedAt'])),
                f.clock(at(rate, ['after', 'observedAt'])),
              ),
            ),
            if (rate['consistent'] == false)
              Muted(s.sweatInconsistent)
            else if (at(rate, ['guidance', 'exceeded']) == true)
              Text(
                s.fluidLossOverLimit,
                key: const ValueKey('fluid-loss-over'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else
              Muted(s.fluidLossWithinLimit),
            Muted(s.sweatEstimateNote),
            button,
          ],
        ),
      );
    },
  );

  Future<void> _weighIn(BuildContext context) async {
    final f = Fmt.of(context);
    final s = f.s;
    final field = TextEditingController();
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.logTrainingWeighIn),
        content: DecimalField(
          key: const ValueKey('training-weigh-in-field'),
          controller: field,
          label: s.weight,
          suffix: 'kg',
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              parseDecimal(f.locale, field.text.trim()),
            ),
            child: Text(s.save),
          ),
        ],
      ),
    );
    // Not disposed here: the closing dialog still shows it for a moment.
    if (value == null) return;
    final now = clock ?? DateTime.now();
    try {
      await profile.write('mass record', {
        'measurement': {
          'id':
              'training-mass-${stamp(now)}-${DateTime.now().microsecondsSinceEpoch}',
          'context': 'training',
          'observedAt': isoInstant(now),
          'mass': {'value': value, 'unit': 'kg'},
        },
      });
      messenger.showSnackBar(SnackBar(content: Text(s.trainingWeighInSaved)));
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}
