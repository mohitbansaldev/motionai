import 'dart:math' as math;

import '../model/layer.dart';
import '../model/project.dart';
import 'evaluator.dart';

/// win-60: how much larger than their own pixels the pictures of a comp are shown.
class Sharpness {
  static const from = 1.35;

  /// Picture layers of [comp] shown over [from] times their size at their
  /// largest, at the moments their (or the camera's) size changes.
  static Map<String, double> of(Project p, Composition comp, {int most = 40}) {
    final pics = [for (final l in comp.layers) if (l.type == LayerType.image && l.visible && l.width > 0) l];
    if (pics.isEmpty) return const {};
    final times = <double>{};
    for (final l in pics) {
      times
        ..add(l.start + math.min(0.1, l.duration / 2))
        ..add(math.max(l.start, l.end - 0.05));
      times.addAll([for (final t in l.allKeyframeTimes()) if (t >= l.start && t < l.end) t]);
    }
    times.addAll(comp.camera.allKeyframeTimes());
    var list = times.toList()..sort();
    if (list.length > most) list = [for (int i = 0; i < most; i++) list[i * (list.length - 1) ~/ (most - 1)]];
    final out = <String, double>{};
    for (final t in list) {
      for (final i in Evaluator.evaluate(comp, t)) {
        final l = i.layer, m = p.media[l.mediaId];
        if (l.type != LayerType.image || m == null || m.width < 8 || i.opacity < 0.05 || i.dofBlur > 2) continue;
        // Something blurred on purpose has no detail to lose.
        if (l.effects.any((e) => e.enabled && e.type == 'blur' && (e.params['amount']?.valueAt(t).first ?? 0) > 4)) continue;
        final c = i.corners();
        final x = math.max((c[1] - c[0]).length, (c[2] - c[3]).length) / m.width;
        if (x.isFinite && x > from && x > (out[l.id] ?? 0)) out[l.id] = (x * 100).round() / 100;
      }
    }
    return out;
  }
}
