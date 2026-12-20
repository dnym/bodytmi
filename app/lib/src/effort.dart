import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

/// Effort as one scale: RPE 6–10 in half points, each with its reps in
/// reserve (RPE 10 = 0 RIR), and "5 or less" for anything easier.
const effortChoices = ['10', '9.5', '9', '8.5', '8', '7.5', '7', '6', '5'];

/// Reps in reserve for an RPE choice: "0", "0–1", "1", … "5+".
String rirText(String rpe) => switch (rpe) {
  '10' => '0',
  '9.5' => '0–1',
  '9' => '1',
  '8.5' => '1–2',
  '8' => '2',
  '7.5' => '2–3',
  '7' => '3',
  '6' => '4',
  '5' => '5+',
  _ => '',
};

/// "RPE 8 · 2 RIR".
String effortLabel(S s, String rpe) =>
    s.effortChoice(rpe == '5' ? '≤5' : rpe, rirText(rpe));

/// The observations a chosen rating records: both the RPE and its reps in
/// reserve, since the chip names both.
Map<String, Object?> effortObservations(String rpe) {
  final rir = (10 - double.parse(rpe)).toString().replaceAll(
    RegExp(r'\.0$'),
    '',
  );
  return {
    'rpe': {'value': rpe, 'scale': '0-10'},
    'rir': rir,
  };
}

/// The chosen RPE in [observations] (as an [effortChoices] value), else null.
String? effortOf(Map<String, Object?>? observations) {
  final rpe = (observations?['rpe'] as Map?);
  if (rpe != null && rpe['scale'] == '0-10') return '${rpe['value']}';
  final rir = observations?['rir'];
  if (rir is String) {
    final v = 10 - double.parse(rir);
    return v.toString().replaceAll(RegExp(r'\.0$'), '');
  }
  return null;
}

/// An optional target effort selector ("No effort target" or an RPE/RIR
/// choice).
final class EffortTargetField extends StatelessWidget {
  const EffortTargetField({
    super.key,
    required this.value,
    required this.onChanged,
    this.plain = false,
  });
  final String? value;
  final ValueChanged<String?> onChanged;

  /// Without the explanation under it (a second one on the same sheet).
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String?>(
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(
          labelText: s.targetEffort,
          helperText: plain ? null : s.targetEffortHelp,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(value: null, child: Text(s.noEffortTarget)),
          for (final c in effortChoices)
            if (c != '5' || value == '5')
              DropdownMenuItem(value: c, child: Text(effortLabel(s, c))),
          if (value != null && !effortChoices.contains(value))
            DropdownMenuItem(value: value, child: Text('RPE $value')),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// A row of rating chips; tapping the selected one clears it.
final class EffortChips extends StatelessWidget {
  const EffortChips({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final c in effortChoices)
          ChoiceChip(
            label: Text(effortLabel(s, c)),
            selected: value == c,
            onSelected: (on) => onChanged(on ? c : null),
          ),
      ],
    );
  }
}

/// Asks how hard a set was, against its [target] RPE. Returns observations
/// with the rating, an empty map to log without one, or null to cancel.
Future<Map<String, Object?>?> askEffort(BuildContext context, String target) =>
    showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final s = S.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.howHardWasIt,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Muted(s.effortTargetWas(effortLabel(s, target))),
                const SizedBox(height: 12),
                EffortChips(
                  value: null,
                  onChanged: (v) {
                    if (v != null) {
                      Navigator.pop(context, effortObservations(v));
                    }
                  },
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        Navigator.pop(context, <String, Object?>{}),
                    child: Text(s.logWithoutRating),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
