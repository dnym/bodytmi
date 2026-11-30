import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart' show ProblemText;
import 'widgets.dart';

/// After a finished workout of a programme run: each training max whose
/// rule reads this day, with the step its counted set earns. Nothing
/// changes until you apply it; a session moves a training max once.
final class TrainingMaxReview extends StatelessWidget {
  const TrainingMaxReview({super.key, required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context) => ProfileLoader<List<Object?>>(
    load: (p) =>
        p.call<List<Object?>>('training-max session', {'sessionId': sessionId}),
    builder: (context, rows) => rows.isEmpty
        ? const SizedBox.shrink()
        : SectionCard(
            title: S.of(context).trainingMaxes,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in rows)
                  _TrainingMaxRow(row: (row as Map).cast<String, Object?>()),
              ],
            ),
          ),
  );
}

final class _TrainingMaxRow extends StatefulWidget {
  const _TrainingMaxRow({required this.row});
  final Map<String, Object?> row;

  @override
  State<_TrainingMaxRow> createState() => _TrainingMaxRowState();
}

final class _TrainingMaxRowState extends State<_TrainingMaxRow> {
  bool busy = false;
  String? problem;

  Future<void> _apply() async {
    final row = widget.row;
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await ProfileScope.of(context).write('training-max apply', {
        'runId': row['runId'],
        'trainingMax': row['trainingMax'],
        'sessionId': row['sessionId'],
        'expectedSequence': (row['current'] as Map)['sequence'],
        'at': isoInstant(DateTime.now()),
        'confirm': true,
      });
    } on BodyTmiException catch (e) {
      if (mounted) setState(() => problem = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = S.of(context);
    final row = widget.row;
    final applied = row['applied'] as Map?;
    final title = '${row['name'] ?? prettyId('${row['trainingMax']}')}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (row['problem'] != null)
            Muted('${row['problem']}')
          else if (applied != null)
            Text(s.trainingMaxApplied(f.quantity(applied['value'])))
          else ...[
            Text(
              s.trainingMaxStep(
                (row['observed'] as Map?)?['unit'] == 'rep'
                    ? s.reps(f.number((row['observed'] as Map)['value']))
                    : f.quantity(row['observed']),
                f.quantity((row['current'] as Map)['value']),
                f.quantity(row['next']),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: busy ? null : _apply,
                child: Text(s.apply),
              ),
            ),
          ],
          if (problem != null) ProblemText(problem!),
        ],
      ),
    );
  }
}
