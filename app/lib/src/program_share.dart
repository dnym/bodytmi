import 'dart:convert';
import 'dart:typed_data';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'backup.dart' show fileTransfer;
import 'exercise_dataset.dart';
import 'format.dart';
import 'gyms.dart' show freeId;
import 'l10n/strings.dart';
import 'profile.dart';
import 'widgets.dart';

/// The format of a shared program file (`program share`).
const sharedProgramFormat = 'bodytmi-catalog-import/1';

/// Sends program [programId] as a file to another app ([save]: keeps it as
/// a file). The file holds the program, its workouts and what they need;
/// nothing that was logged.
Future<void> shareProgram(
  BuildContext context,
  String programId,
  String name, {
  bool save = false,
}) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final saved = S.of(context).savedProgramFile;
  try {
    final document = await profile.call<Map<String, Object?>>('program share', {
      'programId': programId,
    });
    final file =
        '${freeId(name, const [], fallback: 'program')}.bodytmi-program.json';
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(document)),
    );
    if (save) {
      if (await fileTransfer.save(file, bytes)) {
        messenger.showSnackBar(SnackBar(content: Text(saved)));
      }
    } else {
      await fileTransfer.share(file, bytes);
    }
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Imports a shared program file chosen from the phone's files.
Future<void> pickSharedProgram(BuildContext context) async {
  final bytes = await fileTransfer.pick();
  if (bytes == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  final Object? document;
  try {
    if (bytes.length > 8 * 1024 * 1024) throw const FormatException();
    document = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    messenger.showSnackBar(SnackBar(content: Text(s.notASharedProgram)));
    return;
  }
  if (document is! Map<String, Object?> ||
      document['format'] != sharedProgramFormat) {
    messenger.showSnackBar(SnackBar(content: Text(s.notASharedProgram)));
    return;
  }
  await importSharedProgram(context, document);
}

/// Shows what a shared program file adds, then imports it all or nothing
/// as a program of your own.
Future<void> importSharedProgram(
  BuildContext context,
  Map<String, Object?> document,
) async {
  final profile = ProfileScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    final blueprints = document['blueprints'];
    final shared = blueprints is List && blueprints.length == 1
        ? blueprints.single
        : null;
    if (shared is! Map || shared['program'] == null) {
      throw BodyTmiException('invalid', s.notASharedProgram);
    }
    final taken = {
      for (final r in await profile.call<List<Object?>>('program list'))
        '${at(r, ['definition', 'id'])}',
      for (final r in await profile.call<List<Object?>>('blueprint instances'))
        '${(r! as Map)['id']}',
    };
    final request = <String, Object?>{
      'document': document,
      'name': freeId('${shared['name']}', taken, fallback: 'program'),
      'exerciseDataset': await exerciseDataset(),
    };
    final preview = await profile.call<Map<String, Object?>>(
      'program import-preview',
      request,
    );
    final names = {
      for (final e
          in ((document['exercises'] as List?) ?? const <Object?>[])
              .cast<Map<String, Object?>>())
        '${e['id']}': '${e['name'] ?? prettyId('${e['id']}')}',
    };
    String exercises(String status) => [
      for (final e in at(preview, ['catalog', 'entries'])! as List)
        if ((e as Map)['kind'] == 'exercise' && e['status'] == status)
          names['${e['id']}'],
    ].join(', ');
    final added = exercises('new');
    final kept = exercises('changed');
    final library = preview['libraryExercises']! as int;
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.importSharedProgramTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${shared['name']}'),
            const SizedBox(height: 8),
            Text(s.sharedProgramWorkouts((preview['workouts']! as Map).length)),
            if (library != 0) Text(s.sharedProgramLibrary(library)),
            if (added.isNotEmpty) Text(s.sharedProgramNewExercises(added)),
            if (kept.isNotEmpty) Muted(s.sharedProgramKept(kept)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(s.import),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await profile.write('program import', {...request, 'confirm': true});
    messenger.showSnackBar(
      SnackBar(content: Text(s.programImported('${shared['name']}'))),
    );
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}
