// Synthesises the app's built-in meditation bells (bell, gong, bowl) from
// decaying inharmonic partials, so no recorded audio needs a licence; they
// are part of BodyTMI under its own licence. Deterministic: the same code
// gives the same samples.
//
// Usage: dart run tool/package_sounds.dart OUT_DIR
//
// Writes OUT_DIR/<id>.ogg (Ogg Vorbis via ffmpeg, which must be on PATH).
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const rate = 44100;

/// One partial: frequency ratio to the fundamental, amplitude, decay time
/// constant (s), and an optional detuned twin for slow beating.
typedef Partial = ({double ratio, double amp, double decay, double beat});

final class Sound {
  const Sound(this.id, this.f0, this.seconds, this.partials, {this.bloom = 0});
  final String id;
  final double f0, seconds;
  final List<Partial> partials;

  /// Seconds over which the low partials swell after the strike (a gong's
  /// bloom); 0 for an immediate peak.
  final double bloom;
}

const sounds = [
  Sound('bell', 660, 6, [
    (ratio: 1, amp: 1, decay: 2.2, beat: 0.8),
    (ratio: 2.76, amp: 0.45, decay: 1.2, beat: 0),
    (ratio: 5.40, amp: 0.22, decay: 0.6, beat: 0),
    (ratio: 8.93, amp: 0.1, decay: 0.3, beat: 0),
  ]),
  Sound('gong', 98, 10, [
    (ratio: 1, amp: 1, decay: 4.5, beat: 0.5),
    (ratio: 1.47, amp: 0.6, decay: 3.8, beat: 0.9),
    (ratio: 2.09, amp: 0.45, decay: 3.0, beat: 0),
    (ratio: 2.56, amp: 0.35, decay: 2.4, beat: 1.3),
    (ratio: 3.37, amp: 0.25, decay: 1.8, beat: 0),
    (ratio: 4.11, amp: 0.18, decay: 1.2, beat: 0),
    (ratio: 5.82, amp: 0.1, decay: 0.7, beat: 0),
  ], bloom: 0.35),
  Sound('bowl', 262, 12, [
    (ratio: 1, amp: 1, decay: 5.5, beat: 1.6),
    (ratio: 2.71, amp: 0.5, decay: 3.6, beat: 2.4),
    (ratio: 5.15, amp: 0.2, decay: 1.8, beat: 0),
    (ratio: 8.4, amp: 0.07, decay: 0.8, beat: 0),
  ]),
];

Float64List synthesise(Sound s) {
  final n = (s.seconds * rate).round();
  final out = Float64List(n);
  var seed = 12345;
  double noise() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed / 0x3fffffff - 1;
  }

  for (var i = 0; i < n; i++) {
    final t = i / rate;
    var v = 0.0;
    for (final (index, p) in s.partials.indexed) {
      final f = s.f0 * p.ratio;
      if (f > rate / 2.2) continue;
      // Low partials bloom, high ones peak at once.
      final swell = s.bloom == 0 || index > 2
          ? 1.0
          : 1 - exp(-t / (s.bloom * (1 + index)));
      final env = p.amp * exp(-t / p.decay) * swell;
      var tone = sin(2 * pi * f * t);
      if (p.beat > 0) tone = 0.5 * (tone + sin(2 * pi * (f + p.beat) * t));
      v += env * tone;
    }
    // The mallet: a short, soft noise burst.
    v += 0.15 * noise() * exp(-t / 0.004);
    // A gentle fade to silence at the end.
    final tail = s.seconds - t;
    if (tail < 0.5) v *= tail / 0.5;
    out[i] = v;
  }
  var peak = 0.0;
  for (final v in out) {
    peak = max(peak, v.abs());
  }
  for (var i = 0; i < n; i++) {
    out[i] = out[i] / peak * 0.7;
  }
  return out;
}

Uint8List wav(Float64List samples) {
  final data = ByteData(44 + samples.length * 2);
  void ascii(int at, String text) {
    for (var i = 0; i < text.length; i++) {
      data.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, (samples[i] * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/package_sounds.dart OUT_DIR');
    exit(64);
  }
  final out = Directory(args.single)..createSync(recursive: true);
  final tmp = Directory.systemTemp.createTempSync('bodytmi-sounds-');
  try {
    for (final s in sounds) {
      final raw = File('${tmp.path}/${s.id}.wav')
        ..writeAsBytesSync(wav(synthesise(s)));
      final r = await Process.run('ffmpeg', [
        '-hide_banner',
        '-loglevel',
        'error',
        '-y',
        '-i',
        raw.path,
        '-c:a',
        'libvorbis',
        '-q:a',
        '3',
        '-map_metadata',
        '-1',
        '-fflags',
        '+bitexact',
        '${out.path}/${s.id}.ogg',
      ]);
      if (r.exitCode != 0) {
        stderr.write(r.stderr);
        exit(1);
      }
    }
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
