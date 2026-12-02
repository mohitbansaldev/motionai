import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/model/project.dart';
import 'pcm_source.dart';
import 'wav.dart';

/// v4-auto: waveform data for drawing an audio file on the timeline.
///
/// A file is reduced to [perSecond] buckets per second; each bucket keeps the
/// lowest and highest sample (−1..1), which is all a waveform needs at any
/// zoom the timeline shows. Results are cached per file (path + size +
/// modified time), so asking again is free.
///
///     final peaks = AudioPeaks.cached(media) ?? await AudioPeaks.load(media);
///     final cols = peaks?.columns(layer.sourceIn, layer.sourceIn + layer.duration * layer.speed, widthPx);
///     // cols[2 * x] = min, cols[2 * x + 1] = max of column x
class AudioPeaks {
  /// Buckets per second of audio.
  final int perSecond;

  /// Lowest / highest sample of each bucket (−1..1).
  final Float32List min, max;

  /// Length of the audio in seconds.
  final double duration;

  AudioPeaks(this.perSecond, this.min, this.max, this.duration);

  /// Number of buckets.
  int get length => max.length;

  /// Loudest absolute sample in the file (0..1).
  double get peak {
    var m = 0.0;
    for (int i = 0; i < length; i++) {
      m = math.max(m, math.max(max[i].abs(), min[i].abs()));
    }
    return m;
  }

  /// Loudest absolute sample of bucket [i] (0..1).
  double amplitude(int i) => i < 0 || i >= length ? 0.0 : math.max(max[i].abs(), min[i].abs()).toDouble();

  /// [count] columns covering source seconds [from]..[to], as interleaved
  /// (min, max) pairs: what a painter draws as one vertical line per pixel.
  /// Time outside the file is silent (0, 0).
  Float32List columns(double from, double to, int count) {
    final out = Float32List(math.max(0, count) * 2);
    if (count <= 0 || to <= from || length == 0) return out;
    final step = (to - from) / count;
    for (int x = 0; x < count; x++) {
      final t0 = from + x * step, t1 = t0 + step;
      var b0 = (t0 * perSecond).floor();
      var b1 = (t1 * perSecond).ceil();
      if (b1 <= b0) b1 = b0 + 1;
      if (b1 <= 0 || b0 >= length) continue;
      if (b0 < 0) b0 = 0;
      if (b1 > length) b1 = length;
      var lo = min[b0], hi = max[b0];
      for (int b = b0 + 1; b < b1; b++) {
        if (min[b] < lo) lo = min[b];
        if (max[b] > hi) hi = max[b];
      }
      out[2 * x] = lo;
      out[2 * x + 1] = hi;
    }
    return out;
  }

  // --------------------------------------------------------------- compute

  /// Peaks of mono PCM.
  static AudioPeaks compute(Float32List mono, int sampleRate, {int perSecond = 100}) {
    final rate = math.max(1, sampleRate);
    final per = perSecond.clamp(1, rate).toInt();
    final n = mono.isEmpty ? 0 : (mono.length * per / rate).ceil();
    final lo = Float32List(n), hi = Float32List(n);
    for (int b = 0; b < n; b++) {
      final s0 = (b * rate / per).floor();
      var s1 = ((b + 1) * rate / per).floor();
      if (s1 > mono.length) s1 = mono.length;
      if (s1 <= s0) continue;
      var a = mono[s0], z = mono[s0];
      for (int i = s0 + 1; i < s1; i++) {
        final v = mono[i];
        if (v < a) a = v;
        if (v > z) z = v;
      }
      lo[b] = a;
      hi[b] = z;
    }
    return AudioPeaks(per, lo, hi, mono.length / rate);
  }

  /// Peaks of a WAV file's bytes (every channel mixed to mono).
  static AudioPeaks fromWav(Uint8List bytes, {int perSecond = 100}) {
    final a = Wav.decode(bytes);
    return compute(a.mono(), a.sampleRate, perSecond: perSecond);
  }

  // ----------------------------------------------------------------- cache

  static final Map<String, AudioPeaks> _cache = {};
  static final Map<String, Future<AudioPeaks?>> _running = {};

  static String _key(String path, int perSecond) {
    var stamp = '';
    try {
      final f = File(path);
      if (f.existsSync()) stamp = '${f.lengthSync()}_${f.lastModifiedSync().millisecondsSinceEpoch}';
    } on FileSystemException {
      stamp = '';
    }
    return '$path|$stamp|$perSecond';
  }

  /// Peaks already worked out for [m] (null until [load] has finished once).
  static AudioPeaks? cached(MediaAsset m, {int perSecond = 100}) => _cache[_key(m.path, perSecond)];

  /// Stores peaks for [m] (e.g. worked out by the platform layer).
  static void put(MediaAsset m, AudioPeaks peaks) => _cache[_key(m.path, peaks.perSecond)] = peaks;

  /// Peaks of a WAV file, read synchronously (generated SFX, recorded
  /// voice-overs). Null when the file is missing or not a WAV Dart can read.
  static AudioPeaks? loadWavSync(MediaAsset m, {int perSecond = 100}) {
    final key = _key(m.path, perSecond);
    final have = _cache[key];
    if (have != null) return have;
    if (!m.path.toLowerCase().endsWith('.wav')) return null;
    try {
      final f = File(m.path);
      if (!f.existsSync()) return null;
      final peaks = fromWav(f.readAsBytesSync(), perSecond: perSecond);
      _cache[key] = peaks;
      return peaks;
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// Peaks of any audio or video file the device can decode (WAV in Dart,
  /// everything else through [PcmSources]). Null when it cannot be decoded.
  /// Calls for the same file while one is running share its result.
  static Future<AudioPeaks?> load(MediaAsset m, {int perSecond = 100}) {
    final key = _key(m.path, perSecond);
    final have = _cache[key];
    if (have != null) return Future.value(have);
    return _running.putIfAbsent(key, () async {
      try {
        final pcm = await PcmSources.load(m.path);
        if (pcm == null) return null;
        final peaks = compute(pcm.mono, pcm.sampleRate, perSecond: perSecond);
        _cache[key] = peaks;
        return peaks;
      } finally {
        _running.remove(key);
      }
    });
  }

  /// Forgets every cached waveform (or only those of [path]).
  static void clear([String? path]) {
    if (path == null) {
      _cache.clear();
    } else {
      _cache.removeWhere((k, _) => k.startsWith('$path|'));
    }
  }
}
