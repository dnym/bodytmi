part of 'practice.dart';

/// The built-in meditation practice's ID.
const meditationId = 'meditation';

/// Meditation as first set up: 5, 15 and 25 minute buttons, ten seconds to
/// settle in, a bell when the time starts and a gong when it is up.
Map<String, Object?> defaultMeditation(S s) => {
  'id': meditationId,
  'name': s.meditation,
  'kind': 'meditation',
  'preparationSeconds': 10,
  'presets': [300, 900, 1500],
  'sounds': {
    'start': {'builtIn': 'bell'},
    'end': {'builtIn': 'gong'},
  },
};

/// `5 min`, or `2:30` for a duration that is not whole minutes.
String presetLabel(int seconds) => seconds % 60 == 0
    ? '${seconds ~/ 60} min'
    : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// `25:32`, or `1:05:10` past an hour.
String trackLength(int? seconds) {
  if (seconds == null) return '–:––';
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60, sec = seconds % 60;
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

String _soundLabel(S s, Object? sound) => switch (sound) {
  {'builtIn': final String id} => s.soundName(id),
  {'title': final String title} => title,
  _ => s.none,
};

/// One line describing the bells and settling-in time.
String bellSummary(S s, Map<String, Object?> practice) {
  final sounds = (practice['sounds'] as Map?) ?? const {};
  final interval = sounds['interval'] as Map?;
  final parts = [
    if (sounds['start'] != null)
      s.summaryStart(_soundLabel(s, sounds['start'])),
    if (interval != null)
      s.summaryEvery(
        _soundLabel(s, interval['sound']),
        (interval['everySeconds']! as int) ~/ 60,
      ),
    if (sounds['end'] != null) s.summaryEnd(_soundLabel(s, sounds['end'])),
  ];
  final settle = practice['preparationSeconds'] as int?;
  final text = parts.isEmpty ? s.noBells : parts.join(' · ');
  return settle == null ? text : '$text · ${s.summarySettle(settle)}';
}

/// Publishes [practice] as the next revision of the meditation practice.
Future<bool> _publishMeditation(
  BuildContext context,
  Map<String, Object?> practice,
  int expectedRevision,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ProfileScope.of(context).write('practice define', {
      'practice': practice,
      'expectedRevision': expectedRevision,
    });
    return true;
  } on BodyTmiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Offers meditation when it is not set up yet.
final class _AddMeditationCard extends StatelessWidget {
  const _AddMeditationCard();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SectionCard(
      title: s.meditation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Muted(s.meditationNote),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () =>
                _publishMeditation(context, defaultMeditation(s), 0),
            child: Text(s.addMeditation),
          ),
        ],
      ),
    );
  }
}

/// Meditation: one-tap timer durations with bells, and your own guided
/// recordings, each a wide button with its length. Durations and tracks
/// are part of the practice, so changing them publishes a new revision
/// (earlier sessions keep theirs).
final class _MeditationCard extends StatelessWidget {
  const _MeditationCard({required this.revision});
  final Map<String, Object?> revision;

  Map<String, Object?> get practice =>
      revision['practice']! as Map<String, Object?>;
  int get number => revision['revision']! as int;

  List<int> get presets =>
      [for (final v in (practice['presets'] as List?) ?? const []) v as int]
        ..sort();

  List<Map<String, Object?>> get tracks => [
    for (final t in (practice['playlist'] as List?) ?? const [])
      t as Map<String, Object?>,
  ];

