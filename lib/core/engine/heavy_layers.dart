import 'dart:math' as math;

import '../model/layer.dart';
import '../model/project.dart';
import 'evaluator.dart';
import 'precomp.dart';

/// win-56: layers that cost a lot of graphics memory at one moment: an effect,
/// mask or matte on a layer that is far larger than the video.
class HeavyLayers {
  HeavyLayers._();

  /// Name → how many times wider (or higher) than the video, largest first.
  static List<(String, double)> at(Project p, Composition comp, double t) {
    final out = <(String, double)>[];
    void walk(Composition c, double time, double scale, int depth) {
      if (depth > kMaxPrecompDepth) return;
      for (final i in Evaluator.evaluate(c, time)) {
        final l = i.layer;
        if (l.adjustment || i.opacity <= 0.001) continue;
        var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
        for (final q in i.corners()) {
          if (!q.x.isFinite || !q.y.isFinite) continue;
          x0 = math.min(x0, q.x);
          x1 = math.max(x1, q.x);
          y0 = math.min(y0, q.y);
          y1 = math.max(y1, q.y);
        }
        if (!(x1 > x0) || !(y1 > y0)) continue;
        final times = math.max((x1 - x0) / c.width, (y1 - y0) / c.height) * scale;
        final work = l.masks.isNotEmpty || i.matte != null || l.effects.any((e) => e.enabled);
        if (work && times > 3) out.add((l.name, times));
        if (l.type == LayerType.comp) {
          final child = Precomp.childOf(p, l);
          final ct = child == null ? null : Precomp.childTime(l, child, time);
          if (child != null && ct != null) walk(child, ct, math.max(0.01, times), depth + 1);
        }
      }
    }

    walk(comp, t, 1, 0);
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }
}
