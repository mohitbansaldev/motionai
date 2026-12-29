import 'dart:math' as math;
import 'dart:typed_data';

/// win-51: where the lines of a voice-over start and end (pauses split it).
class VoiceMarks {
  /// Spoken stretches as (start, end) seconds. A pause of [gap] s or more
  /// ends a line; shorter ones belong to it. Sounds under [minLine] s are noise.
  static List<(double, double)> lines(Float32List mono, int rate, {double gap = 0.35, double minLine = 0.25}) {
    const hop = 0.02;
    final w = math.max(1, (rate * hop).round());
    final n = mono.length ~/ w;
    if (n == 0) return const [];
    final e = Float64List(n);
    for (int i = 0; i < n; i++) {
      var s = 0.0;
      for (int k = i * w; k < (i + 1) * w; k++) {
        s += mono[k] * mono[k];
      }
      e[i] = math.sqrt(s / w);
    }
    final sorted = Float64List.fromList(e)..sort();
    final loud = sorted[(n * 0.95).floor().clamp(0, n - 1)], quiet = sorted[(n * 0.05).floor()];
    if (loud < 1e-4) return const [];
    final limit = math.max(loud * 0.06, math.min(quiet * 2.5, loud * 0.25));
    final out = <(double, double)>[];
    int? from;
    var last = 0;
    for (int i = 0; i < n; i++) {
      if (e[i] < limit) continue;
      if (from != null && (i - last) * hop >= gap) {
        if ((last + 1 - from) * hop >= minLine) out.add((from * hop, (last + 1) * hop));
        from = i;
      }
      from ??= i;
      last = i;
    }
    if (from != null && (last + 1 - from) * hop >= minLine) out.add((from * hop, (last + 1) * hop));
    return out;
  }
}