  Future<void> _change(
    BuildContext context,
    Map<String, Object?> Function(Map<String, Object?>) edit,
  ) => _publishMeditation(context, edit({...practice}), number);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall;
    return SectionCard(
      title: s.meditation,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.soundSettings,
            icon: const Icon(Icons.more_horiz),
            onPressed: () => _settings(context),
          ),
          PracticeMenu(practice: practice, archived: false),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.meditationTimer, style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                GestureDetector(
                  onLongPress: () => _removePreset(context, p),
                  child: FilledButton.tonal(
                    key: ValueKey('preset-$p'),
                    onPressed: () => _start(context, durationSeconds: p),
                    child: Text(presetLabel(p)),
                  ),
                ),
              FilledButton.tonalIcon(
                key: const ValueKey('open-ended'),
                onPressed: () => _start(context, openEnded: true),
                icon: const Icon(Icons.all_inclusive, size: 18),
                label: Text(s.openEndedSession),
              ),
              OutlinedButton(
                key: const ValueKey('add-preset'),
                onPressed: () => _addPreset(context),
                child: Semantics(
                  label: s.addDurationTooltip,
                  child: const Icon(Icons.add, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => _settings(context),
            child: Muted(bellSummary(s, practice)),
          ),
          if (presets.isNotEmpty) Muted(s.removePresetHint),
          const SizedBox(height: 16),
          Text(s.guidedAudio, style: heading),
          const SizedBox(height: 8),
          for (final t in tracks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: ValueKey('track-${t['id']}'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onPressed: () => _startTrack(context, t),
                      child: Row(
                        children: [
                          const Icon(Icons.headphones, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${t['title']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            trackLength(t['durationSeconds'] as int?),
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
                    onSelected: (v) => v == 'relink'
                        ? _relink(context, t)
                        : _removeTrack(context, t),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'relink', child: Text(s.relink)),
                      PopupMenuItem(value: 'remove', child: Text(s.remove)),
                    ],
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add-audio'),
              onPressed: () => _addTrack(context),
              icon: const Icon(Icons.add),
              label: Text(s.addAudio),
            ),
          ),
          Muted(s.audioLinkedNote),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _PracticeCard._logFor(context, revision),
              child: Text(s.logWithoutTimer),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _start(
    BuildContext context, {
    int? durationSeconds,
    String? trackId,
    bool openEnded = false,
  }) => _PracticeCard._startFor(
    context,
    revision,
    durationSeconds: durationSeconds,
    trackId: trackId,
    openEnded: openEnded,
    autoStart: true,
  );

  Future<void> _startTrack(
    BuildContext context,
    Map<String, Object?> track,
  ) async {
    final s = S.of(context);
    // A file moved or deleted since it was linked cannot play: offer to
    // relink it rather than starting a silent session.
    if (await meditationAudio.probe('${track['file']}') == null) {
      if (!context.mounted) return;
      final relink = await showDialog<bool>(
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
      if (relink == true && context.mounted) await _relink(context, track);
      return;
    }
    if (context.mounted) await _start(context, trackId: '${track['id']}');
  }

  Future<void> _addPreset(BuildContext context) async {
    final chosen = await showDialog<(int, bool)>(
      context: context,
      builder: (_) => const _DurationDialog(),
    );
    if (chosen == null || !context.mounted) return;
    final (seconds, keep) = chosen;
    if (!keep) return _start(context, durationSeconds: seconds);
    if (presets.contains(seconds)) return;
    await _change(
      context,
      (p) => {
        ...p,
        'presets': [...presets, seconds],
      },
    );
  }

  Future<void> _removePreset(BuildContext context, int seconds) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.removePresetTitle(presetLabel(seconds))),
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
    );
    if (ok != true || !context.mounted) return;
    final rest = [...presets]..remove(seconds);
    await _change(context, (p) {
      if (rest.isEmpty) return {...p}..remove('presets');
      return {...p, 'presets': rest};
    });
  }

  /// The playlist entry for a picked file, keeping [id].
  static Map<String, Object?> _trackOf(String id, LinkedAudio a) {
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

  Future<void> _addTrack(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    final picked = await meditationAudio.pick();
    if (picked == null || !context.mounted) return;
    final id = freshId(picked.name.replaceAll(RegExp(r'\.[^.]*$'), ''), {
      for (final t in tracks) '${t['id']}',
    }, fallback: 'track');
    final track = _trackOf(id.length > 100 ? id.substring(0, 100) : id, picked);
    if (track['durationSeconds'] == null) {
      messenger.showSnackBar(SnackBar(content: Text(s.audioLengthUnknown)));
    }
    await _change(
      context,
      (p) => {
        ...p,
        'playlist': [...tracks, track],
      },
    );
  }

  Future<void> _relink(BuildContext context, Map<String, Object?> old) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    final picked = await meditationAudio.pick();
    if (picked == null || !context.mounted) return;
    final track = _trackOf('${old['id']}', picked);
    final ok = await _change(
      context,
      (p) => {
        ...p,
        'playlist': [for (final t in tracks) t['id'] == old['id'] ? track : t],
      },
    );
    if (old['sha256'] != null &&
        picked.sha256 != null &&
        old['sha256'] != picked.sha256) {
      messenger.showSnackBar(SnackBar(content: Text(s.audioDifferentFile)));
    }
    return ok;
  }

  Future<void> _removeTrack(
    BuildContext context,
    Map<String, Object?> track,
  ) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.removeTrackTitle('${track['title']}')),
        content: Text(s.removeTrackBody),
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
    );
    if (ok != true || !context.mounted) return;
    final rest = [
      for (final t in tracks)
        if (t['id'] != track['id']) t,
    ];
    await _change(context, (p) {
      if (rest.isEmpty) return {...p}..remove('playlist');
      return {...p, 'playlist': rest};
    });
  }

  Future<void> _settings(BuildContext context) async {
    final next = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BellSheet(practice: practice),
    );
    if (next == null || !context.mounted) return;
    await _change(context, (_) => next);
  }
}

/// Asks for a duration in minutes: add it as a button, or start once.
final class _DurationDialog extends StatefulWidget {
  const _DurationDialog();

  @override
  State<_DurationDialog> createState() => _DurationDialogState();
}

