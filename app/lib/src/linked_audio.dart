import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';
import 'meditation_audio.dart';
import 'workout_model.dart' show freshId;

/// `25:32`, or `1:05:10` past an hour.
String trackLength(int? seconds) {
  if (seconds == null) return '–:––';
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60, sec = seconds % 60;
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// The track for a picked file, keeping [id].
Map<String, Object?> linkedTrack(String id, LinkedAudio a) {
  final ms = a.durationMilliseconds;
  final title = a.name.length > 200 ? a.name.substring(0, 200) : a.name;
  return {
    'id': id,
    'title': title,
    'file': a.file,
    'sha256': ?a.sha256,
    if (ms != null && ms >= 500) 'durationSeconds': (ms / 1000).round(),
  };
}

/// Links a file and passes [tracks] with it added to [save].
Future<void> addLinkedTrack(
  BuildContext context,
  List<Map<String, Object?>> tracks,
  Future<void> Function(List<Map<String, Object?>> tracks) save, {
  bool lengthMatters = true,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  final picked = await meditationAudio.pick();
  if (picked == null || !context.mounted) return;
  final id = freshId(picked.name.replaceAll(RegExp(r'\.[^.]*$'), ''), {
    for (final t in tracks) '${t['id']}',
  }, fallback: 'track');
  final track = linkedTrack(
    id.length > 100 ? id.substring(0, 100) : id,
    picked,
  );
  if (lengthMatters && track['durationSeconds'] == null) {
    messenger.showSnackBar(SnackBar(content: Text(s.audioLengthUnknown)));
  }
  await save([...tracks, track]);
}

/// Points [old] at a newly picked file and says so when it is another one.
Future<void> relinkTrack(
  BuildContext context,
  List<Map<String, Object?>> tracks,
  Map<String, Object?> old,
  Future<void> Function(List<Map<String, Object?>> tracks) save,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  final picked = await meditationAudio.pick();
  if (picked == null || !context.mounted) return;
  final track = linkedTrack('${old['id']}', picked);
  await save([for (final t in tracks) t['id'] == old['id'] ? track : t]);
  if (old['sha256'] != null &&
      picked.sha256 != null &&
      old['sha256'] != picked.sha256) {
    messenger.showSnackBar(SnackBar(content: Text(s.audioDifferentFile)));
  }
}

/// Whether the track's file can still be read. A file moved or deleted
/// since it was linked cannot play: offers [relink] instead of silence.
Future<bool> trackReadable(
  BuildContext context,
  Map<String, Object?> track,
  Future<void> Function() relink,
) async {
  if (await meditationAudio.probe('${track['file']}') != null) return true;
  if (!context.mounted) return false;
  final s = S.of(context);
  final wanted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('${track['title']}'),
      content: Text(s.audioMissing('${track['title']}')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.relink),
        ),
      ],
    ),
  );
  if (wanted == true && context.mounted) await relink();
  return false;
}

/// Asks before removing a link; [body] says what stays.
Future<bool> confirmRemoveTrack(
  BuildContext context,
  Map<String, Object?> track,
  String body,
) async {
  final s = S.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.removeTrackTitle('${track['title']}')),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.remove),
            ),
          ],
        ),
      ) ==
      true;
}

/// One linked file: a wide button with its title and length, and a menu to
/// relink or remove it.
final class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.icon,
    required this.onPlay,
    required this.onRelink,
    required this.onRemove,
  });
  final Map<String, Object?> track;
  final IconData icon;
  final VoidCallback onPlay, onRelink, onRemove;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              key: ValueKey('track-${track['id']}'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              onPressed: onPlay,
              child: Row(
                children: [
                  Icon(icon, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${track['title']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    trackLength(track['durationSeconds'] as int?),
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: s.moreOptions,
            onSelected: (v) => v == 'relink' ? onRelink() : onRemove(),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'relink', child: Text(s.relink)),
              PopupMenuItem(value: 'remove', child: Text(s.remove)),
            ],
          ),
        ],
      ),
    );
  }
}
