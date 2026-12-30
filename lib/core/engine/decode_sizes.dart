import 'dart:math' as math;

import '../model/layer.dart';
import '../model/project.dart';
import 'evaluator.dart';
import 'precomp.dart';

/// win-56: how large each picture has to be decoded for an export. A photo of
/// 2560 px that is never wider than 300 px in the video is kept at ~512 px:
/// a fraction of the graphics memory, and nothing to see in the result (half
/// as many pixels again as the largest size it is ever shown at).
class DecodeSizes {
  DecodeSizes._();

  static const _reserve = 1.5, _step = 128;

  /// Effects that show the picture as it is; anything else (lenses, page
  /// curls, tears…) may enlarge a part of it, so it keeps its full size.
  static const _plain = {
    'color', 'tint', 'mono', 'duotone', 'grade', 'curves', 'grain', 'vignette', 'blur', 'shadow', 'contact_shadow',
    'light_wrap', 'glow', 'gradient', 'flash', 'motion_blur',
  };

  /// File path → decode width for everything seen from [a] to [b] on main,
  /// [out] = video pixels per comp pixel. Files that need their full size are left out.
  static Map<String, int> of(Project p, double a, double b, {double out = 1}) {
    final need = <String, double>{};
    final full = <String>{};

    void walk(Composition c, double t, double scale, int depth) {
      if (depth > kMaxPrecompDepth) return;
      final items = Evaluator.evaluate(c, t, velocity: false);
      for (final top in items) {
        for (final i in [top, ?top.matte]) {
          final l = i.layer;
          final s = _scale(i) * scale;
          if (l.type == LayerType.image) {
            final m = p.media[l.mediaId];
            if (m == null) continue;
            if (!s.isFinite || i.crop != null || l.effects.any((e) => e.enabled && !_plain.contains(e.type))) full.add(m.path);
            need[m.path] = math.max(need[m.path] ?? 0, l.width * s);
          } else if (l.type == LayerType.comp) {
            final child = Precomp.childOf(p, l);
            final ct = child == null ? null : Precomp.childTime(l, child, t);
            final odd = l.effects.any((e) => e.enabled && !_plain.contains(e.type)) || i.crop != null || !s.isFinite;
            if (child != null && ct != null) walk(child, ct, odd ? double.infinity : s, depth + 1);
          }
        }
      }
    }

    // Every quarter second, and at every start, end and key on main.
    final times = <double>{for (var t = a; t < b; t += 0.25) t, math.max(a, b - 1e-3)};
    for (final l in p.main.layers) {
      for (final t in [l.start, l.end - 1e-3, ...l.allKeyframeTimes()]) {
        if (t >= a && t < b) times.add(t);
      }
    }
    for (final t in p.main.camera.allKeyframeTimes()) {
      if (t >= a && t < b) times.add(t);
    }
    for (final t in times) {
      walk(p.main, t, out, 0);
    }
    return {
      for (final e in need.entries)
        if (!full.contains(e.key)) e.key: math.max(1, (e.value * _reserve / _step).ceil()) * _step,
    };
  }

  /// Longest edge on the picture ÷ its own length, the larger of both directions.
  static double _scale(RenderItem i) {
    final l = i.layer;
    if (l.width <= 0 || l.height <= 0) return double.infinity;
    final q = i.corners();
    double d(int m, int n) => math.sqrt(math.pow(q[m].x - q[n].x, 2) + math.pow(q[m].y - q[n].y, 2));
    return math.max(math.max(d(0, 1), d(3, 2)) / l.width, math.max(d(1, 2), d(0, 3)) / l.height);
  }
}
