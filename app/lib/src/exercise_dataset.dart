import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n/strings.dart';
import 'profile.dart';
import 'widgets.dart';

/// The shipped exercise reference dataset (OpenExerciseDB), copied from the
/// app bundle on first use (the commands read a file path).
Future<String> exerciseDatasetFile() async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}/openexercisedb.json.gz');
  final bytes = await rootBundle.load('assets/exercise-dataset.bin');
  if (!await file.exists() || await file.length() != bytes.lengthInBytes) {
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
  }
  return file.path;
}

/// Where the exercise dataset file comes from; tests point it elsewhere.
Future<String> Function() exerciseDataset = exerciseDatasetFile;

/// How a dataset text was written, as a short label, or null for text
/// written by people.
String? textStatusLabel(S s, String? status) => switch (status) {
  'ai_reviewed' => s.aiWrittenReviewed,
  'ai_authored' || 'ai_raw' => s.aiWritten,
  'upstream_unreviewed' => s.unreviewedText,
  _ => null,
};

/// Facts about an exercise copied from the dataset: muscles, equipment and
/// its description, labelled when AI-written, with the source and licence.
final class ExerciseInfo extends StatefulWidget {
  const ExerciseInfo({super.key, required this.datasetId});
  final String datasetId;

  @override
  State<ExerciseInfo> createState() => _ExerciseInfoState();
}

final class _ExerciseInfoState extends State<ExerciseInfo> {
  Map<String, Object?>? info;
  bool failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (info != null || failed) return;
    final profile = ProfileScope.of(context);
    () async {
      try {
        final shown = await profile.pure<Map<String, Object?>>(
          'exercise dataset-show',
          {'dataset': await exerciseDataset(), 'id': widget.datasetId},
        );
        if (mounted) setState(() => info = shown);
      } on Object {
        if (mounted) setState(() => failed = true);
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final i = info;
    if (i == null) return const SizedBox.shrink();
    List<String> names(String key) => [
      for (final x in (i[key] as List?) ?? const []) '$x',
    ];
    final label = textStatusLabel(s, i['textStatus'] as String?);
    final dataset = (i['dataset'] as Map?) ?? const {};
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(s.aboutThisExercise),
      subtitle: Text(names('primaryNames').join(', ')),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        Text(s.primaryMuscles(names('primaryNames').join(', '))),
        if (names('secondaryNames').isNotEmpty)
          Text(s.secondaryMuscles(names('secondaryNames').join(', '))),
        if (names('equipmentNames').isNotEmpty)
          Text(s.usesEquipment(names('equipmentNames').join(', '))),
        if (i['description'] case final String text) ...[
          const SizedBox(height: 8),
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.auto_awesome, size: 16),
                label: Text(label),
              ),
            ),
          Text(text),
        ],
        const SizedBox(height: 8),
        Muted(
          s.exerciseSource(
            '${dataset['name'] ?? ''}',
            '${dataset['license'] ?? ''}',
          ),
        ),
      ],
    );
  }
}
