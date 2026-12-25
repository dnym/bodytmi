import 'dart:async';

import 'package:bodytmi_core/bodytmi_core.dart' show BodyTmiException;
import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'linked_audio.dart';
import 'meditation_audio.dart';
import 'practice.dart' show openPractices;
import 'profile.dart';
import 'quick_entry.dart' show entryId;
import 'widgets.dart';

/// The sleep timers offered, in minutes; none plays the whole file once.
const sleepTimers = [15, 30, 45, 60, 90];

/// Your own audio for falling asleep: it plays with the screen off, stops
/// by the sleep timer (fading out) or at its end, and nothing rings or asks
/// anything afterwards. Starting it is noted for that night; it says
/// nothing about when you slept.
final class FallAsleepCard extends StatefulWidget {
  const FallAsleepCard({
    super.key,
    required this.revision,
    required this.plays,
    required this.now,
  });

  /// `sleep audio`.
  final Map<String, Object?> revision;

  /// Recent `sleep plays`, oldest first.
  final List<Map<String, Object?>> plays;
  final DateTime Function() now;

  @override
  State<FallAsleepCard> createState() => _FallAsleepCardState();
}

final class _FallAsleepCardState extends State<FallAsleepCard> {
  LongAudio? playing;
  Timer? _poll;
  bool _busy = false;

  Map<String, Object?> get _audio =>
      widget.revision['audio']! as Map<String, Object?>;
  List<Map<String, Object?>> get _tracks => [
    for (final t in _audio['tracks']! as List) t as Map<String, Object?>,
  ];
  int? get _minutes => _audio['timerMinutes'] as int?;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    // The audio plays on; only the display stops.
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final a = await meditationAudio.longStatus();
    final now =
        a != null &&
            a.tag == sleepAudioTag &&
            const {'starting', 'playing', 'paused'}.contains(a.state)
        ? a
        : null;
    if (mounted && now != playing) setState(() => playing = now);
  }

  Future<bool> _write(String command, Map<String, Object?> fields) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ProfileScope.of(context).write(command, fields);
      return true;
    } on BodyTmiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return false;
    }
  }

  Future<void> _save(List<Map<String, Object?>> tracks, int? minutes) =>
      _write('sleep set-audio', {
        'audio': {'tracks': tracks, 'timerMinutes': ?minutes},
        'expectedRevision': widget.revision['revision'],
      });

  Future<void> _relink(Map<String, Object?> track) =>
      relinkTrack(context, _tracks, track, (t) => _save(t, _minutes));

  Future<void> _play(Map<String, Object?> track) async {
    if (_busy) return;
    _busy = true;
    try {
      final messenger = ScaffoldMessenger.of(context);
      final failed = Fmt.of(context).s.audioCannotPlay;
      if (!await trackReadable(context, track, () => _relink(track))) return;
      final minutes = _minutes;
      final ok = await meditationAudio.startLong(
        sleepAudioTag,
        '${track['file']}',
        title: '${track['title']}',
        stopAfterMilliseconds: minutes == null ? null : minutes * 60000,
      );
      if (!ok) {
        messenger.showSnackBar(SnackBar(content: Text(failed)));
        return;
      }
      if (!mounted) return;
      final at = widget.now();
      await _write('sleep play', {
        'id': entryId('audio', at),
        'at': isoInstant(at),
        'trackId': track['id'],
        'timerMinutes': ?minutes,
      });
      await _refresh();
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = Fmt.of(context);
    final s = f.s;
    final theme = Theme.of(context);
    final a = playing;
    return SectionCard(
      title: s.fallAsleep,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Muted(s.fallAsleepNote),
          const SizedBox(height: 12),
          if (a != null) ...[
            Row(
              key: const ValueKey('sleep-playing'),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.title,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Muted(
                        a.remainingMilliseconds == null
                            ? trackLength(
                                (a.positionMilliseconds / 1000).round(),
                              )
                            : s.audioStopsIn(
                                trackLength(
                                  (a.remainingMilliseconds! / 1000).ceil(),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: a.state == 'paused' ? s.resume : s.pause,
                  icon: Icon(
                    a.state == 'paused' ? Icons.play_arrow : Icons.pause,
                  ),
                  onPressed: () async {
                    await (a.state == 'paused'
                        ? meditationAudio.resumeLong(sleepAudioTag)
                        : meditationAudio.pauseLong(sleepAudioTag));
                    await _refresh();
                  },
                ),
                IconButton(
                  tooltip: s.stop,
                  icon: const Icon(Icons.stop),
                  onPressed: () async {
                    await meditationAudio.stopLong(sleepAudioTag);
                    await _refresh();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_tracks.isNotEmpty) ...[
            Text(s.sleepTimer, style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final m in <int?>[
                  null,
                  ...{...sleepTimers, ?_minutes}.toList()..sort(),
                ])
                  ChoiceChip(
                    key: ValueKey('sleep-timer-${m ?? 'whole'}'),
                    label: Text(m == null ? s.wholeTrack : '$m min'),
                    selected: _minutes == m,
                    onSelected: (_) => _save(_tracks, m),
                  ),
              ],
            ),
            Muted(_minutes == null ? s.wholeTrackNote : s.sleepTimerNote),
            const SizedBox(height: 12),
            for (final t in _tracks)
              TrackRow(
                track: t,
                icon: Icons.bedtime_outlined,
                onPlay: () => _play(t),
                onRelink: () => _relink(t),
                onRemove: () async {
                  if (!await confirmRemoveTrack(
                    context,
                    t,
                    s.removeSleepTrackBody,
                  )) {
                    return;
                  }
                  await _save([
                    for (final x in _tracks)
                      if (x['id'] != t['id']) x,
                  ], _minutes);
                },
              ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add-sleep-audio'),
              onPressed: () => addLinkedTrack(
                context,
                _tracks,
                (t) => _save(t, _minutes),
                lengthMatters: false,
              ),
              icon: const Icon(Icons.add),
              label: Text(s.addAudio),
            ),
          ),
          Muted(s.audioLinkedNote),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => openPractices(context),
              child: Text(s.deepRestInPractices),
            ),
          ),
          for (final p in widget.plays.reversed.take(3))
            Row(
              children: [
                Expanded(
                  child: Muted(
                    s.audioPlayedAt(
                      '${p['title']}',
                      '${f.shortDate('${p['at']}'.substring(0, 10))} '
                          '${f.clock(p['at'])}',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.remove,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _write('sleep play-delete', {
                    'id': p['id'],
                    'confirm': true,
                  }),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