final class _DurationDialogState extends State<_DurationDialog> {
  final text = TextEditingController();

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  int? get _seconds {
    final n = int.tryParse(text.text.trim());
    return n != null && n >= 1 && n <= 600 ? n * 60 : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final seconds = _seconds;
    return AlertDialog(
      title: Text(s.addDuration),
      content: TextField(
        key: const ValueKey('duration-minutes'),
        controller: text,
        autofocus: true,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: s.minutesLabel,
          suffixText: 'min',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: seconds == null
              ? null
              : () => Navigator.pop(context, (seconds, false)),
          child: Text(s.startOnce),
        ),
        FilledButton(
          onPressed: seconds == null
              ? null
              : () => Navigator.pop(context, (seconds, true)),
          child: Text(s.add),
        ),
      ],
    );
  }
}

/// Bells (start, interval, end) and settling-in time; returns the edited
/// practice. Choosing a bell plays it.
final class _BellSheet extends StatefulWidget {
  const _BellSheet({required this.practice});
  final Map<String, Object?> practice;

  @override
  State<_BellSheet> createState() => _BellSheetState();
}

final class _BellSheetState extends State<_BellSheet> {
  late final sounds = <String, Object?>{
    ...((widget.practice['sounds'] as Map<String, Object?>?) ?? const {}),
  };
  late int? settle = widget.practice['preparationSeconds'] as int?;
  late int? every = (sounds['interval'] as Map?)?['everySeconds'] as int?;
  late Map<String, Object?>? intervalSound =
      ((sounds['interval'] as Map?)?['sound'] as Map<String, Object?>?) ??
      const {'builtIn': 'bell'};

  Future<void> _preview(Map<String, Object?>? sound) async {
    final file = await soundFile(sound);
    if (file != null) await meditationAudio.play('preview', file);
  }

  @override
  void dispose() {
    meditationAudio.stop('preview');
    super.dispose();
  }

  Widget _soundChoice(
    String label,
    Map<String, Object?>? current,
    ValueChanged<Map<String, Object?>?> onChanged, {
    bool allowNone = true,
  }) {
    final s = S.of(context);
    final own = current != null && current['builtIn'] == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (allowNone)
              ChoiceChip(
                label: Text(s.none),
                selected: current == null,
                onSelected: (_) => onChanged(null),
              ),
            for (final id in builtInSounds)
              ChoiceChip(
                label: Text(s.soundName(id)),
                selected: current?['builtIn'] == id,
                onSelected: (_) {
                  final sound = {'builtIn': id};
                  onChanged(sound);
                  _preview(sound);
                },
              ),
            ChoiceChip(
              label: Text(own ? '${current['title']}' : s.ownSoundFile),
              selected: own,
              onSelected: (_) async {
                final picked = await meditationAudio.pick();
                if (picked == null || !mounted) return;
                final title = picked.name.length > 200
                    ? picked.name.substring(0, 200)
                    : picked.name;
                final sound = {
                  'title': title,
                  'file': picked.file,
                  'sha256': ?picked.sha256,
                };
                onChanged(sound);
                _preview(sound);
              },
            ),
          ],
        ),
      ],
    );
  }

  Map<String, Object?> _result() {
    final next = <String, Object?>{
      if (sounds['start'] != null) 'start': sounds['start'],
      if (every != null)
        'interval': {'everySeconds': every, 'sound': intervalSound},
      if (sounds['end'] != null) 'end': sounds['end'],
    };
    final p = {...widget.practice, 'sounds': next};
    if (next.isEmpty) p.remove('sounds');
    if (settle == null) {
      p.remove('preparationSeconds');
    } else {
      p['preparationSeconds'] = settle;
    }
    return p;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.soundSettings,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(s.settleIn, style: Theme.of(context).textTheme.titleSmall),
            Muted(s.settleInNote),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              children: [
                for (final v in const [null, 10, 30, 60])
                  ChoiceChip(
                    label: Text(v == null ? s.off : '$v s'),
                    selected: settle == v,
                    onSelected: (_) => setState(() => settle = v),
                  ),
              ],
            ),
            _soundChoice(
              s.startSound,
              sounds['start'] as Map<String, Object?>?,
              (v) => setState(() => sounds['start'] = v),
            ),
            const SizedBox(height: 12),
            Text(
              s.intervalSound,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              children: [
                for (final v in const [null, 300, 600, 900])
                  ChoiceChip(
                    label: Text(v == null ? s.off : s.everyMinutes(v ~/ 60)),
                    selected: every == v,
                    onSelected: (_) => setState(() => every = v),
                  ),
              ],
            ),
            if (every != null)
              _soundChoice(
                s.intervalSound,
                intervalSound,
                (v) => setState(() => intervalSound = v),
                allowNone: false,
              ),
            _soundChoice(
              s.endSound,
              sounds['end'] as Map<String, Object?>?,
              (v) => setState(() => sounds['end'] = v),
            ),
            const SizedBox(height: 12),
            Muted(s.bellsOnlyTimer),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('save-bells'),
              onPressed: () => Navigator.pop(context, _result()),
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
