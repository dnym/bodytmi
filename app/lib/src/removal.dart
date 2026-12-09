import 'dart:io';

import 'package:bodytmi_core/bodytmi_core.dart';
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'l10n/strings.dart';
import 'profile.dart';
import 'quick_entry.dart' show stamp;
import 'widgets.dart';

/// A ⋮ menu to archive (or restore) and delete one catalog record of
/// [kind] (`gym`, `equipment`, `instance`, `exercise`, `implementation`,
/// `measure`, `preset`, `family`) through the `archive`, `unarchive`,
/// `usage` and `delete` commands of that kind.
final class CatalogRecordMenu extends StatelessWidget {
  const CatalogRecordMenu({
    super.key,
    required this.kind,
    required this.id,
    required this.name,
    required this.archived,
    this.onChanged,
  });
  final String kind, id, name;
  final bool archived;

  /// Called after a change with `archive`, `restore` or `delete`, for lists
  /// that hold their own copy of the records.
  final void Function(String action)? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return PopupMenuButton<String>(
      tooltip: s.moreOptions,
      onSelected: (v) async {
        final String? done;
        if (v == 'archive') {
          done = await archiveCatalogRecord(context, kind, id)
              ? 'archive'
              : null;
        } else if (v == 'restore') {
          done = await _write(context, '$kind unarchive', {'id': id})
              ? 'restore'
              : null;
        } else {
          done = await removeCatalogRecord(
            context,
            kind,
            id,
            name,
            archived: archived,
          );
        }
        if (done != null) onChanged?.call(done);
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: archived ? 'restore' : 'archive',
          child: Text(archived ? s.restoreWorkout : s.archiveWorkout),
        ),
        PopupMenuItem(value: 'delete', child: Text(s.deleteWorkout)),
      ],
    );
  }
}

Future<bool> _write(
  BuildContext context,
  String command,
  Map<String, Object?> fields,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ProfileScope.of(context).write<Object?>(command, fields);
    return true;
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Archives one catalog record now; true when done.
Future<bool> archiveCatalogRecord(
  BuildContext context,
  String kind,
  String id,
) => _write(context, '$kind archive', {
  'id': id,
  'at': isoInstant(DateTime.now()),
});

/// Deletes an unused record after confirmation. A used one whose uses
/// all exist because of it (observations, variants, equipment, a gym on
/// logged workouts) is archived first, then deleted with that history
/// after a warning and a backup; any other use can only be archived.
/// Returns `delete` or `archive` for what was done, else null.
Future<String?> removeCatalogRecord(
  BuildContext context,
  String kind,
  String id,
  String name, {
  bool archived = false,
}) async {
  final s = S.of(context);
  final Map<String, Object?> usage;
  try {
    usage = await ProfileScope.of(context)
        .call<Map<String, Object?>>('$kind usage', {'id': id});
  } on BodyTmiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
    return null;
  }
  if (!context.mounted) return null;
  if (usage['canDelete'] == true) {
    if (!await confirmDeleteForGood(
          context,
          title: s.deleteItemTitle(name),
          body: s.unusedRecordBody,
        ) ||
        !context.mounted) {
      return null;
    }
    return await _write(context, '$kind delete', {'id': id, 'confirm': true})
        ? 'delete'
        : null;
  }
  if (usage['canDeleteWithHistory'] == true) {
    final parts = [
      for (final MapEntry(:key, :value)
          in ((usage['withHistory'] as Map?) ?? const {}).entries)
        s.cascadePart('$key', value as int),
    ].join(', ');
    if (!archived) {
      final choice = await askArchiveOrDelete(
        context,
        title: s.cannotDeleteWorkout(name),
        body: s.archiveFirstWithHistory(parts),
      );
      if (choice != ArchiveOrDelete.archive || !context.mounted) return null;
      return await archiveCatalogRecord(context, kind, id) ? 'archive' : null;
    }
    if (!await confirmDeleteForGood(
          context,
          title: s.deleteWithHistoryTitle(name),
          body: s.deleteCatalogWithHistoryBody(parts),
        ) ||
        !context.mounted) {
      return null;
    }
    final profile = ProfileScope.of(context);
    try {
      await backupBeforeDelete(profile);
    } on BodyTmiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return null;
    }
    if (!context.mounted) return null;
    return await _write(context, '$kind delete', {
          'id': id,
          'confirm': true,
          'withHistory': true,
        })
        ? 'delete'
        : null;
  }
  final choice = await askArchiveOrDelete(
    context,
    title: s.cannotDeleteWorkout(name),
    body: s.recordInUseBody(
      '${usage['historyReason'] ?? usage['reason'] ?? ''}',
    ),
    canArchive: !archived,
  );
  if (choice != ArchiveOrDelete.archive || !context.mounted) return null;
  return await archiveCatalogRecord(context, kind, id) ? 'archive' : null;
}

/// How many `before-delete-*` backups [backupBeforeDelete] keeps.
const keptDeleteBackups = 3;

/// Saves a native backup of the whole profile to
/// `recovery/before-delete-<time>` beside it before a delete that takes
/// history with it, keeping the [keptDeleteBackups] newest.
Future<void> backupBeforeDelete(ProfileClient profile) async {
  final dir = Directory('${File(profile.path).parent.path}/recovery');
  await dir.create(recursive: true);
  await profile.call<Object?>('backup create', {
    'destination': '${dir.path}/before-delete-${stamp(DateTime.now())}',
  });
  final old = [
    await for (final e in dir.list())
      if (e is Directory && e.path.split('/').last.startsWith('before-delete-'))
        e,
  ]..sort((a, b) => b.path.compareTo(a.path));
  for (final e in old.skip(keptDeleteBackups)) {
    await e.delete(recursive: true);
  }
}
