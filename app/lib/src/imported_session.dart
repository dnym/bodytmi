import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'profile.dart';
import 'widgets.dart';

/// Imported workouts (`import list`) as History rows: newest first, marked
/// imported. They are read-only records from another app.
Future<List<Map<String, Object?>>> importedWorkouts(ProfileClient p) async => [
  for (final r in await p.call<List<Object?>>('import list'))
    {...(r! as Map<String, Object?>), 'imported': true},
];

Future<void> openImportedSession(
  BuildContext context,
  String namespace,
  String sourceId,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        ImportedSessionScreen(namespace: namespace, sourceId: sourceId),
  ),
);

/// One imported workout as the source app recorded it: exercises in order
/// and each set's actuals, targets and RPE. Nothing here can be edited.
final class ImportedSessionScreen extends StatelessWidget {
  const ImportedSessionScreen({
    super.key,
    required this.namespace,
    required this.sourceId,
  });
  final String namespace;
  final String sourceId;

  @override
  Widget build(BuildContext context) => ProfileLoader<Map<String, Object?>>(
    load: (p) => p.call<Map<String, Object?>>('import show', {
      'namespace': namespace,
      'sourceId': sourceId,
    }),
    builder: (context, r) {
      final f = Fmt.of(context);
      final s = (r['session'] as Map<String, Object?>?) ?? const {};
      final started = DateTime.tryParse('${s['startedAt']}');
      final finished = DateTime.tryParse('${s['finishedAt']}');
      final day = '${s['startedAt'] ?? s['date'] ?? ''}';
      return Scaffold(
        appBar: AppBar(
          title: Text('${s['name'] ?? f.s.importedWorkout}'),
          actions: [
            PopupMenuButton<String>(
              tooltip: f.s.moreOptions,
              onSelected: (_) async {
                if (!await confirmDeleteForGood(
                      context,
                      title: f.s.deleteThisWorkout,
                      body: f.s.deleteImportedBody,
                    ) ||
                    !context.mounted) {
                  return;
                }
                try {
                  await ProfileScope.of(context)
                      .write<Object?>('import delete', {
                        'namespace': namespace,
                        'sourceId': sourceId,
                        'expectedVersion': r['contentVersion'],
                        'confirm': true,
                      });
                  if (context.mounted) Navigator.pop(context);
                } on BodyTmiException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(e.message)));
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  child: Text(f.s.deleteThisWorkout),
                ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Muted(
                [
                  if (day.length >= 10) f.shortDate(day.substring(0, 10)),
                  if (started != null && s['startedAt'] != null)
                    f.clock(s['startedAt']),
                  if (started != null && finished != null)
                    f.minutes(finished.difference(started).inMinutes),
                  f.s.importedFrom(namespace),
                ].join(' · '),
              ),
            ),
            if (s['notes'] case final String notes) ...[
              Text(notes),
              const SizedBox(height: 12),
            ],
            for (final e
                in ((s['exercises'] as List?) ?? const [])
                    .cast<Map<String, Object?>>())
              SectionCard(
                title: '${e['name']}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final set
                        in ((e['sets'] as List?) ?? const [])
                            .cast<Map<String, Object?>>())
                      _SetRow(set),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

final class _SetRow extends StatelessWidget {
  const _SetRow(this.set);
  final Map<String, Object?> set;

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    String text(Object? quantities) {
      if (quantities is! Map || quantities.isEmpty) return '';
      Object? q(String k) => at(quantities, [k, 'entered']) ?? quantities[k];
      final load = q('load') ?? q('mass');
      final count = q('reps');
      final rest = [
        for (final k in quantities.keys)
          if (!{'load', 'mass', 'reps'}.contains(k))
            f.quantity(q('$k'), digits: 3),
      ];
      return [
        if (load != null && count != null)
          '${f.quantity(load, digits: 3)} × ${f.number(at(count, ['value']))}'
        else ...[
          if (load != null) f.quantity(load, digits: 3),
          if (count != null) f.s.reps(f.number(at(count, ['value']))),
        ],
        ...rest,
      ].join(' · ');
    }

    final status = set['status'];
    final role = set['role'];
    final actual = text(set['actuals']);
    final target = text(set['targets']);
    final rpe = at(set, ['observations', 'rpe', 'value']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Muted(
              role == 'work'
                  ? f.s.setNumber(set['ordinal']!)
                  : f.s.role('$role'),
            ),
          ),
          Expanded(
            child: Text(
              status == 'completed'
                  ? actual
                  : '${target.isEmpty ? '' : '$target · '}${f.s.setStatus('$status')}',
              style: status == 'completed'
                  ? null
                  : TextStyle(color: Theme.of(context).disabledColor),
            ),
          ),
          if (rpe != null) Muted('RPE ${f.number(rpe)}'),
        ],
      ),
    );
  }
}
