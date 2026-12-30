import '../model/layer.dart';
import '../model/project.dart';

/// win-56: the moments where one picture layer takes over from another.
class Joins {
  Joins._();

  /// Times on [comp] from [from] to [to], at least [apart] seconds from each other.
  static List<double> of(Composition comp, {double from = 0, double? to, double apart = 0.15}) {
    final end = to ?? comp.duration;
    final starts = <double>[
      for (final l in comp.layers)
        if (l.visible && l.type != LayerType.audio && l.type != LayerType.nullObject && l.type != LayerType.text && !l.adjustment && l.start > 0.05 && l.start >= from && l.start <= end)
          if (comp.layers.any((o) => o.id != l.id && o.visible && o.type != LayerType.audio && (o.end - l.start).abs() < 1.0)) l.start,
    ]..sort();
    final out = <double>[];
    for (final t in starts) {
      if (out.isEmpty || t - out.last >= apart) out.add(t);
    }
    return out;
  }

  /// Four looks at a join: before, last frame, first frame, after.
  static List<double> looks(double cut, double frame, double duration) => [
        for (final t in [cut - 0.25, cut - frame, cut, cut + 0.25]) t.clamp(0.0, duration - frame / 2).toDouble(),
      ];
}
