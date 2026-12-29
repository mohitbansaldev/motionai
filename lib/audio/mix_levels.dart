import 'dart:math' as math;
import 'dart:typed_data';

import '../core/engine/precomp.dart';
import '../core/model/layer.dart';
import '../core/model/project.dart';
import 'auto_mix.dart';
import 'loudness.dart';
import 'pcm_source.dart';

/// win-51: how loud the mix is, second by second, without exporting it: lets
/// Claude "hear" whether music covers the voice or an SFX is too quiet.
class MixLevels {
  static const rate = 16000;
  static const roles = ['voice', 'music', 'sfx'];

  /// Loudness in [from]..[to] of the main timeline (nested comps included).
  static Future<Map<String, dynamic>> measure(Project p, {double from = 0, double? to, double step = 1}) async {
    final end = math.min(to ?? p.main.duration, p.main.duration);
    final length = math.max(0.1, end - from);
    final n = (length * rate).ceil();
    final bus = {for (final r in roles) r: Float32List(n)};
    final clips = Precomp.audioPart(Precomp.timelineAudio(p), from, length);
    final byId = <String, Layer>{for (final c in [p.main, ...p.comps.values]) for (final l in c.layers) l.id: l};
    final cache = <String, PcmBuffer?>{};
    final rows = <Map<String, dynamic>>[];
    final unread = <String>{};
    for (final c in clips) {
      final path = c['path'] as String;
      if (!cache.containsKey(path)) cache[path] = await PcmSources.load(path, sampleRate: rate);
      final pcm = cache[path];
      if (pcm == null) {
        unread.add('${c['name']}');
        continue;
      }
      final l = byId[c['id']];
      var role = l == null ? 'music' : AutoMix.roleOf(p, l);
      if (!roles.contains(role)) role = role == 'ambience' ? 'music' : 'sfx';
      final x = mixInto(bus[role]!, c, pcm);
      rows.add({
        'id': c['id'],
        'name': c['name'],
        'role': role,
        'start': _r(from + (c['start'] as double)),
        'db': _r(Loudness.rmsDb(x)),
      });
    }
    final sum = Float32List(n);
    for (final b in bus.values) {
      for (int i = 0; i < n; i++) {
        sum[i] += b[i];
      }
    }
    final w = math.max(1, (step * rate).round());
    final seconds = <List<num>>[];
    for (int i = 0; i < n; i += w) {
      final e = math.min(n, i + w);
      seconds.add([_r(from + i / rate), for (final r in roles) Loudness.rmsDb(Float32List.sublistView(bus[r]!, i, e)).round()]);
    }
    final clip = <double>[];
    var peak = 0.0;
    for (int i = 0; i < n; i++) {
      final v = sum[i].abs();
      if (v > peak) peak = v;
      final t = from + i / rate;
      if (v >= 1 && (clip.isEmpty || t - clip.last > 0.1)) clip.add(_r(t));
    }
    return {
      'columns': ['second', ...roles],
      'levels_db': seconds,
      'peak_db': _r(Loudness.gainToDb(peak)),
      'too_loud_at': clip.take(60).toList(),
      'clips': rows,
      if (unread.isNotEmpty) 'unreadable': unread.toList(),
    };
  }

  static double _r(double v) => (v * 100).roundToDouble() / 100;

  /// Adds clip [c] (see `Precomp.timelineAudio`) to [bus]; returns what was added.
  static Float32List mixInto(Float32List bus, Map<String, dynamic> c, PcmBuffer pcm) {
    final start = c['start'] as double, sourceIn = c['sourceIn'] as double, speed = c['speed'] as double;
    final env = c['envelope'] as List<List<double>>?;
    final volume = c['volume'] as double;
    final i0 = (start * rate).round();
    final count = ((c['duration'] as double) * rate).round();
    final out = Float32List(count);
    final k = speed * pcm.sampleRate / rate, s0 = sourceIn * pcm.sampleRate;
    var e = 0;
    var len = 0;
    for (int i = 0; i < count; i++) {
      final s = (s0 + i * k).floor();
      if (s < 0) continue;
      if (s >= pcm.mono.length) break;
      var g = volume;
      if (env != null && env.isNotEmpty) {
        final t = start + i / rate;
        while (e < env.length - 1 && env[e + 1][0] <= t) {
          e++;
        }
        if (e >= env.length - 1 || t <= env[e][0]) {
          g = env[e][1];
        } else {
          final a = env[e], b = env[e + 1], d = b[0] - a[0];
          g = d <= 1e-9 ? b[1] : a[1] + (b[1] - a[1]) * (t - a[0]) / d;
        }
      }
      final v = pcm.mono[s] * g;
      out[i] = v;
      len = i + 1;
      final j = i0 + i;
      if (j >= 0 && j < bus.length) bus[j] += v;
    }
    return Float32List.sublistView(out, 0, len);
  }
}
