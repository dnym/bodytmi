import 'diary.dart' show checkDate;
import 'diet.dart' show addDays;
import 'errors.dart';
import 'instant.dart';

/// Checks a list of linked audio files (a practice playlist, or the audio
/// for falling asleep) of at most 200 tracks: {id, title, file, sha256?,
/// durationSeconds?}. The app stores the reference, never the audio.
List<Map<String, Object?>> parseAudioTracks(Object? input, String label) {
  if (input is! List) invalid('$label is a list.');
  if (input.length > 200) invalid('$label has at most 200 tracks.');
  final ids = <String>{};
  return List.unmodifiable([
    for (final t in input)
      () {
        final x = jsonObject(t, 'track');
        checkKeys(x, {'id', 'title', 'file', 'sha256', 'durationSeconds'});
        if (!ids.add(identifier(x, 'id')))
          invalid('Duplicate track ${x['id']}.');
        final title = requiredString(x, 'title');
        if (title.length > 200) invalid('A track title is at most 200.');
        final file = requiredString(x, 'file');
        if (file.length > 1000) invalid('A track file is at most 1000.');
        final hash = x['sha256'];
        if (hash != null &&
            (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)))
          invalid('A track sha256 is 64 lowercase hex digits.');
        final d = x['durationSeconds'];
        if (d != null && (d is! int || d < 1 || d > 86400))
          invalid('A track duration is 1–86400 seconds.');
        return x;
      }(),
  ]);
}

int? _timer(Map<String, Object?> j) {
  final t = j['timerMinutes'];
  if (t != null && (t is! int || t < 1 || t > 720))
    invalid('timerMinutes is from 1 to 720; leave it out for the whole track.');
  return t as int?;
}

/// Your own audio for falling asleep (music, rain, a story, yoga nidra) and
/// the sleep timer last chosen: minutes, or none to play a track to its end.
final class SleepAudio {
  SleepAudio._(this.tracks, this.timerMinutes);
  factory SleepAudio.fromJson(Object? input) {
    final j = jsonObject(input, 'audio');
    checkKeys(j, {'tracks', 'timerMinutes'});
    return SleepAudio._(parseAudioTracks(j['tracks'], 'tracks'), _timer(j));
  }
  final List<Map<String, Object?>> tracks;
  final int? timerMinutes;
  Map<String, Object?> toJson() => {
    'tracks': tracks,
    'timerMinutes': ?timerMinutes,
  };
}

/// Audio started to fall asleep to. It says that it played, never that you
/// slept.
final class SleepAudioPlay {
  SleepAudioPlay._(this.json);
  factory SleepAudioPlay.fromJson(Object? input) {
    final j = jsonObject(input, 'play');
    checkKeys(j, {'id', 'at', 'trackId', 'title', 'timerMinutes'});
    identifier(j, 'id');
    identifier(j, 'trackId');
    parseInstant(j['at'], 'at');
    checkDate((j['at']! as String).substring(0, 10), 'at');
    if (requiredString(j, 'title').length > 200)
      invalid('A track title is at most 200.');
    _timer(j);
    return SleepAudioPlay._(Map.unmodifiable(j));
  }
  final Map<String, Object?> json;
  String get id => json['id']! as String;
  String get at => json['at']! as String;

  /// The local date it was started.
  String get date => at.substring(0, 10);

  /// The night it belongs to, named by the date you wake: from 18:00 the
  /// next date, until noon the same date. Null in the afternoon (a nap).
  String? get night {
    final hour = int.parse(at.substring(11, 13));
    if (hour >= 18) return addDays(date, 1);
    return hour < 12 ? date : null;
  }

  Map<String, Object?> toJson() => json;
}
