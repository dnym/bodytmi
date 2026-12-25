import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'measure_reminder.dart';
import 'profile.dart';
import 'quick_entry.dart';
import 'session.dart' show parseDecimal;
import 'widgets.dart';

/// Opens the body log: weight, body fat from a scale and tape measurements
/// at one time, each optional (from the Body tab's +).
Future<void> showBodyEntry(BuildContext context, {DateTime? clock}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BodyEntrySheet(now: clock ?? DateTime.now()),
    );

/// Tape sites shown without asking; the Navy body-fat method uses them.
const _commonSites = ['waist', 'hip', 'neck'];

/// Every circumference site the built-in measure knows, in its order.
const circumferenceSites = [
  'waist',
  'navel',
  'hip',
  'neck',
  'chest',
  'shoulders',
  'upper-arm',
  'forearm',
  'thigh',
  'calf',
  'wrist',
  'ankle',
];

final class BodyEntrySheet extends StatefulWidget {
  const BodyEntrySheet({super.key, required this.now});
  final DateTime now;

  @override
  State<BodyEntrySheet> createState() => _BodyEntrySheetState();
}

final class _BodyEntrySheetState extends State<BodyEntrySheet> {
  final mass = TextEditingController();
  final fat = TextEditingController();
  String unit = 'kg';
  late DateTime at = widget.now;
  final sites = <String, TextEditingController>{
    for (final s in _commonSites) s: TextEditingController(),
  };
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    for (final c in [mass, fat, ...sites.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final locale = Fmt.of(context).locale;
    String? read(TextEditingController c) =>
        c.text.trim().isEmpty ? '' : parseDecimal(locale, c.text.trim());
    final weight = read(mass), bodyFat = read(fat);
    final tape = {for (final e in sites.entries) e.key: read(e.value)};
    if (weight == null || bodyFat == null || tape.values.contains(null)) {
      setState(() => problem = s.bodyEntryNotNumber);
      return;
    }
    if (weight.isEmpty &&
        bodyFat.isEmpty &&
        tape.values.every((v) => v!.isEmpty)) {
      setState(() => problem = s.bodyEntryNothing);
      return;
    }
    final profile = ProfileScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final when = isoInstant(at);
    final id = stamp(at);
    setState(() {
      busy = true;
      problem = null;
    });
    // One command per value; values already saved stay saved if a later
    // one fails, and the message says which failed.
    final saved = <String>[];
    try {
      if (weight.isNotEmpty) {
        await profile.write('mass record', {
          'measurement': {
            'id': 'mass-$id',
            'context': 'health',
            'observedAt': when,
            'mass': {'value': weight, 'unit': unit},
          },
        });
        saved.add(s.weight);
      }
      if (bodyFat.isNotEmpty) {
        await profile.write('observation record', {
          'observation': {
            'id': 'body-fat-$id',
            'measure': 'body-fat',
            'observedAt': when,
            'value': {'value': bodyFat, 'unit': 'percent'},
            'attributes': {'method': 'bio-impedance'},
          },
        });
        saved.add(s.bodyFat);
      }
      for (final MapEntry(key: site, value: v) in tape.entries) {
        if (v!.isEmpty) continue;
        await profile.write('observation record', {
          'observation': {
            'id': 'circumference-$site-$id',
            'measure': 'circumference',
            'observedAt': when,
            'value': {'value': v, 'unit': 'cm'},
            'attributes': {'site': site},
          },
        });
        saved.add(s.circumferenceSite(site));
      }
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text(s.bodyEntrySaved(saved.join(', ')))),
      );
    } on BodyTmiException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = saved.isEmpty
            ? e.message
            : s.bodyEntryPartly(saved.join(', '), e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final more = [
      for (final x in circumferenceSites)
        if (!sites.containsKey(x)) x,
    ];
    Widget remindable(MeasureItem item, Widget field) => Remindable(
      key: ValueKey(item.key),
      item: item,
      now: widget.now,
      child: field,
    );
    return EntrySheet(
      title: s.logBody,
      action: s.save,
      onAction: busy ? null : _save,
      children: [
        TimeRow(
          label: s.time,
          value: at,
          onChanged: (t) => setState(() => at = t),
        ),
        const SizedBox(height: 8),
        remindable(
          MeasureItem.weight(s),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DecimalField(
                  controller: mass,
                  label: s.weight,
                  suffix: unit,
                  autofocus: true,
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'kg', label: Text('kg')),
                  ButtonSegment(value: 'lb', label: Text('lb')),
                ],
                selected: {unit},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => unit = v.single),
              ),
            ],
          ),
        ),
        remindable(
          MeasureItem.bodyFat(s),
          DecimalField(
            controller: fat,
            label: s.bodyFatScale,
            suffix: '%',
            helper: s.bodyFatScaleHelp,
          ),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text(s.measurementsOptional),
          subtitle: Text(s.measurementsNote),
          children: [
            for (final e in sites.entries)
              remindable(
                MeasureItem.circumference(s, e.key),
                DecimalField(
                  controller: e.value,
                  label: s.circumferenceSite(e.key),
                  suffix: 'cm',
                ),
              ),
            if (more.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<String>(
                  tooltip: s.addSite,
                  onSelected: (x) =>
                      setState(() => sites[x] = TextEditingController()),
                  itemBuilder: (_) => [
                    for (final x in more)
                      PopupMenuItem(
                        value: x,
                        child: Text(s.circumferenceSite(x)),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add, size: 18),
                        const SizedBox(width: 6),
                        Text(s.addSite),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        Muted(s.healthMassNote),
        if (problem != null) ProblemText(problem!),
      ],
    );
  }
}
