import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'language.dart' show currentStrings;

/// A linked audio file: its reference (a content URI on Android), shown
/// name, length when readable and SHA-256 to recognise it when relinking.
typedef LinkedAudio = ({
  String file,
  String name,
  int? durationMilliseconds,
  String? sha256,
});

/// The long audio playing now, or how the last one ended. [tag] says whose
/// it is, [state] is starting, playing, paused, ended, stopped or failed.
/// [positionMilliseconds] is negative while a settling-in delay runs;
/// [remainingMilliseconds] is what is left of a stop time.
typedef LongAudio = ({
  String tag,
  String title,
  String state,
  int positionMilliseconds,
  int? remainingMilliseconds,
});

/// The [LongAudio.tag] of audio for falling asleep (also in
/// BackgroundAudio.kt).
const sleepAudioTag = 'sleep';

/// Meditation audio: linking your own files (never copied, D23), playing
/// them and the built-in bells, and keeping the screen on while a session
/// runs. Players are named, so a bell can ring over a guided track.
abstract class MeditationAudio {
  /// Lets you pick an audio file to link; null when cancelled.
  Future<LinkedAudio?> pick();

  /// The file's length now, or null when it can no longer be read (moved,
  /// deleted or permission lost).
  Future<int?> probe(String file);

  /// Starts [file] on [player] at [positionMilliseconds]; false when it
  /// cannot be played.
  Future<bool> play(String player, String file, {int positionMilliseconds});
  Future<void> pause(String player);
  Future<void> stop(String player);

  /// Plays one long file that goes on with the screen off or the app
  /// locked, with controls on the lock screen; it replaces any other long
  /// file. It starts after [delayMilliseconds]. With
  /// [stopAfterMilliseconds] it repeats until that much has played and then
  /// fades out; otherwise it plays once. False when it cannot be played.
  Future<bool> startLong(
    String tag,
    String file, {
    required String title,
    int positionMilliseconds,
    int delayMilliseconds,
    int? stopAfterMilliseconds,
  });
  Future<LongAudio?> longStatus();

  /// These act only on the long file started with [tag].
  Future<void> pauseLong(String tag);
  Future<void> resumeLong(String tag);
  Future<void> stopLong(String tag);
  Future<void> keepScreenOn(bool on);
}

/// The built-in bells shipped as assets (synthesised by
/// tool/package_sounds.dart).
const builtInSounds = ['bell', 'gong', 'bowl'];

/// The audio the app uses; tests replace it.
MeditationAudio meditationAudio = !kIsWeb && Platform.isAndroid
    ? _ChannelAudio()
    : SilentAudio();

/// No audio (desktop runs and tests): nothing plays, files are unreadable.
class SilentAudio implements MeditationAudio {
  @override
  Future<LinkedAudio?> pick() async => null;
  @override
  Future<int?> probe(String file) async => null;
  @override
  Future<bool> play(
    String player,
    String file, {
    int positionMilliseconds = 0,
  }) async => false;
  @override
  Future<void> pause(String player) async {}
  @override
  Future<void> stop(String player) async {}
  @override
  Future<bool> startLong(
    String tag,
    String file, {
    required String title,
    int positionMilliseconds = 0,
    int delayMilliseconds = 0,
    int? stopAfterMilliseconds,
  }) async => false;
  @override
  Future<LongAudio?> longStatus() async => null;
  @override
  Future<void> pauseLong(String tag) async {}
  @override
  Future<void> resumeLong(String tag) async {}
  @override
  Future<void> stopLong(String tag) async {}
  @override
  Future<void> keepScreenOn(bool on) async {}
}

final class _ChannelAudio implements MeditationAudio {
  static const _channel = MethodChannel('org.bodytmi.app/audio');

  @override
  Future<LinkedAudio?> pick() async {
    final r = await _channel.invokeMapMethod<String, Object?>('pick');
    if (r == null) return null;
    return (
      file: r['file']! as String,
      name: r['name']! as String,
      durationMilliseconds: (r['durationMilliseconds'] as num?)?.toInt(),
      sha256: r['sha256'] as String?,
    );
  }

  @override
  Future<int?> probe(String file) async =>
      (await _channel.invokeMethod<num>('probe', {'file': file}))?.toInt();

  @override
  Future<bool> play(
    String player,
    String file, {
    int positionMilliseconds = 0,
  }) async =>
      await _channel.invokeMethod<bool>('play', {
        'player': player,
        'file': file,
        'positionMilliseconds': positionMilliseconds,
      }) ??
      false;

  @override
  Future<void> pause(String player) =>
      _channel.invokeMethod('pause', {'player': player});

  @override
  Future<void> stop(String player) =>
      _channel.invokeMethod('stop', {'player': player});

  @override
  Future<bool> startLong(
    String tag,
    String file, {
    required String title,
    int positionMilliseconds = 0,
    int delayMilliseconds = 0,
    int? stopAfterMilliseconds,
  }) async {
    final s = currentStrings();
    return await _channel.invokeMethod<bool>('startLong', {
          'tag': tag,
          'file': file,
          'title': title,
          'positionMilliseconds': positionMilliseconds,
          'delayMilliseconds': delayMilliseconds,
          'stopAfterMilliseconds': stopAfterMilliseconds,
          'labels': {
            'play': s.resume,
            'pause': s.pause,
            'stop': s.stop,
            'channel': s.audioChannel,
          },
        }) ??
        false;
  }

  @override
  Future<LongAudio?> longStatus() async {
    final r = await _channel.invokeMapMethod<String, Object?>('longStatus');
    if (r == null) return null;
    return (
      tag: r['tag']! as String,
      title: r['title']! as String,
      state: r['state']! as String,
      positionMilliseconds: (r['positionMilliseconds']! as num).toInt(),
      remainingMilliseconds: (r['remainingMilliseconds'] as num?)?.toInt(),
    );
  }

  @override
  Future<void> pauseLong(String tag) =>
      _channel.invokeMethod('pauseLong', {'tag': tag});

  @override
  Future<void> resumeLong(String tag) =>
      _channel.invokeMethod('resumeLong', {'tag': tag});

  @override
  Future<void> stopLong(String tag) =>
      _channel.invokeMethod('stopLong', {'tag': tag});

  @override
  Future<void> keepScreenOn(bool on) =>
      _channel.invokeMethod('keepScreenOn', on);
}

final _soundFiles = <String, Future<String>>{};

/// A playable file for a practice sound: built-in bells are copied once
/// from the app's assets to a temporary file; your own files are their
/// link.
Future<String?> soundFile(Map<String, Object?>? sound) async {
  if (sound == null) return null;
  final builtIn = sound['builtIn'];
  if (builtIn is! String) return sound['file'] as String?;
  if (!builtInSounds.contains(builtIn)) return null;
  return _soundFiles.putIfAbsent(builtIn, () async {
    final data = await rootBundle.load('assets/sounds/$builtIn.ogg');
    Directory base;
    try {
      base = await getTemporaryDirectory();
    } on Object {
      base = Directory.systemTemp; // No path_provider (widget tests).
    }
    final dir = Directory('${base.path}/bodytmi-sounds');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$builtIn.ogg');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return file.path;
  });
}
